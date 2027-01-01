import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { reconcile, runReconcile, parseAgentNote, sameTask, zonedToDate, durationMinutes } from "../src/reconcile.mjs";
import { taskHistory } from "../src/history.mjs";

process.env.TZ = "America/Chicago";
const DAY = "2027-01-01";
const at = (hm) => new Date(`${DAY}T${hm}:00-06:00`);
const NOTE = `Updated: ${DAY} 4:38 AM Central. Edits here are not kept.
 * Your task, high: Send the draft
   letter. Next: open the file, by Jan 5. (id
   u111)
 * Waiting on you, medium: Pick a date. Next: answer. (id u222)`;
const event = (id, title, start, duration, extra = {}) => ({ id, title, start: `${DAY}T${start}:00`, duration, timeZone: "America/Chicago", isAllDay: false, calendarIds: { main: true }, participants: [], ...extra });
const today = (extra = {}) => ({ dayKey: DAY, isUnlocked: true, topPriority: { title: "Plan session", isCompleted: false }, important: [], smallTasks: [{ title: "meditate" }], unprioritizedDump: [], ...extra });
const markdown = "- **Top Priority time box:** 10:30 (45 min)";
const sources = (events, extra = {}) => ({
  fastmail: { day: DAY, fetchedAt: at("04:45").toISOString(), events, note: NOTE },
  reminders: { day: DAY, fetchedAt: at("09:00").toISOString(), items: [{ id: "r1", title: "Pay rent", due: "2026-12-31" }, { id: "r2", title: "Later", due: "2027-01-09" }] },
  config: { selfEmails: ["me@example.com"], ignoreCalendarIds: ["bdays"] }, ...extra
});
const tally = event("e1", "Tally surveys", "10:00", "PT2H");

test("missing event is queued and clashes with the top priority", () => {
  const r = reconcile({ today: today(), markdown, sources: sources([tally]), now: at("09:54") });
  assert.deepEqual(r.proposals.map((p) => p.title), ["Tally surveys", "Send the draft letter", "Pick a date", "Pay rent"]);
  assert.equal(r.clashes.length, 1);
  assert.equal(r.clashes[0].nextFree, "12:00");
  assert.deepEqual(r.notChecked, []);
});

test("declined, ignored, own time box, duplicates and finished events stay out", () => {
  const r = reconcile({ today: today(), markdown, now: at("09:54"), sources: sources([
    event("a", "Brunch", "10:30", "PT1H", { participants: [{ email: "Me@example.com", status: "declined" }] }),
    event("b", "Someone's Birthday", "00:00", "P1D", { isAllDay: true, calendarIds: { bdays: true } }),
    event("c", "★ Plan session", "10:30", "PT45M"),
    event("d", "Meditate, 20 minutes", "11:30", "PT20M"),
    event("e", "Early call", "08:00", "PT30M")
  ]) });
  assert.equal(r.proposals.filter((p) => p.provider === "fastmail").length, 0);
  assert.equal(r.clashes.length, 0);
});

test("touching edges do not clash", () => {
  const r = reconcile({ today: today(), markdown, sources: sources([event("a", "Call", "11:15", "PT30M")]), now: at("09:00") });
  assert.equal(r.clashes.length, 0);
});

test("stale plans and stale or missing snapshots are reported, never silent", () => {
  const old = reconcile({ today: today({ dayKey: "2026-12-31" }), markdown, sources: sources([tally]), now: at("04:50") });
  assert.equal(old.stale, true);
  assert.equal(old.proposals.length, 0);
  const s = sources([tally], { reminders: null });
  s.fastmail.day = "2026-12-31";
  const r = reconcile({ today: today(), markdown, sources: s, now: at("09:00") });
  assert.equal(r.proposals.length, 0);
  assert.equal(r.notChecked.length, 2);
});

test("helpers parse notes, zones, durations and titles", () => {
  const n = parseAgentNote(NOTE);
  assert.deepEqual(n.tasks[0], { id: "u111", title: "Send the draft letter", step: "open the file, by Jan 5", hint: "Your task, high" });
  assert.equal(zonedToDate("2027-07-01T09:00:00", "America/New_York").toISOString(), "2027-07-01T13:00:00.000Z");
  assert.equal(durationMinutes("PT1H30M"), 90);
  assert.equal(sameTask("email", "email Georgia"), false);
});

test("apply queues each item once, even after DayBoot has dismissed it", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "dayboot-reconcile-"));
  try {
    for (const d of ["export", "sources"]) fs.mkdirSync(path.join(dir, d));
    fs.writeFileSync(path.join(dir, "export/today.json"), JSON.stringify(today()));
    fs.writeFileSync(path.join(dir, "export/TODAY.md"), markdown);
    const s = sources([tally]);
    for (const k of ["fastmail", "reminders", "config"]) fs.writeFileSync(path.join(dir, `sources/${k}.json`), JSON.stringify(s[k]));
    const now = at("09:54");
    assert.equal(runReconcile(dir, { now }).toQueue.length, 4);
    assert.equal(fs.existsSync(path.join(dir, "inbox")), false, "dry run writes nothing");
    const first = runReconcile(dir, { now, apply: true });
    assert.equal(first.alerts.length, 1);
    const files = fs.readdirSync(path.join(dir, "inbox"));
    assert.equal(files.length, 4);
    const ids = files.map((f) => JSON.parse(fs.readFileSync(path.join(dir, "inbox", f), "utf8")).eventId);
    fs.rmSync(path.join(dir, "inbox"), { recursive: true });
    fs.writeFileSync(path.join(dir, "state.json"), JSON.stringify({ plans: { [DAY]: { processedEventIds: ids, tasks: [] } } }));
    const second = runReconcile(dir, { now, apply: true });
    assert.deepEqual([second.toQueue, second.alerts], [[], []]);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test("history counts days per task and leaves out reflections", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "dayboot-history-"));
  try {
    const plan = (done) => ({ mantra: "private words", tasks: [{ title: "meditate", isCompleted: done }, { title: "Walk", isCompleted: true }] });
    fs.writeFileSync(path.join(dir, "state.json"), JSON.stringify({ plans: { "2026-12-20": plan(true), "2026-12-30": plan(true), "2026-12-31": plan(false), [DAY]: plan(true) } }));
    const h = taskHistory(dir, { task: "Meditate" });
    assert.deepEqual([h.daysWithPlan, h.daysCompleted], [3, 2]);
    assert.equal(taskHistory(dir).tasks.length, 2);
    assert.ok(!JSON.stringify(h).includes("private"));
    assert.throws(() => taskHistory(dir, { from: "last week" }));
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
