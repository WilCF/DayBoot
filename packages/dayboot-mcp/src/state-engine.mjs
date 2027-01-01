/**
 * Standalone cross-platform state engine for Windows, Linux, Raspberry Pi, and headless hubs.
 * Mirrors apps/macos/Sources/DayBootCore/Store.swift and apps/mobile/src/core.mjs
 * using the exact same schemas/dayboot-state.v1.schema.json contract.
 */
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { getPaths, resolveDataDir, isSafeUri, ALLOWED_OPS } from "./bridge.mjs";

const MAX_INBOX_BYTES = 256 * 1024;
const MAX_STATE_BYTES = 20 * 1024 * 1024;

export function dayKeyFor(date = new Date(), resetHour = 4) {
  const clamped = Math.max(0, Math.min(23, Number(resetHour) || 0));
  const adjusted = new Date(date.getTime() - clamped * 60 * 60 * 1000);
  const y = adjusted.getFullYear();
  const m = String(adjusted.getMonth() + 1).padStart(2, "0");
  const d = String(adjusted.getDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
}

export function defaultSettings() {
  return {
    resetHour: 4,
    strictBlockerEnabled: true,
    lockOnWakeNewDay: true,
    requireImportantTask: true,
    requireSecondDumpTask: true,
    gentleSoundsEnabled: true,
    bodyCheckIntervalMinutes: 90,
    guidedStepMode: false,
    syncFolderPath: null,
    exportPrivateReflections: false,
    pinnedDailyHabits: ["meditate"],
    dopamenuItems: [
      "10-min walk outside",
      "Make a good cup of tea",
      "Stretch neck & shoulders",
      "Listen to 1 favorite song",
      "Drink a full glass of water",
      "Text a friend something kind",
      "5 min of sunlight by a window",
      "Eat a real snack (protein)"
    ]
  };
}

export function createDayPlan(key, now = new Date()) {
  const title = now.toLocaleDateString("en-US", { weekday: "short", month: "short", day: "numeric" });
  return {
    dayKey: key,
    sheetTitle: title,
    createdAt: now.toISOString(),
    completedAt: null,
    bypassedEmergency: false,
    breathsCompleted: 0,
    ritualDone: false,
    capacity: "steady",
    bodyNeeds: { water: false, food: false, meds: false, movement: false, rest: false },
    tasks: [
      {
        id: crypto.randomUUID(),
        title: "meditate",
        isPinnedDaily: true,
        isCompleted: false,
        bucket: "today",
        priorityTier: "small_task",
        prioritySlotIndex: 0,
        firstPhysicalStep: "Sit down, start timer, close eyes",
        doneEnough: "Completed breathing session (even 2 minutes counts)",
        estimatedMinutes: 10,
        friction: "none",
        scheduledStartMinutes: null
      }
    ],
    topPriorityStartMinutes: Math.ceil((now.getHours() * 60 + now.getMinutes() + 1) / 15) * 15 % 1440,
    topPriorityDurationMinutes: 45,
    calendarExported: false,
    waitingEventLabel: "",
    waitingEventStartMinutes: null,
    selfCare: "",
    mantra: "",
    shutdown: null,
    inboxSuggestions: [],
    processedEventIds: []
  };
}

export function atomicWriteFile(filePath, content) {
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  const tmp = `${filePath}.${process.pid}.${crypto.randomUUID().slice(0, 6)}.tmp`;
  fs.writeFileSync(tmp, content, { encoding: "utf8", mode: 0o600 });
  fs.renameSync(tmp, filePath);
}

export function validateStateObject(parsed) {
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    return { ok: false, error: "State root must be a JSON object." };
  }
  if (!parsed.plans || typeof parsed.plans !== "object" || Array.isArray(parsed.plans)) {
    return { ok: false, error: "State must contain a 'plans' object." };
  }
  const keys = Object.keys(parsed.plans);
  if (keys.length === 0) return { ok: false, error: "State contains no daily plans." };
  for (const k of keys) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(k)) return { ok: false, error: `Invalid date key: ${k}` };
    const p = parsed.plans[k];
    if (!p || typeof p !== "object" || !Array.isArray(p.tasks)) {
      return { ok: false, error: `Invalid plan entry for ${k}.` };
    }
    for (const t of p.tasks) {
      if (!t || typeof t.title !== "string" || !t.title.trim()) {
        return { ok: false, error: `Invalid task entry in ${k}.` };
      }
      if (t.origin?.uri && !isSafeUri(t.origin.uri)) {
        return { ok: false, error: `Unsafe origin URI in task '${t.title}'.` };
      }
    }
  }
  if (!parsed.settings || typeof parsed.settings !== "object") {
    return { ok: false, error: "State must contain a 'settings' object." };
  }
  const rh = parsed.settings.resetHour;
  if (typeof rh !== "number" || rh < 0 || rh > 11) {
    return { ok: false, error: "settings.resetHour must be between 0 and 11." };
  }
  const mergedSettings = { ...defaultSettings(), ...parsed.settings };
  if (!Array.isArray(mergedSettings.pinnedDailyHabits) || mergedSettings.pinnedDailyHabits.length === 0) {
    mergedSettings.pinnedDailyHabits = ["meditate"];
  }
  return {
    ok: true,
    state: {
      schemaVersion: 1,
      plans: parsed.plans,
      sideQuests: Array.isArray(parsed.sideQuests)
        ? parsed.sideQuests.filter((q) => q && typeof q.text === "string" && q.text.trim())
        : [],
      settings: mergedSettings
    }
  };
}

export function loadOrCreateState(dataDir = resolveDataDir(), now = new Date()) {
  const paths = getPaths(dataDir);
  fs.mkdirSync(paths.dataDir, { recursive: true });
  fs.mkdirSync(paths.exportDir, { recursive: true });
  fs.mkdirSync(paths.inboxDir, { recursive: true });

  let state = null;
  if (fs.existsSync(paths.stateFile)) {
    const raw = fs.readFileSync(paths.stateFile, "utf8");
    const checked = validateStateObject(JSON.parse(raw));
    if (checked.ok) state = checked.state;
  }
  if (!state) {
    const settings = defaultSettings();
    const key = dayKeyFor(now, settings.resetHour);
    state = { schemaVersion: 1, plans: { [key]: createDayPlan(key, now) }, sideQuests: [], settings };
  }
  const key = dayKeyFor(now, state.settings.resetHour);
  if (!state.plans[key]) {
    state.plans[key] = createDayPlan(key, now);
  }
  return { state, currentKey: key };
}

export function saveStateAndExports(state, dataDir = resolveDataDir(), now = new Date()) {
  const checked = validateStateObject(state);
  if (!checked.ok) throw new Error(checked.error);
  const paths = getPaths(dataDir);
  const serialized = JSON.stringify(checked.state, null, 2) + "\n";
  if (Buffer.byteLength(serialized, "utf8") > MAX_STATE_BYTES) {
    throw new Error("State payload exceeds 20 MB safety limit.");
  }
  atomicWriteFile(paths.stateFile, serialized);
  return exportStateOutputs(checked.state, dataDir, now);
}

function buildTodayExport(state, plan, now = new Date()) {
  const includePrivate = Boolean(state.settings?.exportPrivateReflections);
  const toExportTask = (t) => ({
    id: t.id,
    title: t.title,
    isCompleted: Boolean(t.isCompleted),
    isPinnedDaily: Boolean(t.isPinnedDaily),
    firstPhysicalStep: t.firstPhysicalStep || null,
    doneEnough: t.doneEnough || null,
    estimatedMinutes: Number(t.estimatedMinutes || 30),
    origin: t.origin || null
  });
  const top = plan.tasks.find((t) => t.priorityTier === "top_priority");
  const important = plan.tasks.filter((t) => t.priorityTier === "important");
  const smallTasks = plan.tasks.filter((t) => t.priorityTier === "small_task");
  const unprioritizedDump = plan.tasks.filter((t) => t.bucket === "today" && !t.priorityTier);
  const openParked = (state.sideQuests || []).filter((q) => !q.promotedToDayKey);

  return {
    schemaVersion: 1,
    dayKey: plan.dayKey,
    sheetTitle: plan.sheetTitle,
    capacity: plan.capacity,
    isUnlocked: Boolean(plan.completedAt || plan.bypassedEmergency),
    topPriority: top ? toExportTask(top) : null,
    important: important.map(toExportTask),
    smallTasks: smallTasks.map(toExportTask),
    unprioritizedDump: unprioritizedDump.map(toExportTask),
    suggestedCount: (plan.inboxSuggestions || []).length,
    parkedSideQuests: openParked.map((q) => ({ id: q.id, text: q.text, origin: q.origin || null })),
    waitingEvent: plan.waitingEventLabel || null,
    selfCare: includePrivate && plan.selfCare ? plan.selfCare : null,
    mantra: includePrivate && plan.mantra ? plan.mantra : null,
    bodyNeeds: includePrivate ? plan.bodyNeeds : null,
    shutdown: includePrivate ? plan.shutdown : null,
    updatedAt: now.toISOString()
  };
}

function buildTodayMarkdown(state, plan) {
  const includePrivate = Boolean(state.settings?.exportPrivateReflections);
  const fmt = (t) => {
    const box = t.isCompleted ? "[x]" : "[ ]";
    const prov = t.origin?.provider ? ` \`[${t.origin.provider}]\`` : "";
    let line = `- ${box} **${t.title}** (${t.estimatedMinutes || 30}m)${prov}`;
    if (t.firstPhysicalStep) line += `\n  - First step: ${t.firstPhysicalStep}`;
    if (t.doneEnough) line += `\n  - Done enough: ${t.doneEnough}`;
    if (t.origin?.uri && isSafeUri(t.origin.uri)) line += `\n  - Source: ${t.origin.uri}`;
    return line;
  };
  const top = plan.tasks.find((t) => t.priorityTier === "top_priority");
  const important = plan.tasks.filter((t) => t.priorityTier === "important");
  const smallTasks = plan.tasks.filter((t) => t.priorityTier === "small_task");
  const unprioritized = plan.tasks.filter((t) => t.bucket === "today" && !t.priorityTier);
  const openParked = (state.sideQuests || []).filter((q) => !q.promotedToDayKey);

  const lines = [
    `# DayBoot — ${plan.sheetTitle}`,
    "",
    `- **Date:** ${plan.dayKey}`,
    `- **Capacity:** ${plan.capacity}`,
    `- **Morning sheet:** ${plan.completedAt || plan.bypassedEmergency ? "Completed" : "In progress"}`
  ];
  if (Number.isInteger(plan.topPriorityStartMinutes)) {
    const h = String(Math.floor(plan.topPriorityStartMinutes / 60)).padStart(2, "0");
    const m = String(plan.topPriorityStartMinutes % 60).padStart(2, "0");
    lines.push(`- **Top Priority time box:** ${h}:${m} (${plan.topPriorityDurationMinutes || 45} min)`);
  }
  if (plan.waitingEventLabel) {
    lines.push(`- **Guarded appointment:** ${plan.waitingEventLabel}`);
  }
  lines.push("", "## Top Priority", top ? fmt(top) : "_Not chosen yet._");
  if (important.length) lines.push("", "## Important or Urgent", ...important.map(fmt));
  if (smallTasks.length) lines.push("", "## Small Tasks", ...smallTasks.map(fmt));
  if (unprioritized.length) lines.push("", "## Unprioritized Dump", ...unprioritized.map(fmt));
  if ((plan.inboxSuggestions || []).length) {
    lines.push("", `## Suggested From Tools (${plan.inboxSuggestions.length})`);
    for (const s of plan.inboxSuggestions) {
      const tag = s.origin?.provider ? ` [${s.origin.provider}]` : "";
      lines.push(`- ${s.title}${tag}`);
    }
  }
  if (openParked.length) {
    lines.push("", "## Parked Side Quests", ...openParked.map((q) => `- ${q.text}`));
  }
  if (includePrivate) {
    lines.push("", "## Private Reflections (Opt-in)");
    if (plan.selfCare) lines.push(`- **Self care:** ${plan.selfCare}`);
    if (plan.mantra) lines.push(`- **Mantra:** ${plan.mantra}`);
    if (plan.shutdown?.whereIStopped) lines.push(`- **Stopped at:** ${plan.shutdown.whereIStopped}`);
    if (plan.shutdown?.nextFirstStep) lines.push(`- **Next first step:** ${plan.shutdown.nextFirstStep}`);
    if (plan.shutdown?.oneWin) lines.push(`- **One win:** ${plan.shutdown.oneWin}`);
  }
  return lines.join("\n") + "\n";
}

export function exportStateOutputs(state, dataDir = resolveDataDir(), now = new Date()) {
  const paths = getPaths(dataDir);
  const key = dayKeyFor(now, state.settings?.resetHour ?? 4);
  const plan = state.plans[key] || createDayPlan(key, now);
  const todayObj = buildTodayExport(state, plan, now);
  const jsonText = JSON.stringify(todayObj, null, 2) + "\n";
  const mdText = buildTodayMarkdown(state, plan);

  const targets = [paths.exportDir];
  const mirror = state.settings?.syncFolderPath;
  if (typeof mirror === "string" && mirror.trim()) {
    targets.push(path.resolve(mirror.trim()));
  }
  for (const dir of targets) {
    atomicWriteFile(path.join(dir, "today.json"), jsonText);
    atomicWriteFile(path.join(dir, "TODAY.md"), mdText);
    if (dir !== paths.exportDir) {
      fs.mkdirSync(path.join(dir, "inbox"), { recursive: true });
    }
  }
  return { today: todayObj, markdown: mdText };
}

function moveFile(src, destDir) {
  fs.mkdirSync(destDir, { recursive: true });
  let dest = path.join(destDir, path.basename(src));
  if (fs.existsSync(dest)) {
    dest = path.join(destDir, `${crypto.randomUUID().slice(0, 8)}-${path.basename(src)}`);
  }
  fs.renameSync(src, dest);
}

/**
 * Standalone Node inbox ingestor for Windows, Linux, and Raspberry Pi hubs.
 * Mirrors Store.swift's exact validation, deduplication, processed/rejected semantics.
 */
export function ingestInboxInNode(dataDir = resolveDataDir(), now = new Date()) {
  const { state, currentKey } = loadOrCreateState(dataDir, now);
  const plan = state.plans[currentKey];
  if (!Array.isArray(plan.inboxSuggestions)) plan.inboxSuggestions = [];
  if (!Array.isArray(plan.processedEventIds)) plan.processedEventIds = [];

  const paths = getPaths(dataDir);
  const inboxDirs = [paths.inboxDir];
  const mirror = state.settings?.syncFolderPath;
  if (typeof mirror === "string" && mirror.trim()) {
    const mirrorInbox = path.join(path.resolve(mirror.trim()), "inbox");
    if (mirrorInbox !== paths.inboxDir) inboxDirs.push(mirrorInbox);
  }

  let processed = 0;
  let rejected = 0;
  let duplicates = 0;
  let changed = false;

  for (const dir of inboxDirs) {
    if (!fs.existsSync(dir)) continue;
    const files = fs.readdirSync(dir).filter((f) => f.endsWith(".json") && !f.startsWith(".")).sort();
    const procDir = path.join(dir, "processed");
    const rejDir = path.join(dir, "rejected");

    for (const file of files) {
      const full = path.join(dir, file);
      const stat = fs.statSync(full);
      if (stat.size <= 0 || stat.size > MAX_INBOX_BYTES) {
        moveFile(full, rejDir);
        rejected += 1;
        continue;
      }
      let evt;
      try {
        evt = JSON.parse(fs.readFileSync(full, "utf8"));
      } catch {
        moveFile(full, rejDir);
        rejected += 1;
        continue;
      }
      if (!evt || evt.schemaVersion !== 1 || !evt.eventId || !ALLOWED_OPS.has(evt.op) || !isSafeUri(evt.origin?.uri)) {
        moveFile(full, rejDir);
        rejected += 1;
        continue;
      }
      if (plan.processedEventIds.includes(evt.eventId)) {
        moveFile(full, procDir);
        duplicates += 1;
        continue;
      }

      let ok = true;
      if (evt.op === "propose_task") {
        const title = String(evt.title || "").trim().slice(0, 240);
        if (!title) ok = false;
        else {
          const extId = evt.origin?.externalId;
          const prov = evt.origin?.provider;
          const isDup = (extId && prov)
            ? plan.tasks.some((t) => t.origin?.provider === prov && t.origin?.externalId === extId) ||
              plan.inboxSuggestions.some((s) => s.origin?.provider === prov && s.origin?.externalId === extId)
            : plan.tasks.some((t) => t.title.toLowerCase() === title.toLowerCase()) ||
              plan.inboxSuggestions.some((s) => s.title.toLowerCase() === title.toLowerCase());
          if (isDup) {
            plan.processedEventIds.push(evt.eventId);
            duplicates += 1;
            moveFile(full, procDir);
            continue;
          }
          plan.inboxSuggestions.push({
            id: evt.eventId,
            title,
            firstPhysicalStep: String(evt.firstPhysicalStep || "").slice(0, 280),
            doneEnough: String(evt.doneEnough || "").slice(0, 280),
            estimatedMinutes: Math.max(1, Math.min(720, Math.round(Number(evt.estimatedMinutes) || 30))),
            createdAt: now.toISOString(),
            origin: evt.origin || undefined
          });
        }
      } else if (evt.op === "park_side_quest") {
        const text = String(evt.title || "").trim().slice(0, 240);
        if (!text) ok = false;
        else state.sideQuests.unshift({ id: crypto.randomUUID(), text, createdAt: now.toISOString(), promotedToDayKey: null, origin: evt.origin || undefined });
      } else if (evt.op === "complete_task") {
        const q = String(evt.title || "").trim().toLowerCase();
        const target = plan.tasks.find((t) =>
          (evt.taskId && t.id === evt.taskId) ||
          (evt.origin?.externalId && t.origin?.provider === evt.origin?.provider && t.origin?.externalId === evt.origin?.externalId) ||
          (q && (t.title.toLowerCase() === q || t.title.toLowerCase().includes(q)))
        );
        if (!target) ok = false;
        else target.isCompleted = true;
      } else if (evt.op === "save_shutdown_note") {
        plan.shutdown = {
          whereIStopped: String(evt.whereIStopped || plan.shutdown?.whereIStopped || "").slice(0, 400),
          nextFirstStep: String(evt.nextFirstStep || plan.shutdown?.nextFirstStep || "").slice(0, 400),
          oneWin: String(evt.oneWin || plan.shutdown?.oneWin || "").slice(0, 400),
          completedAt: now.toISOString()
        };
      }

      if (ok) {
        plan.processedEventIds.push(evt.eventId);
        if (plan.processedEventIds.length > 500) plan.processedEventIds = plan.processedEventIds.slice(-500);
        processed += 1;
        changed = true;
        moveFile(full, procDir);
      } else {
        rejected += 1;
        moveFile(full, rejDir);
      }
    }
  }

  if (changed || !fs.existsSync(paths.todayJson) || !fs.existsSync(paths.todayMd)) {
    saveStateAndExports(state, dataDir, now);
  }
  return { processed, rejected, duplicates };
}
