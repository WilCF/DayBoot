/**
 * DayBoot Core Logic (Cross-Platform ES Module, zero dependencies)
 * Mirrors apps/macos/Sources/DayBootCore/ so macOS and Web/iOS/Android share
 * identical behavior and JSON Schema v1 persistence (schemas/dayboot-state.v1.schema.json).
 */

export const SCHEMA_VERSION = 1;

export const MANTRAS = [
  "Consistency follows support, not pressure.",
  "Start tiny—contact counts as progress.",
  "Today's energy sets today's scope.",
  "Good enough finishes the job.",
  "Park the detour, keep the main thread.",
  "One visible step is plenty to begin.",
  "Curiosity beats self-criticism every time."
];

export const DEFAULT_DOPAMENU = [
  "10-min walk outside",
  "Make a good cup of tea",
  "Stretch neck & shoulders",
  "Listen to 1 favorite song",
  "Drink a full glass of water",
  "Text a friend something kind",
  "5 min of sunlight by a window",
  "Eat a real snack (protein)"
];

export const FRICTION_REASONS = [
  { id: "none", label: "Feels clear", nudge: "Looks clear—give it a real start time." },
  { id: "Unclear first step", label: "Unclear first step", nudge: "Shrink step one until someone watching through a window could see you do it." },
  { id: "Too many steps", label: "Too many steps", nudge: "Keep only the next two visible steps on today's sheet." },
  { id: "Low interest / cold", label: "Low interest / cold", nudge: "Pair it with music, a short timer sprint, or a buddy." },
  { id: "Emotional friction", label: "Emotional friction", nudge: "Name what feels heavy about it neutrally, then try a 2-minute warm-up." },
  { id: "Sensory / energy load", label: "Sensory / energy load", nudge: "Match scope to today's battery—cut duration or simplify." }
];

// Clean-room original public-domain coaching cards (Unlicense).
export const COACHING_CARDS = [
  {
    id: "tiny-start",
    title: "Hard to start",
    category: "Starting",
    shift: "Drop the threshold until starting feels effortless.",
    tryNow: "Pick one physical move under 30 seconds—open the file, grab the folder, or write a rough title.",
    note: "Momentum usually shows up after contact, rarely before."
  },
  {
    id: "frozen",
    title: "Stuck / frozen",
    category: "Starting",
    shift: "Calm your body first before chasing output.",
    tryNow: "Take three slow exhales, unclench your jaw, and notice what feels blocked: unclear steps, noise, low fuel, or worry.",
    note: "Treating freeze like laziness usually makes it stickier."
  },
  {
    id: "visible-step",
    title: "Vague task",
    category: "Starting",
    shift: "Replace abstract goals with a camera-visible action.",
    tryNow: "Rewrite it so an observer could literally see step one (e.g., \"Draft 3 bullets\" instead of \"Report\").",
    note: "Fuzzy tasks drain working memory before you even begin."
  },
  {
    id: "finish-line",
    title: "Unclear finish line",
    category: "Finishing",
    shift: "Define \"done enough\" before polishing forever.",
    tryNow: "Write one line describing the minimum acceptable result. Hit that line and close the loop.",
    note: "Perfectionism often hides inside \"just one more tweak.\""
  },
  {
    id: "warmup",
    title: "Cold, boring task",
    category: "Energy",
    shift: "Preview for two minutes instead of committing to finish.",
    tryNow: "Launch the 2-minute warm-up timer. Read the first page, lay out materials, or say the idea aloud.",
    note: "Low-stakes contact lowers resistance rapidly."
  },
  {
    id: "side-quest",
    title: "New idea mid-task",
    category: "Focus",
    shift: "Save the spark safely without abandoning your lane.",
    tryNow: "Open the Park tab, jot one short line, and return directly to the task in front of you.",
    note: "Your brain trusts a capture list it knows you will check."
  },
  {
    id: "time-drift",
    title: "Time slipping away",
    category: "Time",
    shift: "Put remaining time where your eyes can see it.",
    tryNow: "Start a visible focus block timer and add a small buffer for switching tasks.",
    note: "External clocks beat internal guesswork."
  },
  {
    id: "waiting-mode",
    title: "Stuck waiting on a meeting",
    category: "Time",
    shift: "Let a timer guard the appointment for you.",
    tryNow: "Enter the meeting time in Time Box, pick a safe 15- or 30-minute task, and stop checking the clock.",
    note: "You only need a clear exit bell, not an empty afternoon."
  },
  {
    id: "emotional-wall",
    title: "Heavy resistance / dread",
    category: "Feelings",
    shift: "Acknowledge what feels hard about the task first.",
    tryNow: "Name it neutrally—fear of judgment, past setbacks, boredom, or confusion—then shrink the task to 2 minutes.",
    note: "Removing shame unlocks movement faster than willpower."
  },
  {
    id: "self-criticism",
    title: "Harsh inner loop",
    category: "Feelings",
    shift: "Keep accountability without turning a slip into identity.",
    tryNow: "Separate the plain fact from the story about yourself. Then pick one tiny reset.",
    note: "Practical repair works; beating yourself up stalls you."
  },
  {
    id: "body-check",
    title: "Foggy or irritable",
    category: "Body & Rest",
    shift: "Scan basic needs before blaming your focus.",
    tryNow: "Sweep quickly: water, snack, meds, bathroom, stretch, brightness, noise, rest.",
    note: "Delayed body cues often masquerade as sudden burnout."
  },
  {
    id: "low-battery",
    title: "Low-energy day",
    category: "Body & Rest",
    shift: "Shrink the plan to match the battery you actually have.",
    tryNow: "Switch Capacity to Low / Minimum Viable Day. One anchor task + essentials + meditate is a full day.",
    note: "Protecting tomorrow matters more than forcing today."
  },
  {
    id: "attention-trail",
    title: "Hard to stop or switch",
    category: "Finishing",
    shift: "Leave breadcrumbs so stepping away feels safe.",
    tryNow: "Use the Wrap tab to note where you paused, tomorrow's first step, and one win.",
    note: "Clear stopping notes cut tomorrow's restart friction in half."
  }
];

export const COACHING_CATEGORIES = [...new Set(COACHING_CARDS.map((c) => c.category))];

const VAGUE_KEYWORDS = new Set([
  "presentation", "dissertation", "taxes", "tax", "website", "app", "project",
  "report", "essay", "paper", "thesis", "deck", "slides", "cleanup", "clean",
  "organize", "admin", "emails", "email", "inbox", "laundry", "errands",
  "groceries", "work", "study", "research", "planning", "plan", "budget",
  "finances", "portfolio", "resume", "cv", "house", "room", "garage", "closet"
]);

const ACTION_VERBS = new Set([
  "write", "draft", "edit", "send", "reply", "call", "email", "book", "schedule",
  "design", "build", "fix", "debug", "review", "read", "outline", "create",
  "pay", "submit", "upload", "download", "pack", "wash", "fold", "put", "walk",
  "stretch", "drink", "eat", "take", "buy", "order", "cancel", "renew", "text",
  "message", "refactor", "test", "ship", "deploy", "list", "sort", "clear",
  "open", "finish", "complete", "update", "record", "sketch", "meditate", "check",
  "measure", "cook", "prep", "sweep", "vacuum", "water", "file", "print", "sign"
]);

export function makeId() {
  if (globalThis.crypto?.randomUUID) return globalThis.crypto.randomUUID();
  return "id-" + Math.random().toString(16).slice(2) + "-" + Date.now().toString(16);
}

/**
 * Logical day key honoring resetHour (0-11). Default 4 AM keeps late nights on yesterday.
 */
export function dayKey(date = new Date(), resetHour = 4) {
  const clamped = Math.max(0, Math.min(23, Number(resetHour) || 0));
  const adjusted = new Date(date.getTime() - clamped * 60 * 60 * 1000);
  const y = adjusted.getFullYear();
  const m = String(adjusted.getMonth() + 1).padStart(2, "0");
  const d = String(adjusted.getDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
}

export function defaultSheetTitle(date = new Date()) {
  return date.toLocaleDateString(undefined, { weekday: "short", month: "short", day: "numeric" });
}

export function displayDate(date = new Date()) {
  return date.toLocaleDateString(undefined, { weekday: "long", month: "long", day: "numeric", year: "numeric" });
}

export function nextQuarterHourMinutes(date = new Date()) {
  const mins = date.getHours() * 60 + date.getMinutes();
  const rounded = Math.ceil((mins + 1) / 15) * 15;
  return rounded % 1440;
}

export function minutesToHHMM(mins) {
  const m = Math.max(0, Math.min(1439, Number(mins) || 0));
  const h = Math.floor(m / 60);
  const r = m % 60;
  return `${String(h).padStart(2, "0")}:${String(r).padStart(2, "0")}`;
}

export function hhmmToMinutes(hhmm) {
  if (typeof hhmm !== "string" || !/^\d{2}:\d{2}$/.test(hhmm)) return 540;
  const [h, m] = hhmm.split(":").map(Number);
  return Math.max(0, Math.min(1439, h * 60 + m));
}

export function looksLikeProject(title) {
  const trimmed = String(title || "").trim().toLowerCase();
  if (!trimmed || trimmed === "meditate") return false;
  const words = trimmed.split(/[^a-z0-9]+/).filter(Boolean);
  if (words.length === 0) return false;
  if (words.length >= 2 && ACTION_VERBS.has(words[0])) return false;
  if (words.length === 1 && !ACTION_VERBS.has(words[0])) return true;
  if (words.length <= 2 && words.some((w) => VAGUE_KEYWORDS.has(w))) return true;
  return false;
}

export function claritySuggestion(title) {
  const lower = String(title || "").toLowerCase();
  if (/presentation|slides|deck/.test(lower)) return 'Try: "Design slides 1–5" or "Outline 3 talking points"';
  if (/email|inbox/.test(lower)) return 'Try: "Reply to 3 oldest emails" or "Triage inbox for 15 min"';
  if (/tax|finance|budget/.test(lower)) return 'Try: "Download W-2 PDFs" or "Log this week\'s receipts"';
  if (/clean|organize|room|closet/.test(lower)) return 'Try: "Clear one desk surface" or "Put away 10 items"';
  if (/dissertation|paper|essay|report/.test(lower)) return 'Try: "Edit section 2 for 25 min" or "Draft intro paragraph"';
  if (/laundry/.test(lower)) return 'Try: "Start one load of darks" or "Fold the basket on the bed"';
  return 'Try a visible verb + clear edge (e.g., "Draft first 3 bullets").';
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
    pinnedDailyHabits: ["meditate"],
    dopamenuItems: [...DEFAULT_DOPAMENU]
  };
}

export function createDayPlan(key, now = new Date()) {
  return {
    dayKey: key,
    sheetTitle: defaultSheetTitle(now),
    createdAt: now.toISOString(),
    completedAt: null,
    bypassedEmergency: false,
    breathsCompleted: 0,
    ritualDone: false,
    capacity: "steady",
    bodyNeeds: { water: false, food: false, meds: false, movement: false, rest: false },
    tasks: [
      {
        id: makeId(),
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
    topPriorityStartMinutes: nextQuarterHourMinutes(now),
    topPriorityDurationMinutes: 45,
    calendarExported: false,
    waitingEventLabel: "",
    waitingEventStartMinutes: null,
    selfCare: "",
    mantra: "",
    shutdown: null
  };
}

export function ensurePinnedHabits(plan, settings) {
  const raw = Array.isArray(settings?.pinnedDailyHabits) ? settings.pinnedDailyHabits : ["meditate"];
  const list = raw.map((s) => String(s).trim()).filter(Boolean);
  if (!list.some((s) => s.toLowerCase() === "meditate")) list.unshift("meditate");

  for (const habit of list) {
    const exists = plan.tasks.some((t) => String(t.title).trim().toLowerCase() === habit.toLowerCase());
    if (!exists) {
      let openSlot = null;
      for (let i = 0; i < 5; i++) {
        if (!plan.tasks.some((t) => t.priorityTier === "small_task" && t.prioritySlotIndex === i)) {
          openSlot = i;
          break;
        }
      }
      const isMed = habit.toLowerCase() === "meditate";
      const task = {
        id: makeId(),
        title: habit,
        isPinnedDaily: true,
        isCompleted: false,
        bucket: "today",
        priorityTier: openSlot !== null ? "small_task" : null,
        prioritySlotIndex: openSlot,
        firstPhysicalStep: isMed ? "Sit down, start timer, close eyes" : "",
        doneEnough: isMed ? "Completed breathing session (even 2 minutes counts)" : "",
        estimatedMinutes: isMed ? 10 : 15,
        friction: "none",
        scheduledStartMinutes: null
      };
      if (isMed) plan.tasks.unshift(task);
      else plan.tasks.push(task);
    }
  }
}

export function createInitialState(now = new Date()) {
  const settings = defaultSettings();
  const key = dayKey(now, settings.resetHour);
  return {
    schemaVersion: SCHEMA_VERSION,
    plans: { [key]: createDayPlan(key, now) },
    sideQuests: [],
    settings
  };
}

export function getReadinessChecklist(plan, settings) {
  const hasMeditate = plan.tasks.some((t) => String(t.title).trim().toLowerCase() === "meditate");
  const todayTasks = plan.tasks.filter((t) => t.bucket === "today");
  const nonMeditateCount = todayTasks.filter((t) => String(t.title).trim().toLowerCase() !== "meditate").length;
  const hasDump = hasMeditate && (!settings.requireSecondDumpTask || nonMeditateCount >= 1);
  const hasTop = plan.tasks.some((t) => t.priorityTier === "top_priority");
  const needsImportant = settings.requireImportantTask && plan.capacity !== "low";
  const impCount = plan.tasks.filter((t) => t.priorityTier === "important").length;
  const hasImportant = !needsImportant || impCount >= 1;
  const hasTimeBox = Number.isInteger(plan.topPriorityStartMinutes) && Number(plan.topPriorityDurationMinutes) >= 5;
  const hasSelfCare = String(plan.selfCare || "").trim().length > 0;
  const hasMantra = String(plan.mantra || "").trim().length > 0;

  const items = [
    { id: "ritual", label: "3 deep breaths ritual", satisfied: Boolean(plan.ritualDone), stageKey: "ritual" },
    {
      id: "dump",
      label: settings.requireSecondDumpTask ? "Brain dump (meditate + at least 1 task)" : "Brain dump (includes meditate)",
      satisfied: hasDump,
      stageKey: "dump"
    },
    { id: "top", label: "Choose 1 top priority", satisfied: hasTop, stageKey: "prioritize" }
  ];
  if (needsImportant) {
    items.push({ id: "important", label: "Pick at least 1 important/urgent task", satisfied: hasImportant, stageKey: "prioritize" });
  }
  items.push(
    { id: "timebox", label: "Time-box your top priority", satisfied: hasTimeBox, stageKey: "timebox" },
    { id: "selfcare", label: "One self-care intention", satisfied: hasSelfCare, stageKey: "selfcare" },
    { id: "mantra", label: "Closing mantra", satisfied: hasMantra, stageKey: "closing" }
  );
  return items;
}

export function canCompleteBoot(plan, settings) {
  return getReadinessChecklist(plan, settings).every((i) => i.satisfied);
}

export function validateImportedState(rawText) {
  let parsed;
  try {
    parsed = JSON.parse(rawText);
  } catch {
    return { ok: false, error: "File is not valid JSON." };
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    return { ok: false, error: "Backup root must be a JSON object." };
  }
  if (!parsed.plans || typeof parsed.plans !== "object" || Array.isArray(parsed.plans)) {
    return { ok: false, error: "Backup must contain a 'plans' object." };
  }
  const keys = Object.keys(parsed.plans);
  if (keys.length === 0) {
    return { ok: false, error: "Backup contains no daily plans." };
  }
  for (const k of keys) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(k)) {
      return { ok: false, error: `Invalid date key in backup: ${k}` };
    }
    const p = parsed.plans[k];
    if (!p || typeof p !== "object" || !Array.isArray(p.tasks)) {
      return { ok: false, error: `Invalid plan entry for ${k}.` };
    }
    for (const t of p.tasks) {
      if (!t || typeof t.title !== "string" || !t.title.trim()) {
        return { ok: false, error: `Invalid task entry in ${k}.` };
      }
    }
  }
  if (!parsed.settings || typeof parsed.settings !== "object") {
    return { ok: false, error: "Backup must contain a 'settings' object." };
  }
  const rh = parsed.settings.resetHour;
  if (typeof rh !== "number" || rh < 0 || rh > 11) {
    return { ok: false, error: "Backup 'resetHour' must be between 0 and 11." };
  }
  if (!Array.isArray(parsed.sideQuests)) {
    parsed.sideQuests = [];
  }
  const mergedSettings = { ...defaultSettings(), ...parsed.settings };
  if (!Array.isArray(mergedSettings.pinnedDailyHabits) || mergedSettings.pinnedDailyHabits.length === 0) {
    mergedSettings.pinnedDailyHabits = ["meditate"];
  }
  if (!Array.isArray(mergedSettings.dopamenuItems) || mergedSettings.dopamenuItems.length === 0) {
    mergedSettings.dopamenuItems = [...DEFAULT_DOPAMENU];
  }
  return {
    ok: true,
    state: {
      schemaVersion: SCHEMA_VERSION,
      plans: parsed.plans,
      sideQuests: parsed.sideQuests.filter((q) => q && typeof q.text === "string" && q.text.trim()),
      settings: mergedSettings
    }
  };
}

function escapeICS(value) {
  return String(value || "")
    .replace(/\\/g, "\\\\")
    .replace(/,/g, "\\,")
    .replace(/;/g, "\\;")
    .replace(/\r?\n/g, "\\n");
}

function formatICSDateUTC(d) {
  const iso = d.toISOString().replace(/[-:]/g, "");
  return iso.slice(0, 15) + "Z";
}

export function generateTopPriorityICS(plan) {
  const top = plan.tasks.find((t) => t.priorityTier === "top_priority");
  if (!top || !Number.isInteger(plan.topPriorityStartMinutes)) return null;
  const [y, m, d] = plan.dayKey.split("-").map(Number);
  const start = new Date(y, m - 1, d, Math.floor(plan.topPriorityStartMinutes / 60), plan.topPriorityStartMinutes % 60, 0);
  const end = new Date(start.getTime() + Number(plan.topPriorityDurationMinutes || 45) * 60 * 1000);
  const desc = [
    top.firstPhysicalStep ? `First step: ${top.firstPhysicalStep}` : null,
    top.doneEnough ? `Done enough: ${top.doneEnough}` : null,
    plan.mantra ? `Mantra: ${plan.mantra}` : null
  ].filter(Boolean).join("\n");

  return [
    "BEGIN:VCALENDAR",
    "VERSION:2.0",
    "PRODID:-//DayBoot//Daily Time Box//EN",
    "BEGIN:VEVENT",
    `UID:${top.id}@dayboot.local`,
    `DTSTAMP:${formatICSDateUTC(new Date())}`,
    `DTSTART:${formatICSDateUTC(start)}`,
    `DTEND:${formatICSDateUTC(end)}`,
    `SUMMARY:★ ${escapeICS(top.title)}`,
    `DESCRIPTION:${escapeICS(desc)}`,
    "END:VEVENT",
    "END:VCALENDAR"
  ].join("\r\n");
}

export function escapeHtml(str) {
  return String(str ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

export function estimateStorageBytes(state) {
  return new TextEncoder().encode(JSON.stringify(state)).length;
}
