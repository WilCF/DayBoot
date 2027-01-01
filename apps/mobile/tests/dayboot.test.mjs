import test from "node:test";
import assert from "node:assert/strict";
import {
  SCHEMA_VERSION,
  COACHING_CARDS,
  dayKey,
  looksLikeProject,
  createInitialState,
  ensurePinnedHabits,
  canCompleteBoot,
  validateImportedState,
  generateTopPriorityICS,
  escapeHtml,
  isSafeUri,
  applyInboxEvent,
  parseAgentBrief,
  renderTodayMarkdown,
  renderTodayJSON
} from "../src/core.mjs";

test("dayKey honors resetHour (4 AM keeps late nights on previous day)", () => {
  const late = new Date(2026, 11, 30, 2, 30, 0);
  const morning = new Date(2026, 11, 30, 4, 5, 0);
  assert.equal(dayKey(late, 4), "2026-12-29");
  assert.equal(dayKey(morning, 4), "2026-12-30");
});

test("looksLikeProject flags vague nouns and allows concrete tasks", () => {
  assert.equal(looksLikeProject("Presentation"), true);
  assert.equal(looksLikeProject("Dissertation"), true);
  assert.equal(looksLikeProject("taxes"), true);
  assert.equal(looksLikeProject("Design slides 1-10"), false);
  assert.equal(looksLikeProject("Edit chapter 3"), false);
  assert.equal(looksLikeProject("meditate"), false);
});

test("initial state pins meditate daily and stamps schemaVersion 1", () => {
  const state = createInitialState(new Date(2026, 11, 30, 9, 0, 0));
  assert.equal(state.schemaVersion, SCHEMA_VERSION);
  const plan = Object.values(state.plans)[0];
  const med = plan.tasks.find((t) => t.title === "meditate");
  assert.ok(med);
  assert.equal(med.isPinnedDaily, true);
  assert.equal(med.priorityTier, "small_task");
});

test("custom pinned habit always keeps meditate protected", () => {
  const state = createInitialState(new Date(2026, 11, 30, 9, 0, 0));
  const plan = Object.values(state.plans)[0];
  state.settings.pinnedDailyHabits = ["stretch"];
  plan.tasks = [];
  ensurePinnedHabits(plan, state.settings);
  assert.ok(plan.tasks.some((t) => t.title === "meditate"));
  assert.ok(plan.tasks.some((t) => t.title === "stretch"));
});

test("readiness gate enforces required fields and respects Minimum Viable Day", () => {
  const state = createInitialState(new Date(2026, 11, 30, 9, 0, 0));
  const plan = Object.values(state.plans)[0];
  assert.equal(canCompleteBoot(plan, state.settings), false);

  plan.ritualDone = true;
  plan.tasks.push({
    id: "t1",
    title: "Draft onboarding guide",
    isPinnedDaily: false,
    isCompleted: false,
    bucket: "today",
    priorityTier: "top_priority",
    prioritySlotIndex: 0,
    firstPhysicalStep: "Open docs file",
    doneEnough: "3 bullet outline",
    estimatedMinutes: 45,
    friction: "none",
    scheduledStartMinutes: null
  });
  plan.topPriorityStartMinutes = 600;
  plan.selfCare = "10-min walk";
  plan.mantra = "Start tiny.";
  // Missing important task on steady day
  assert.equal(canCompleteBoot(plan, state.settings), false);

  // Switch to Minimum Viable Day -> unlocks without forcing important slot
  plan.capacity = "low";
  assert.equal(canCompleteBoot(plan, state.settings), true);
});

test("generateTopPriorityICS emits valid VEVENT with escaped text", () => {
  const state = createInitialState(new Date(2026, 11, 30, 9, 0, 0));
  const plan = Object.values(state.plans)[0];
  plan.tasks.push({
    id: "abc-123",
    title: "Draft notes, review; ship",
    isPinnedDaily: false,
    isCompleted: false,
    bucket: "today",
    priorityTier: "top_priority",
    prioritySlotIndex: 0,
    firstPhysicalStep: "Open file",
    doneEnough: "Outline done",
    estimatedMinutes: 30,
    friction: "none",
    scheduledStartMinutes: null
  });
  plan.topPriorityStartMinutes = 540;
  const ics = generateTopPriorityICS(plan);
  assert.ok(ics.includes("BEGIN:VEVENT"));
  assert.ok(ics.includes("Draft notes\\, review\\; ship"));
  assert.ok(ics.includes("END:VCALENDAR"));
});

test("validateImportedState accepts valid export and rejects malformed payloads", () => {
  const state = createInitialState(new Date(2026, 11, 30, 9, 0, 0));
  const valid = validateImportedState(JSON.stringify(state));
  assert.equal(valid.ok, true);

  assert.equal(validateImportedState("not-json").ok, false);
  assert.equal(validateImportedState("{}").ok, false);
  assert.equal(validateImportedState(JSON.stringify({ plans: {}, settings: { resetHour: 4 } })).ok, false);
  assert.equal(validateImportedState(JSON.stringify({ plans: { "bad-date": { tasks: [] } }, settings: { resetHour: 4 } })).ok, false);
  assert.equal(validateImportedState(JSON.stringify({ plans: { "2026-12-30": { tasks: [] } }, settings: { resetHour: 99 } })).ok, false);
});

test("escapeHtml neutralizes XSS characters and coaching cards are loaded", () => {
  assert.equal(escapeHtml('<script>alert("x")</script>'), "&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt;");
  assert.ok(COACHING_CARDS.length >= 10);
});

test("inbox event engine deduplicates, rejects unsafe URIs, and never bypasses PRIORITIZE", () => {
  const state = createInitialState(new Date(2026, 11, 30, 9, 0, 0));
  const plan = Object.values(state.plans)[0];
  assert.equal(isSafeUri("javascript:alert(1)"), false);
  assert.equal(isSafeUri("https://mail.google.com/mail/u/0/#inbox/1"), true);

  const bad = applyInboxEvent(state, plan, {
    schemaVersion: 1, eventId: "e-bad", op: "propose_task", title: "X",
    origin: { provider: "web", uri: "javascript:alert(1)" }
  });
  assert.equal(bad.applied, false);

  const good = applyInboxEvent(state, plan, {
    schemaVersion: 1, eventId: "e-1", op: "propose_task", title: "Reply to Alex",
    origin: { provider: "gmail", externalId: "thr-1", uri: "https://mail.google.com/mail/u/0/#inbox/1" }
  });
  assert.equal(good.applied, true);
  assert.equal(plan.inboxSuggestions.length, 1);
  assert.equal(plan.tasks.some((t) => t.title === "Reply to Alex"), false);

  const dup = applyInboxEvent(state, plan, {
    schemaVersion: 1, eventId: "e-2", op: "propose_task", title: "Reply to Alex duplicate",
    origin: { provider: "gmail", externalId: "thr-1" }
  });
  assert.equal(dup.applied, false);
  assert.equal(dup.reason, "duplicate");
});

test("parseAgentBrief handles markdown checkboxes and TODAY.md respects privacy split", () => {
  const state = createInitialState(new Date(2026, 11, 30, 9, 0, 0));
  const plan = Object.values(state.plans)[0];
  plan.mantra = "Secret personal mantra";
  const count = parseAgentBrief("- [ ] Ship docs\n- [ ] Call dentist", state, plan);
  assert.equal(count, 2);

  assert.equal(renderTodayMarkdown(state, plan).includes("Secret personal mantra"), false);
  assert.equal(renderTodayJSON(state, plan).mantra, null);

  state.settings.exportPrivateReflections = true;
  assert.equal(renderTodayMarkdown(state, plan).includes("Secret personal mantra"), true);
  assert.equal(renderTodayJSON(state, plan).mantra, "Secret personal mantra");

  plan.tasks.push({
    id: "dump-1",
    title: "Loose dump task",
    isPinnedDaily: false,
    isCompleted: false,
    bucket: "today",
    priorityTier: null,
    prioritySlotIndex: null,
    firstPhysicalStep: "",
    doneEnough: "",
    estimatedMinutes: 15,
    friction: "none",
    scheduledStartMinutes: null
  });
  assert.equal(renderTodayMarkdown(state, plan).includes("## Unprioritized Dump"), true);
  assert.equal(renderTodayMarkdown(state, plan).includes("Loose dump task"), true);
  assert.equal(renderTodayJSON(state, plan).unprioritizedDump.length, 1);
});
