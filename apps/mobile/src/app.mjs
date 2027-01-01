/**
 * DayBoot Cross-Platform PWA UI (iPhone, Android, Desktop Web)
 * Zero runtime dependencies. Renders all user text via textContent (never raw innerHTML).
 */

import {
  SCHEMA_VERSION,
  MANTRAS,
  FRICTION_REASONS,
  COACHING_CARDS,
  COACHING_CATEGORIES,
  makeId,
  dayKey,
  displayDate,
  minutesToHHMM,
  hhmmToMinutes,
  looksLikeProject,
  claritySuggestion,
  createInitialState,
  createDayPlan,
  ensurePinnedHabits,
  getReadinessChecklist,
  canCompleteBoot,
  validateImportedState,
  generateTopPriorityICS,
  estimateStorageBytes,
  isSafeUri,
  applyInboxEvent,
  parseAgentBrief,
  renderTodayMarkdown,
  renderTodayJSON
} from "./core.mjs";

const STORAGE_KEY = "dayboot.state.v1";
const HUB_CFG_KEY = "dayboot.hub.v1";
const STAGE_ORDER = ["ritual", "setup", "dump", "edit", "prioritize", "timebox", "selfcare", "closing"];
const TIER_SLOTS = [
  { tier: "top_priority", slot: 0, label: "top priority" },
  { tier: "important", slot: 0, label: "important or urgent" },
  { tier: "important", slot: 1, label: "important or urgent" },
  { tier: "important", slot: 2, label: "important or urgent" },
  { tier: "small_task", slot: 0, label: "small task" },
  { tier: "small_task", slot: 1, label: "small task" },
  { tier: "small_task", slot: 2, label: "small task" },
  { tier: "small_task", slot: 3, label: "small task" },
  { tier: "small_task", slot: 4, label: "small task" }
];

// Minimal safe DOM builder
function el(tag, attrs = {}, children = []) {
  const node = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v === null || v === undefined || v === false) continue;
    if (k === "class") node.className = v;
    else if (k === "text") node.textContent = String(v);
    else if (k.startsWith("on") && typeof v === "function") node.addEventListener(k.slice(2).toLowerCase(), v);
    else if (v === true) node.setAttribute(k, "");
    else node.setAttribute(k, String(v));
  }
  for (const child of Array.isArray(children) ? children : [children]) {
    if (child === null || child === undefined || child === false) continue;
    node.append(typeof child === "string" || typeof child === "number" ? document.createTextNode(String(child)) : child);
  }
  return node;
}

function announce(msg) {
  const box = document.getElementById("live-announcer");
  if (box) box.textContent = msg;
}

function loadState() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (raw) {
      const checked = validateImportedState(raw);
      if (checked.ok) return checked.state;
    }
  } catch {
    // Fallback cleanly to initial state
  }
  return createInitialState();
}

const state = loadState();
let currentKey = dayKey(new Date(), state.settings.resetHour);

function ensureToday() {
  currentKey = dayKey(new Date(), state.settings.resetHour);
  if (!state.plans[currentKey]) {
    state.plans[currentKey] = createDayPlan(currentKey);
  }
  ensurePinnedHabits(state.plans[currentKey], state.settings);
}

function saveState() {
  state.schemaVersion = SCHEMA_VERSION;
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
  } catch {
    // Ignore quota exceptions gracefully; status banner warns user
  }
}

ensureToday();
saveState();

function currentPlan() {
  ensureToday();
  return state.plans[currentKey];
}

function prevPlan() {
  const prevKeys = Object.keys(state.plans).filter((k) => k < currentKey).sort().reverse();
  return prevKeys.length ? state.plans[prevKeys[0]] : null;
}

// App view state
const params = new URLSearchParams(location.search);
let viewMode = params.get("view") === "boot" || !currentPlan().completedAt ? "boot" : "companion";
if (params.get("tab")) viewMode = "companion";
let activeTab = ["today", "park", "stuck", "wrap", "history", "setup", "settings"].includes(params.get("tab")) ? params.get("tab") : "today";
let guidedStepIndex = 0;
let selectedCoachCategory = COACHING_CATEGORIES[0];
let breathPhase = "Ready";
let breathRunning = false;
let breathTimer = null;
let expandedEditId = null;
let showSuggestedTray = false;
let showPasteBrief = false;
let statusMessage = "";

// Handle Android Share Target & iOS Shortcuts URL handoff (?share_title=... or ?dump=...)
function ingestShareParams() {
  const sTitle = params.get("share_title") || params.get("dump") || params.get("title") || "";
  const sText = params.get("share_text") || "";
  const sUrl = params.get("share_url") || params.get("url") || "";
  const combined = (sTitle || sText).trim();
  if (!combined && !sUrl) return;
  const title = combined || sUrl;
  const evt = {
    schemaVersion: 1,
    eventId: `share-${makeId()}`,
    op: "propose_task",
    createdAt: new Date().toISOString(),
    title: title.slice(0, 240),
    origin: {
      provider: params.get("provider") || "share",
      kind: "manual",
      uri: sUrl && isSafeUri(sUrl) ? sUrl : undefined
    }
  };
  const res = applyInboxEvent(state, currentPlan(), evt);
  if (res.applied) {
    saveState();
    showSuggestedTray = true;
    statusMessage = `Added "${title.slice(0, 40)}" to Suggested tray.`;
    viewMode = "boot";
  }
  history.replaceState(null, "", location.pathname);
}
ingestShareParams();

// Focus Timer + optional Screen Wake Lock
let focusInterval = null;
let focusLabel = "";
let focusRemaining = 0;
let focusTotal = 0;
let wakeLock = null;

async function requestWakeLock() {
  try {
    if ("wakeLock" in navigator && !wakeLock) {
      wakeLock = await navigator.wakeLock.request("screen");
    }
  } catch {
    // Optional progressive enhancement
  }
}

function releaseWakeLock() {
  if (wakeLock) {
    wakeLock.release().catch(() => {});
    wakeLock = null;
  }
}

function startFocusTimer(label, minutes) {
  stopFocusTimer();
  focusLabel = label;
  focusTotal = Math.max(1, minutes * 60);
  focusRemaining = focusTotal;
  requestWakeLock();
  announce(`Started ${minutes} minute timer for ${label}`);
  focusInterval = setInterval(() => {
    focusRemaining -= 1;
    if (focusRemaining <= 0) {
      focusRemaining = 0;
      stopFocusTimer();
      announce(`Timer finished: ${label}`);
      playGentleTone();
      render();
      return;
    }
    const clock = document.getElementById("focus-timer-clock");
    if (clock) {
      clock.textContent = formatMMSS(focusRemaining);
    }
  }, 1000);
  render();
}

function stopFocusTimer() {
  if (focusInterval) clearInterval(focusInterval);
  focusInterval = null;
  focusRemaining = 0;
  releaseWakeLock();
}

function playGentleTone() {
  if (!state.settings.gentleSoundsEnabled) return;
  try {
    const ctx = new (window.AudioContext || window.webkitAudioContext)();
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = "sine";
    osc.frequency.value = 528;
    gain.gain.setValueAtTime(0.06, ctx.currentTime);
    gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.6);
    osc.connect(gain);
    gain.connect(ctx.destination);
    osc.start();
    osc.stop(ctx.currentTime + 0.6);
  } catch {
    // Audio optional
  }
}

function formatMMSS(sec) {
  const m = Math.floor(sec / 60);
  const s = sec % 60;
  return `${m}:${String(s).padStart(2, "0")}`;
}

function runBreathCycle() {
  const plan = currentPlan();
  breathRunning = true;
  breathPhase = "Breathe in…";
  announce("Breathe in for 4 seconds");
  render();

  breathTimer = setTimeout(() => {
    breathPhase = "Hold gently…";
    announce("Hold gently for 2 seconds");
    render();

    breathTimer = setTimeout(() => {
      breathPhase = "Exhale slowly…";
      announce("Exhale slowly for 6 seconds");
      render();

      breathTimer = setTimeout(() => {
        plan.breathsCompleted = Math.min(3, (plan.breathsCompleted || 0) + 1);
        playGentleTone();
        if (plan.breathsCompleted >= 3) {
          plan.ritualDone = true;
          breathRunning = false;
          breathPhase = "3 breaths complete";
          announce("Three breaths complete.");
          saveState();
          render();
        } else {
          saveState();
          runBreathCycle();
        }
      }, 6000);
    }, 2000);
  }, 4000);
}

function stopBreathCycle() {
  if (breathTimer) clearTimeout(breathTimer);
  breathTimer = null;
  breathRunning = false;
}

// MARK: - Render Root

function render() {
  const app = document.getElementById("app");
  const focusedId = document.activeElement?.id || null;
  app.replaceChildren();
  app.append(renderHeader());

  const main = el("main", { id: "main-content", class: "main-area" });
  if (viewMode === "boot") {
    main.append(renderBootSheet());
  } else {
    main.append(renderCompanionView());
  }
  app.append(main);

  if (viewMode === "companion") {
    app.append(renderBottomNav());
  }

  if (focusedId) {
    const again = document.getElementById(focusedId);
    if (again) again.focus({ preventScroll: true });
  }
}

function renderHeader() {
  const plan = currentPlan();
  const checklist = getReadinessChecklist(plan, state.settings);
  const doneCount = checklist.filter((i) => i.satisfied).length;

  const actions = [];
  if (viewMode === "boot") {
    actions.push(
      el("button", {
        type: "button",
        class: "btn btn-ghost btn-compact",
        text: state.settings.guidedStepMode ? "Full sheet" : "One step at a time",
        onclick: () => {
          state.settings.guidedStepMode = !state.settings.guidedStepMode;
          saveState();
          render();
        }
      }),
      el("div", { class: "progress-wrap" }, [
        el("div", { class: "progress-bar", "aria-hidden": "true" }, [
          el("div", { class: "progress-fill", style: `width:${Math.round((doneCount / checklist.length) * 100)}%` })
        ]),
        el("span", { text: `${doneCount}/${checklist.length} ready` })
      ])
    );
    if (plan.completedAt || plan.bypassedEmergency) {
      actions.push(el("button", {
        type: "button",
        class: "btn btn-ghost btn-compact",
        text: "Companion",
        onclick: () => { viewMode = "companion"; render(); }
      }));
    }
  } else {
    actions.push(el("button", {
      type: "button",
      class: "btn btn-ghost btn-compact",
      text: "Morning Sheet",
      onclick: () => { viewMode = "boot"; render(); }
    }));
  }

  return el("header", { class: "top-header" }, [
    el("div", { class: "header-inner" }, [
      el("div", {}, [
        el("h1", { class: "brand-title", text: viewMode === "boot" ? "Plan Your Day in 15 minutes" : plan.sheetTitle }),
        el("p", { class: "brand-date", text: viewMode === "boot" ? `Today's Date: ${displayDate()}` : (plan.mantra || displayDate()) })
      ]),
      el("div", { class: "header-actions" }, actions)
    ])
  ]);
}

// MARK: - Morning Boot Sheet

function renderBootSheet() {
  const plan = currentPlan();
  const card = el("div", { class: "sheet-card" });

  card.append(
    el("div", { class: "banner-sage" }, [
      el("h2", { text: "You got this." }),
      plan.capacity === "low" ? el("p", { text: "Minimum Viable Day active — gentle scope, zero guilt." }) : null
    ])
  );

  if (state.settings.guidedStepMode) {
    const bar = el("nav", { class: "stepper-bar", "aria-label": "Planning steps" });
    STAGE_ORDER.forEach((key, idx) => {
      bar.append(el("button", {
        type: "button",
        class: `chip ${idx === guidedStepIndex ? "selected" : ""}`,
        text: `${idx + 1}. ${key.toUpperCase()}`,
        onclick: () => { guidedStepIndex = idx; render(); }
      }));
    });
    card.append(bar);
    card.append(renderStage(STAGE_ORDER[guidedStepIndex]));
    card.append(el("div", { class: "guided-footer" }, [
      el("button", {
        type: "button",
        class: "btn btn-soft",
        disabled: guidedStepIndex === 0,
        text: "Back",
        onclick: () => { guidedStepIndex = Math.max(0, guidedStepIndex - 1); render(); }
      }),
      el("span", { class: "meta-note", text: `Step ${guidedStepIndex + 1} of ${STAGE_ORDER.length}` }),
      el("button", {
        type: "button",
        class: "btn btn-dark",
        disabled: guidedStepIndex === STAGE_ORDER.length - 1,
        text: "Next",
        onclick: () => { guidedStepIndex = Math.min(STAGE_ORDER.length - 1, guidedStepIndex + 1); render(); }
      })
    ]));
  } else {
    for (const key of STAGE_ORDER) card.append(renderStage(key));
  }

  card.append(renderClosingBanner());
  return card;
}

function stageShell(key, railLabel, complete, content) {
  return el("section", { id: `stage-${key}`, class: "stage-row", "aria-labelledby": `heading-${key}` }, [
    el("div", { class: `stage-rail ${complete ? "complete" : ""}` }, [
      el("span", { text: railLabel }),
      complete ? el("span", { "aria-label": `${railLabel} complete`, text: "✓" }) : null
    ]),
    el("div", { class: "stage-body" }, content)
  ]);
}

function renderStage(key) {
  const plan = currentPlan();
  switch (key) {
    case "ritual": return renderRitualStage(plan);
    case "setup": return renderSetupStage(plan);
    case "dump": return renderDumpStage(plan);
    case "edit": return renderEditStage(plan);
    case "prioritize": return renderPrioritizeStage(plan);
    case "timebox": return renderTimeBoxStage(plan);
    case "selfcare": return renderSelfCareStage(plan);
    case "closing": return renderClosingStage(plan);
    default: return null;
  }
}

function renderRitualStage(plan) {
  const circleClass = breathPhase.startsWith("Breathe in")
    ? "breath-circle inhale"
    : breathPhase.startsWith("Exhale")
      ? "breath-circle exhale"
      : "breath-circle";

  const capOptions = [
    { id: "low", title: "Low / Minimum Viable Day", desc: "1 priority + essentials is a full win." },
    { id: "steady", title: "Steady", desc: "Normal pace with clear edges and breaks." },
    { id: "high", title: "High Energy", desc: "Strong energy — still schedule exits." }
  ];

  return stageShell("ritual", "RITUAL", plan.ritualDone, [
    el("h3", { id: "heading-ritual", class: "stage-title", text: "When you're ready, close your eyes and take 3 deep breaths." }),
    el("p", { class: "stage-sub", text: "4s in · 2s hold · 6s out — steady your body before organizing." }),
    el("div", { class: "breath-box" }, [
      el("div", { class: circleClass, role: "status", "aria-label": `${plan.breathsCompleted} of 3 breaths. ${breathPhase}` }, [
        el("span", { class: "breath-count", text: `${plan.breathsCompleted}/3` }),
        el("span", { class: "breath-label", text: "breaths" })
      ]),
      el("div", {}, [
        el("p", { style: "margin:0 0 8px;font-weight:700", text: breathPhase }),
        el("div", { class: "chip-wrap" }, !plan.ritualDone ? [
          el("button", {
            type: "button",
            class: "btn btn-dark",
            disabled: breathRunning,
            text: breathRunning ? "Breathing…" : "Guide 3 breaths",
            onclick: () => { if (!breathRunning) runBreathCycle(); }
          }),
          el("button", {
            type: "button",
            class: "btn btn-soft",
            text: "I did them already",
            onclick: () => {
              stopBreathCycle();
              plan.breathsCompleted = 3;
              plan.ritualDone = true;
              breathPhase = "3 breaths complete";
              saveState();
              render();
            }
          })
        ] : [
          el("span", { class: "badge badge-sage", text: "Grounded & ready" }),
          el("button", {
            type: "button",
            class: "btn btn-soft btn-compact",
            text: "Repeat",
            onclick: () => {
              stopBreathCycle();
              plan.breathsCompleted = 0;
              plan.ritualDone = false;
              breathPhase = "Ready";
              saveState();
              render();
            }
          })
        ])
      ])
    ]),
    el("p", { style: "font-size:13px;font-weight:700;margin:8px 0 4px", text: "How much energy arrived today?" }),
    el("div", { class: "capacity-grid" }, capOptions.map((c) =>
      el("button", {
        type: "button",
        class: `capacity-card ${plan.capacity === c.id ? "selected" : ""}`,
        "aria-pressed": String(plan.capacity === c.id),
        onclick: () => { plan.capacity = c.id; saveState(); render(); }
      }, [
        el("span", { text: c.title }),
        el("small", { text: c.desc })
      ])
    )),
    el("div", { class: "chip-wrap", role: "group", "aria-label": "Body needs check" }, [
      ["water", "Water"],
      ["food", "Food"],
      ["meds", "Meds"],
      ["movement", "Move"],
      ["rest", "Rest"]
    ].map(([k, lbl]) =>
      el("button", {
        type: "button",
        class: `chip ${plan.bodyNeeds[k] ? "selected" : ""}`,
        "aria-pressed": String(Boolean(plan.bodyNeeds[k])),
        text: `${plan.bodyNeeds[k] ? "✓ " : ""}${lbl}`,
        onclick: () => { plan.bodyNeeds[k] = !plan.bodyNeeds[k]; saveState(); render(); }
      })
    ))
  ]);
}

function renderSetupStage(plan) {
  const prev = prevPlan();
  const pinnedLower = new Set([...state.settings.pinnedDailyHabits.map((h) => h.toLowerCase()), "meditate"]);
  const carryover = prev
    ? prev.tasks.filter((t) => !t.isCompleted && t.bucket === "today" && !pinnedLower.has(t.title.toLowerCase()))
    : [];

  return stageShell("setup", "SETUP", true, [
    el("h3", { id: "heading-setup", class: "stage-title", text: "Rename today's sheet to your liking" }),
    el("label", { class: "sr-only", for: "sheet-title-input", text: "Today's sheet title" }),
    el("input", {
      id: "sheet-title-input",
      type: "text",
      value: plan.sheetTitle,
      placeholder: "e.g. Wednesday — Ship & Breathe",
      oninput: (e) => { plan.sheetTitle = e.target.value; saveState(); }
    }),
    prev?.shutdown?.nextFirstStep ? el("div", { class: "coach-card" }, [
      el("h4", { text: "Note left by yesterday-you:" }),
      el("p", { text: prev.shutdown.nextFirstStep }),
      el("button", {
        type: "button",
        class: "btn btn-dark btn-compact",
        text: "Add to Dump",
        onclick: () => {
          addTaskToToday(prev.shutdown.nextFirstStep);
          render();
        }
      })
    ]) : null,
    carryover.length ? el("div", { style: "margin-top:10px" }, [
      el("p", { class: "meta-note", text: "Unfinished from yesterday (tap to pull in, or leave behind):" }),
      el("div", { class: "chip-wrap" }, carryover.map((t) =>
        el("button", {
          type: "button",
          class: "chip",
          text: `+ ${t.title}`,
          onclick: () => { addTaskToToday(t.title, t); render(); }
        })
      ))
    ]) : null
  ]);
}

function addTaskToToday(title, template = null) {
  const plan = currentPlan();
  const trimmed = String(title || "").trim();
  if (!trimmed) return;
  if (trimmed.toLowerCase() === "meditate" && plan.tasks.some((t) => t.title.toLowerCase() === "meditate")) return;
  if (plan.tasks.some((t) => t.title.toLowerCase() === trimmed.toLowerCase())) return;
  plan.tasks.push({
    id: makeId(),
    title: trimmed,
    isPinnedDaily: false,
    isCompleted: false,
    bucket: "today",
    priorityTier: null,
    prioritySlotIndex: null,
    firstPhysicalStep: template?.firstPhysicalStep || "",
    doneEnough: template?.doneEnough || "",
    estimatedMinutes: template?.estimatedMinutes || 30,
    friction: template?.friction || "none",
    scheduledStartMinutes: null,
    origin: template?.origin || null
  });
  saveState();
}

function renderDumpStage(plan) {
  const nonMedCount = plan.tasks.filter((t) => t.bucket === "today" && t.title.toLowerCase() !== "meditate").length;
  const complete = plan.tasks.some((t) => t.title.toLowerCase() === "meditate") && (!state.settings.requireSecondDumpTask || nonMedCount >= 1);

  const input = el("input", {
    id: "dump-task-input",
    type: "text",
    placeholder: "Type a task and press Enter…"
  });
  const submit = () => {
    if (input.value.trim()) {
      addTaskToToday(input.value);
      input.value = "";
      render();
      document.getElementById("dump-task-input")?.focus();
    }
  };
  input.addEventListener("keydown", (e) => { if (e.key === "Enter") { e.preventDefault(); submit(); } });
  const suggestions = plan.inboxSuggestions || [];
  const briefArea = el("textarea", {
    id: "agent-brief-textarea",
    rows: 3,
    placeholder: "Paste Markdown `- [ ]` bullets or `dayboot-inbox.v1` JSON from any AI agent…"
  });

  return stageShell("dump", "DUMP", complete, [
    el("h3", { id: "heading-dump", class: "stage-title", text: "List all the tasks you have to do today" }),
    el("p", { class: "stage-sub", text: "Pinned daily habits (including 'meditate') appear automatically." }),
    suggestions.length > 0 ? el("div", { class: "coach-card", style: "margin-bottom:10px" }, [
      el("button", {
        type: "button",
        class: "btn btn-soft btn-compact",
        text: `${showSuggestedTray ? "▾" : "▸"} Suggested from your tools (${suggestions.length})`,
        onclick: () => { showSuggestedTray = !showSuggestedTray; render(); }
      }),
      showSuggestedTray ? el("div", { class: "task-list", style: "margin-top:8px" }, suggestions.slice(0, 8).map((s) =>
        el("div", { class: "task-row" }, [
          el("div", { class: "task-title" }, [
            el("div", { text: s.title, style: "font-weight:700" }),
            s.firstPhysicalStep ? el("div", { class: "meta-note", text: s.firstPhysicalStep }) : null
          ]),
          s.origin?.provider ? el("span", { class: "badge badge-sage", text: s.origin.provider }) : null,
          s.origin?.uri && isSafeUri(s.origin.uri) ? el("a", {
            href: s.origin.uri,
            target: "_blank",
            rel: "noopener noreferrer",
            class: "btn btn-soft btn-compact",
            text: "↗"
          }) : null,
          el("button", {
            type: "button",
            class: "btn btn-dark btn-compact",
            text: "Add",
            onclick: () => {
              plan.inboxSuggestions = plan.inboxSuggestions.filter((x) => x.id !== s.id);
              addTaskToToday(s.title, s);
              render();
            }
          }),
          el("button", {
            type: "button",
            class: "btn btn-soft btn-compact",
            text: "✕",
            "aria-label": `Dismiss ${s.title}`,
            onclick: () => {
              plan.inboxSuggestions = plan.inboxSuggestions.filter((x) => x.id !== s.id);
              saveState();
              render();
            }
          })
        ])
      )) : null
    ]) : null,
    el("div", { style: "margin-bottom:8px" }, [
      el("button", {
        type: "button",
        class: "btn btn-soft btn-compact",
        text: showPasteBrief ? "Hide Agent Brief" : "Paste Agent Brief",
        onclick: () => { showPasteBrief = !showPasteBrief; render(); }
      }),
      showPasteBrief ? el("div", { style: "margin-top:8px;display:flex;flex-direction:column;gap:6px" }, [
        briefArea,
        el("button", {
          type: "button",
          class: "btn btn-dark btn-compact",
          text: "Queue Suggestions",
          onclick: () => {
            const added = parseAgentBrief(briefArea.value, state, plan);
            if (added > 0) {
              saveState();
              showSuggestedTray = true;
              showPasteBrief = false;
              announce(`Added ${added} suggestions`);
            }
            render();
          }
        })
      ]) : null
    ]),
    el("div", { class: "input-row" }, [
      el("label", { class: "sr-only", for: "dump-task-input", text: "New task" }),
      input,
      el("button", { type: "button", class: "btn btn-dark", text: "Add", onclick: submit })
    ]),
    el("div", { class: "task-list" }, plan.tasks.map((t) =>
      el("div", { class: `task-row ${t.isPinnedDaily ? "pinned" : ""}` }, [
        el("span", { class: "task-title", text: t.title }),
        t.isPinnedDaily ? el("span", { class: "badge badge-sage", text: "DAILY" }) : null,
        t.origin?.provider ? el("span", { class: "badge badge-sage", text: t.origin.provider }) : null,
        t.origin?.uri && isSafeUri(t.origin.uri) ? el("a", {
          href: t.origin.uri,
          target: "_blank",
          rel: "noopener noreferrer",
          class: "btn btn-soft btn-compact",
          "aria-label": `Open source link for ${t.title}`,
          text: "↗"
        }) : null,
        t.priorityTier ? el("span", { class: `badge ${t.priorityTier === "top_priority" ? "badge-top" : t.priorityTier === "important" ? "badge-warn" : "badge-sage"}`, text: t.priorityTier.replace("_", " ") }) : null,
        !t.isPinnedDaily ? el("button", {
          type: "button",
          class: "btn btn-soft btn-compact",
          text: t.bucket === "today" ? "Park" : "Today",
          onclick: () => {
            t.bucket = t.bucket === "today" ? "parked" : "today";
            if (t.bucket === "parked") { t.priorityTier = null; t.prioritySlotIndex = null; }
            saveState();
            render();
          }
        }) : null,
        !t.isPinnedDaily ? el("button", {
          type: "button",
          class: "btn btn-soft btn-compact",
          "aria-label": `Remove ${t.title}`,
          text: "✕",
          onclick: () => {
            plan.tasks = plan.tasks.filter((x) => x.id !== t.id);
            saveState();
            render();
          }
        }) : null
      ])
    ))
  ]);
}

function renderEditStage(plan) {
  const todayTasks = plan.tasks.filter((t) => t.bucket === "today");
  const vagueCount = todayTasks.filter((t) => looksLikeProject(t.title)).length;

  return stageShell("edit", "EDIT", true, [
    el("h3", { id: "heading-edit", class: "stage-title", text: "Wait a sec. Make sure those are real tasks—not vague projects." }),
    el("p", { class: "stage-sub", text: '"Presentation" is hard to start; "Design slides 1–10" is clear.' }),
    vagueCount > 0 ? el("div", { class: "notice-box", text: `${vagueCount} item(s) look broad—clarify the first visible step below.` }) : null,
    ...todayTasks.map((t) => {
      const isVague = looksLikeProject(t.title);
      const isOpen = isVague || expandedEditId === t.id;
      return el("div", { class: `edit-card ${isVague ? "vague" : ""}` }, [
        el("div", { class: "input-row" }, [
          el("input", {
            type: "text",
            value: t.title,
            disabled: t.isPinnedDaily,
            "aria-label": `Task title for ${t.title}`,
            onchange: (e) => { if (!t.isPinnedDaily && e.target.value.trim()) { t.title = e.target.value.trim(); saveState(); render(); } }
          }),
          el("select", {
            "aria-label": `Duration for ${t.title}`,
            style: "width:auto;min-width:88px",
            onchange: (e) => {
              t.estimatedMinutes = Number(e.target.value);
              if (t.priorityTier === "top_priority") plan.topPriorityDurationMinutes = t.estimatedMinutes;
              saveState();
              render();
            }
          }, [5, 10, 15, 25, 30, 45, 60, 90, 120].map((m) =>
            el("option", { value: m, selected: t.estimatedMinutes === m, text: `${m}m` })
          )),
          el("button", {
            type: "button",
            class: "btn btn-soft btn-compact",
            text: isOpen ? "Hide" : "Steps",
            onclick: () => { expandedEditId = expandedEditId === t.id ? null : t.id; render(); }
          })
        ]),
        isVague ? el("p", { style: "margin:0;font-size:12px;font-weight:600", text: claritySuggestion(t.title) }) : null,
        isOpen ? el("div", { class: "edit-grid" }, [
          el("input", {
            type: "text",
            value: t.firstPhysicalStep || "",
            placeholder: "First visible action (under 30 seconds)",
            onchange: (e) => { t.firstPhysicalStep = e.target.value; saveState(); }
          }),
          el("input", {
            type: "text",
            value: t.doneEnough || "",
            placeholder: "Done enough when…",
            onchange: (e) => { t.doneEnough = e.target.value; saveState(); }
          })
        ]) : null
      ]);
    })
  ]);
}

function renderPrioritizeStage(plan) {
  const todayTasks = plan.tasks.filter((t) => t.bucket === "today");
  const hasTop = todayTasks.some((t) => t.priorityTier === "top_priority");
  const needsImp = state.settings.requireImportantTask && plan.capacity !== "low";
  const hasImp = !needsImp || todayTasks.some((t) => t.priorityTier === "important");
  const topTask = todayTasks.find((t) => t.priorityTier === "top_priority");

  return stageShell("prioritize", "PRIORITIZE", hasTop && hasImp, [
    el("h3", { id: "heading-prioritize", class: "stage-title", text: "Choose which tasks matter most today." }),
    el("p", { class: "stage-sub", text: "Anything that doesn't fit in these slots probably doesn't fit in today." }),
    el("div", { class: "prio-table" }, TIER_SLOTS.map(({ tier, slot, label }) => {
      const assigned = todayTasks.find((t) => t.priorityTier === tier && t.prioritySlotIndex === slot);
      const sel = el("select", {
        "aria-label": `${label} slot ${slot + 1}`,
        onchange: (e) => {
          const id = e.target.value;
          for (const item of plan.tasks) {
            if (item.priorityTier === tier && item.prioritySlotIndex === slot) {
              item.priorityTier = null;
              item.prioritySlotIndex = null;
            }
          }
          if (id) {
            const target = plan.tasks.find((item) => item.id === id);
            if (target) { target.priorityTier = tier; target.prioritySlotIndex = slot; }
          }
          saveState();
          render();
        }
      }, [
        el("option", { value: "", text: "Choose a task…" }),
        ...todayTasks.map((t) => el("option", { value: t.id, selected: assigned?.id === t.id, text: t.isPinnedDaily ? `🌿 ${t.title}` : t.title }))
      ]);

      return el("div", { class: "prio-row" }, [
        sel,
        el("div", { class: `prio-tag ${tier}`, text: label })
      ]);
    })),
    topTask ? el("div", { style: "margin-top:12px" }, [
      el("label", { for: "friction-select", class: "meta-note", text: "Resistance check on your top priority:" }),
      el("select", {
        id: "friction-select",
        style: "margin-top:4px",
        onchange: (e) => { topTask.friction = e.target.value; saveState(); render(); }
      }, FRICTION_REASONS.map((f) => el("option", { value: f.id, selected: topTask.friction === f.id, text: f.label }))),
      topTask.friction && topTask.friction !== "none"
        ? el("div", { class: "coach-card", text: FRICTION_REASONS.find((f) => f.id === topTask.friction)?.nudge || "" })
        : null
    ]) : null
  ]);
}

function downloadFile(filename, content, mime) {
  const blob = new Blob([content], { type: mime });
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = filename;
  document.body.append(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

function renderTimeBoxStage(plan) {
  const topTask = plan.tasks.find((t) => t.priorityTier === "top_priority");
  const start = Number.isInteger(plan.topPriorityStartMinutes) ? plan.topPriorityStartMinutes : 540;
  const dur = Number(plan.topPriorityDurationMinutes || 45);
  const leftPct = Math.max(0, Math.min(92, ((start - 360) / (1320 - 360)) * 100));
  const widthPct = Math.max(8, Math.min(100 - leftPct, (dur / (1320 - 360)) * 100));

  return stageShell("timebox", "TIME BOX", Number.isInteger(plan.topPriorityStartMinutes), [
    el("h3", { id: "heading-timebox", class: "stage-title", text: "Schedule your top priority task into today." }),
    el("p", { class: "stage-sub", text: "Make an appointment with your task so you don't have to guess when to begin." }),
    el("div", { class: "edit-grid" }, [
      el("div", {}, [
        el("label", { for: "timebox-start", class: "meta-note", text: "Start time" }),
        el("input", {
          id: "timebox-start",
          type: "time",
          value: minutesToHHMM(start),
          onchange: (e) => { plan.topPriorityStartMinutes = hhmmToMinutes(e.target.value); saveState(); render(); }
        })
      ]),
      el("div", {}, [
        el("label", { class: "meta-note", text: "Duration" }),
        el("div", { class: "chip-wrap" }, [15, 25, 45, 60, 90].map((m) =>
          el("button", {
            type: "button",
            class: `chip ${dur === m ? "selected" : ""}`,
            text: `${m}m`,
            onclick: () => { plan.topPriorityDurationMinutes = m; saveState(); render(); }
          })
        ))
      ])
    ]),
    el("div", { class: "timeline-bar", role: "img", "aria-label": `Time box from ${minutesToHHMM(start)} for ${dur} minutes` }, [
      el("div", {
        class: "timeline-block",
        style: `left:${leftPct}%;width:${widthPct}%`,
        text: topTask ? topTask.title : "Top Priority"
      })
    ]),
    topTask ? el("button", {
      type: "button",
      class: "btn btn-soft",
      text: "Download Calendar Event (.ics)",
      onclick: () => {
        const ics = generateTopPriorityICS(plan);
        if (ics) {
          downloadFile("DayBoot-TopPriority.ics", ics, "text/calendar;charset=utf-8");
          plan.calendarExported = true;
          saveState();
          announce("Downloaded calendar appointment file.");
        }
      }
    }) : null,
    el("div", { style: "margin-top:12px" }, [
      el("label", { for: "waiting-label", class: "meta-note", text: "Optional: upcoming appointment to guard (stops waiting mode)" }),
      el("div", { class: "input-row", style: "margin-top:4px" }, [
        el("input", {
          id: "waiting-label",
          type: "text",
          value: plan.waitingEventLabel || "",
          placeholder: "e.g. Dentist at 2:30 PM",
          oninput: (e) => { plan.waitingEventLabel = e.target.value; saveState(); }
        })
      ])
    ])
  ]);
}

function renderSelfCareStage(plan) {
  const complete = String(plan.selfCare || "").trim().length > 0;
  return stageShell("selfcare", "SELF CARE", complete, [
    el("h3", { id: "heading-selfcare", class: "stage-title", text: "What is one small thing you're going to do for yourself today?" }),
    el("label", { class: "sr-only", for: "selfcare-input", text: "Self care intention" }),
    el("input", {
      id: "selfcare-input",
      type: "text",
      value: plan.selfCare || "",
      placeholder: "e.g. 10-minute walk without my phone…",
      oninput: (e) => { plan.selfCare = e.target.value; saveState(); },
      onchange: () => render()
    }),
    el("div", { class: "chip-wrap" }, state.settings.dopamenuItems.map((item) =>
      el("button", {
        type: "button",
        class: "chip",
        text: item,
        onclick: () => { plan.selfCare = item; saveState(); render(); }
      })
    ))
  ]);
}

function renderClosingStage(plan) {
  const complete = String(plan.mantra || "").trim().length > 0;
  return stageShell("closing", "CLOSING", complete, [
    el("h3", { id: "heading-closing", class: "stage-title", text: "What is your mantra or reminder to keep in mind today?" }),
    el("label", { class: "sr-only", for: "mantra-input", text: "Closing mantra" }),
    el("input", {
      id: "mantra-input",
      type: "text",
      value: plan.mantra || "",
      placeholder: "e.g. Consistency follows support, not pressure.",
      oninput: (e) => { plan.mantra = e.target.value; saveState(); },
      onchange: () => render()
    }),
    el("div", { class: "chip-wrap" }, MANTRAS.map((m) =>
      el("button", {
        type: "button",
        class: "chip",
        text: m,
        onclick: () => { plan.mantra = m; saveState(); render(); }
      })
    ))
  ]);
}

function renderClosingBanner() {
  const plan = currentPlan();
  const checklist = getReadinessChecklist(plan, state.settings);
  const missing = checklist.filter((i) => !i.satisfied);
  const ready = missing.length === 0;

  return el("div", { class: "banner-coral" }, [
    !ready ? el("div", { class: "checklist-box" }, [
      el("strong", { text: "Finish these steps to unlock your day:" }),
      el("div", { class: "checklist-grid" }, checklist.map((item) =>
        el("button", {
          type: "button",
          class: "checklist-item",
          onclick: () => {
            if (state.settings.guidedStepMode) {
              const idx = STAGE_ORDER.indexOf(item.stageKey);
              if (idx >= 0) guidedStepIndex = idx;
              render();
            } else {
              document.getElementById(`stage-${item.stageKey}`)?.scrollIntoView({ behavior: "smooth", block: "center" });
            }
          }
        }, [
          el("span", { "aria-hidden": "true", text: item.satisfied ? "☑" : "☐" }),
          el("span", { class: item.satisfied ? "done-strike" : "", text: item.label })
        ])
      ))
    ]) : null,
    el("button", {
      type: "button",
      class: "unlock-btn",
      disabled: !ready,
      text: ready ? "Now Go Own Your Day." : "Complete the checklist above to unlock",
      onclick: () => {
        if (!canCompleteBoot(plan, state.settings)) return;
        plan.completedAt = new Date().toISOString();
        plan.bypassedEmergency = false;
        saveState();
        viewMode = "companion";
        activeTab = "today";
        announce("Morning sheet complete. Welcome to your day.");
        render();
      }
    })
  ]);
}

// MARK: - Companion View (Tabs)

function renderCompanionView() {
  switch (activeTab) {
    case "today": return renderTodayTab();
    case "park": return renderParkTab();
    case "stuck": return renderStuckTab();
    case "wrap": return renderWrapTab();
    case "history": return renderHistoryTab();
    case "setup": return renderMobileSetupTab();
    case "settings": return renderSettingsTab();
    default: return renderTodayTab();
  }
}

function renderTodayTab() {
  const plan = currentPlan();
  const top = plan.tasks.find((t) => t.priorityTier === "top_priority");
  const others = plan.tasks.filter((t) => t.priorityTier && t.priorityTier !== "top_priority");
  const wrap = el("div", {});

  if (focusInterval) {
    wrap.append(el("div", { class: "timer-banner" }, [
      el("div", { style: "display:flex;justify-content:space-between;align-items:center" }, [
        el("strong", { text: focusLabel }),
        el("span", { id: "focus-timer-clock", class: "timer-clock", text: formatMMSS(focusRemaining) })
      ]),
      el("button", { type: "button", class: "btn btn-soft btn-compact", text: "Stop timer", onclick: () => { stopFocusTimer(); render(); } })
    ]));
  }

  if (top) {
    wrap.append(el("section", { class: "panel-card", style: "background:var(--db-tier-top-bg);color:var(--db-tier-top-fg)" }, [
      el("p", { style: "margin:0;font-size:11px;font-weight:800", text: "TOP PRIORITY" }),
      el("h2", { style: "margin:4px 0 8px;font-size:20px", class: top.isCompleted ? "done-strike" : "", text: top.title }),
      top.firstPhysicalStep ? el("p", { style: "margin:0 0 10px;font-size:13px", text: `First step: ${top.firstPhysicalStep}` }) : null,
      el("div", { class: "chip-wrap" }, [
        el("button", {
          type: "button",
          class: "btn btn-soft",
          text: top.isCompleted ? "Undo" : "Mark Done",
          onclick: () => { top.isCompleted = !top.isCompleted; saveState(); render(); }
        }),
        el("button", {
          type: "button",
          class: "btn btn-soft",
          text: "2m Warm-Up",
          onclick: () => startFocusTimer(`2m warm-up: ${top.title}`, 2)
        }),
        el("button", {
          type: "button",
          class: "btn btn-dark",
          text: `Start ${plan.topPriorityDurationMinutes || 45}m Block`,
          onclick: () => startFocusTimer(top.title, plan.topPriorityDurationMinutes || 45)
        }),
        top.origin?.uri && isSafeUri(top.origin.uri) ? el("a", {
          href: top.origin.uri,
          target: "_blank",
          rel: "noopener noreferrer",
          class: "btn btn-soft",
          text: "Open Source ↗"
        }) : null
      ])
    ]));
  }

  if (others.length) {
    wrap.append(el("section", { class: "panel-card" }, [
      el("h3", { class: "stage-title", text: "Also Today" }),
      ...others.map((t) =>
        el("div", { class: `task-row ${t.isPinnedDaily ? "pinned" : ""}`, style: "border-radius:8px;margin-top:6px" }, [
          el("input", {
            type: "checkbox",
            checked: t.isCompleted,
            style: "width:22px;height:22px;min-height:22px",
            "aria-label": `Complete ${t.title}`,
            onchange: () => { t.isCompleted = !t.isCompleted; saveState(); render(); }
          }),
          el("span", { class: `task-title ${t.isCompleted ? "done-strike" : ""}`, text: t.isPinnedDaily ? `🌿 ${t.title}` : t.title }),
          el("span", { class: "badge badge-sage", text: t.priorityTier === "important" ? "important" : "small" })
        ])
      )
    ]));
  }

  if (plan.selfCare) {
    wrap.append(el("section", { class: "panel-card", text: `Self care today: ${plan.selfCare}` }));
  }

  if (plan.waitingEventLabel) {
    wrap.append(el("div", { class: "notice-box", text: `Guarded appointment: ${plan.waitingEventLabel}` }));
  }

  return wrap;
}

function renderParkTab() {
  const input = el("input", { id: "park-input", type: "text", placeholder: "Park a stray idea or task…" });
  const submit = () => {
    const val = input.value.trim();
    if (!val) return;
    state.sideQuests.unshift({ id: makeId(), text: val, createdAt: new Date().toISOString(), promotedToDayKey: null });
    input.value = "";
    saveState();
    render();
  };
  input.addEventListener("keydown", (e) => { if (e.key === "Enter") { e.preventDefault(); submit(); } });
  const open = state.sideQuests.filter((q) => !q.promotedToDayKey);

  return el("section", { class: "panel-card" }, [
    el("h2", { class: "stage-title", text: "Side-Quest Parking Lot" }),
    el("p", { class: "stage-sub", text: "Capture distractions safely and return to your main task." }),
    el("div", { class: "input-row" }, [
      el("label", { class: "sr-only", for: "park-input", text: "Park an idea" }),
      input,
      el("button", { type: "button", class: "btn btn-dark", text: "Park", onclick: submit })
    ]),
    open.length === 0
      ? el("p", { class: "meta-note", style: "margin-top:12px", text: "Nothing parked yet." })
      : el("div", { class: "task-list" }, open.map((q) =>
        el("div", { class: "task-row" }, [
          el("span", { class: "task-title", text: q.text }),
          el("button", {
            type: "button",
            class: "btn btn-soft btn-compact",
            text: "→ Today",
            onclick: () => {
              q.promotedToDayKey = currentKey;
              addTaskToToday(q.text);
              render();
            }
          }),
          el("button", {
            type: "button",
            class: "btn btn-soft btn-compact",
            "aria-label": `Delete ${q.text}`,
            text: "✕",
            onclick: () => {
              state.sideQuests = state.sideQuests.filter((x) => x.id !== q.id);
              saveState();
              render();
            }
          })
        ])
      ))
  ]);
}

function renderStuckTab() {
  const cards = COACHING_CARDS.filter((c) => c.category === selectedCoachCategory);
  return el("section", { class: "panel-card" }, [
    el("h2", { class: "stage-title", text: "When You Feel Stuck" }),
    el("p", { class: "stage-sub", text: "Pick what feels closest right now — curiosity first, tiny experiment next." }),
    el("div", { class: "chip-wrap" }, COACHING_CATEGORIES.map((cat) =>
      el("button", {
        type: "button",
        class: `chip ${selectedCoachCategory === cat ? "selected" : ""}`,
        text: cat,
        onclick: () => { selectedCoachCategory = cat; render(); }
      })
    )),
    ...cards.map((c) =>
      el("article", { class: "coach-card" }, [
        el("h4", { text: c.title }),
        el("p", { style: "font-weight:700", text: c.shift }),
        el("p", { text: c.tryNow }),
        el("p", { style: "font-size:12px;font-style:italic;opacity:0.9", text: c.note })
      ])
    )
  ]);
}

function renderWrapTab() {
  const plan = currentPlan();
  const s = plan.shutdown || { whereIStopped: "", nextFirstStep: "", oneWin: "" };
  const stopped = el("input", { id: "wrap-stopped", type: "text", value: s.whereIStopped || "", placeholder: "e.g. Halfway through section 2" });
  const next = el("input", { id: "wrap-next", type: "text", value: s.nextFirstStep || "", placeholder: "Shown automatically in tomorrow's SETUP" });
  const win = el("input", { id: "wrap-win", type: "text", value: s.oneWin || "", placeholder: "Even taking a breath counts" });

  return el("section", { class: "panel-card" }, [
    el("h2", { class: "stage-title", text: "Evening Shutdown (60 seconds)" }),
    el("p", { class: "stage-sub", text: "Leave breadcrumbs so your mind can rest and tomorrow starts warm." }),
    el("label", { for: "wrap-stopped", class: "meta-note", text: "Where I stopped" }),
    stopped,
    el("label", { for: "wrap-next", class: "meta-note", style: "display:block;margin-top:10px", text: "Next tiny step for tomorrow" }),
    next,
    el("label", { for: "wrap-win", class: "meta-note", style: "display:block;margin-top:10px", text: "One win from today" }),
    win,
    el("button", {
      type: "button",
      class: "btn btn-dark",
      style: "margin-top:12px",
      text: "Save Shutdown Note",
      onclick: () => {
        plan.shutdown = {
          whereIStopped: stopped.value.trim(),
          nextFirstStep: next.value.trim(),
          oneWin: win.value.trim(),
          completedAt: new Date().toISOString()
        };
        saveState();
        statusMessage = "Shutdown note saved for tomorrow's SETUP.";
        announce(statusMessage);
        render();
      }
    }),
    el("h3", { class: "stage-title", style: "margin-top:14px", text: "DayBoot Hub Sync (Optional — Windows / Linux / Pi / LAN)" }),
    el("p", { class: "meta-note", text: "Connect to a self-hosted `dayboot serve` Hub (e.g. Raspberry Pi or home PC) to sync Mac, Windows, Linux, iPhone, and Android seamlessly." }),
    el("div", { style: "display:flex;flex-direction:column;gap:6px;margin-top:6px" }, [
      hubUrlInput,
      hubTokenInput,
      el("div", { class: "chip-wrap" }, [
        el("button", {
          type: "button",
          class: "btn btn-dark btn-compact",
          text: "Test Hub",
          onclick: async () => {
            hubConfig.url = hubUrlInput.value.trim().replace(/\/+$/, "");
            hubConfig.token = hubTokenInput.value.trim();
            saveHubConfig(hubConfig);
            statusMessage = await testHubConnection();
            render();
          }
        }),
        el("button", {
          type: "button",
          class: "btn btn-soft btn-compact",
          text: "Pull from Hub",
          onclick: async () => {
            hubConfig.url = hubUrlInput.value.trim().replace(/\/+$/, "");
            hubConfig.token = hubTokenInput.value.trim();
            saveHubConfig(hubConfig);
            statusMessage = await pullFromHub();
            render();
          }
        }),
        el("button", {
          type: "button",
          class: "btn btn-soft btn-compact",
          text: "Push to Hub",
          onclick: async () => {
            hubConfig.url = hubUrlInput.value.trim().replace(/\/+$/, "");
            hubConfig.token = hubTokenInput.value.trim();
            saveHubConfig(hubConfig);
            statusMessage = await pushToHub();
            render();
          }
        })
      ])
    ]),
    statusMessage ? el("p", { class: "meta-note", style: "margin-top:8px", text: statusMessage }) : null
  ]);
}

function renderHistoryTab() {
  const plans = Object.values(state.plans).sort((a, b) => b.dayKey.localeCompare(a.dayKey));
  const planned = plans.filter((p) => p.completedAt).length;
  const meditated = plans.filter((p) => p.tasks.some((t) => t.title.toLowerCase() === "meditate" && t.isCompleted)).length;

  return el("div", {}, [
    el("div", { class: "stat-grid" }, [
      el("div", { class: "stat-card" }, [
        el("div", { class: "stat-value", text: String(planned) }),
        el("div", { text: "Days planned" })
      ]),
      el("div", { class: "stat-card" }, [
        el("div", { class: "stat-value", text: String(meditated) }),
        el("div", { text: "Meditated" })
      ])
    ]),
    ...plans.slice(0, 14).map((p) => {
      const top = p.tasks.find((t) => t.priorityTier === "top_priority");
      return el("section", { class: "panel-card" }, [
        el("div", { style: "display:flex;justify-content:space-between" }, [
          el("strong", { text: p.sheetTitle }),
          el("span", { class: "meta-note", text: p.dayKey })
        ]),
        top ? el("p", { style: "margin:4px 0 0", text: `★ ${top.title}` }) : null,
        p.shutdown?.oneWin ? el("p", { class: "meta-note", style: "margin:4px 0 0", text: `Win: ${p.shutdown.oneWin}` }) : null,
        p.mantra ? el("p", { class: "meta-note", style: "margin:4px 0 0;font-style:italic", text: `"${p.mantra}"` }) : null
      ]);
    })
  ]);
}

function renderMobileSetupTab() {
  return el("section", { class: "panel-card" }, [
    el("h2", { class: "stage-title", text: "iPhone & Android Setup" }),
    el("p", { class: "stage-sub", text: "Install DayBoot as a standalone offline app and auto-open it every morning for free." }),
    el("div", { class: "coach-card" }, [
      el("h4", { text: "iPhone / iPad (Safari)" }),
      el("p", { text: "1. Tap Share → Add to Home Screen → Add." }),
      el("p", { text: "2. Open Apple Shortcuts → Automation → When Waking Up (or Time of Day) → Open App → DayBoot." }),
      el("p", { text: "3. Optional lock: turn on Settings → Accessibility → Guided Access, then triple-click the side button." })
    ]),
    el("div", { class: "coach-card" }, [
      el("h4", { text: "Android (Chrome / Edge)" }),
      el("p", { text: "1. Tap ⋮ menu → Install app." }),
      el("p", { text: "2. Use Samsung Modes & Routines (or MacroDroid/Tasker): Sleep Mode ends → Open DayBoot." }),
      el("p", { text: "3. Optional lock: enable App Pinning in Security settings and pin DayBoot until you finish." })
    ])
  ]);
}

function loadHubConfig() {
  try {
    const raw = localStorage.getItem(HUB_CFG_KEY);
    if (raw) {
      const cfg = JSON.parse(raw);
      return { url: String(cfg.url || "").replace(/\/+$/, ""), token: String(cfg.token || "") };
    }
  } catch { /* ignore */ }
  // Auto-detect when served directly by dayboot-hub (localhost, Pi LAN, or Tailscale)
  if (location.protocol.startsWith("http") && !location.hostname.endsWith("github.io")) {
    return { url: location.origin, token: "" };
  }
  return { url: "", token: "" };
}

function saveHubConfig(cfg) {
  try {
    localStorage.setItem(HUB_CFG_KEY, JSON.stringify({
      url: String(cfg.url || "").trim().replace(/\/+$/, ""),
      token: String(cfg.token || "").trim()
    }));
  } catch { /* ignore */ }
}

const hubConfig = loadHubConfig();

function hubHeaders() {
  const h = { "Content-Type": "application/json" };
  if (hubConfig.token) h.Authorization = `Bearer ${hubConfig.token}`;
  return h;
}

async function testHubConnection() {
  if (!hubConfig.url) return "Enter a Hub URL first.";
  try {
    const res = await fetch(`${hubConfig.url}/api/health`);
    if (!res.ok) return `Hub returned HTTP ${res.status}.`;
    const info = await res.json();
    return `Connected (${info.platform}/${info.arch}, day ${info.dayKey}${info.authRequired ? ", token enabled" : ""}).`;
  } catch (err) {
    return `Could not reach Hub: ${err.message}`;
  }
}

async function pullFromHub() {
  if (!hubConfig.url) return "Enter a Hub URL first.";
  try {
    const res = await fetch(`${hubConfig.url}/api/state`, { headers: hubHeaders() });
    if (res.status === 401) return "Unauthorized — check your Hub Bearer token.";
    if (!res.ok) return `Pull failed (HTTP ${res.status}).`;
    const text = await res.text();
    const checked = validateImportedState(text);
    if (!checked.ok) return `Rejected invalid Hub state: ${checked.error}`;
    Object.assign(state, checked.state);
    ensureToday();
    saveState();
    return "Pulled latest plan from Hub.";
  } catch (err) {
    return `Pull error: ${err.message}`;
  }
}

async function pushToHub() {
  if (!hubConfig.url) return "Enter a Hub URL first.";
  try {
    const res = await fetch(`${hubConfig.url}/api/state`, {
      method: "POST",
      headers: hubHeaders(),
      body: JSON.stringify(state)
    });
    if (res.status === 401) return "Unauthorized — check your Hub Bearer token.";
    if (!res.ok) return `Push failed (HTTP ${res.status}).`;
    return "Pushed current plan to Hub.";
  } catch (err) {
    return `Push error: ${err.message}`;
  }
}

function renderSettingsTab() {
  const bytes = estimateStorageBytes(state);
  const kb = (bytes / 1024).toFixed(1);
  const habitInput = el("input", { id: "new-habit-input", type: "text", placeholder: "Add pinned daily habit…" });
  const dopaInput = el("input", { id: "new-dopa-input", type: "text", placeholder: "Add Dopamenu item…" });
  const hubUrlInput = el("input", { id: "hub-url-input", type: "text", value: hubConfig.url, placeholder: "http://dayboot.local:41777 or http://127.0.0.1:41777" });
  const hubTokenInput = el("input", { id: "hub-token-input", type: "password", value: hubConfig.token, placeholder: "Optional Bearer token (DAYBOOT_TOKEN)" });
  const fileInput = el("input", {
    type: "file",
    accept: "application/json,.json",
    class: "sr-only",
    id: "import-json-input",
    onchange: async (e) => {
      const file = e.target.files?.[0];
      if (!file) return;
      const text = await file.text();
      const checked = validateImportedState(text);
      if (!checked.ok) {
        statusMessage = `Import rejected: ${checked.error}`;
      } else {
        Object.assign(state, checked.state);
        ensureToday();
        saveState();
        statusMessage = "Imported backup cleanly.";
      }
      render();
    }
  });

  return el("section", { class: "panel-card" }, [
    el("h2", { class: "stage-title", text: "Settings & Backup" }),
    bytes > 2_000_000
      ? el("div", { class: "notice-box", text: `Local storage is using ${kb} KB. Export a backup soon so you stay safely under mobile browser limits.` })
      : el("p", { class: "meta-note", text: `Local-only storage: ${kb} KB used. Zero cloud sync, zero tracking.` }),
    el("div", { style: "margin:10px 0" }, [
      el("label", { for: "reset-hour-select", class: "meta-note", text: "New day starts at" }),
      el("select", {
        id: "reset-hour-select",
        style: "margin-top:4px",
        onchange: (e) => { state.settings.resetHour = Number(e.target.value); saveState(); render(); }
      }, Array.from({ length: 12 }, (_, h) =>
        el("option", { value: h, selected: state.settings.resetHour === h, text: h === 0 ? "12:00 AM" : `${h}:00 AM` })
      ))
    ]),
    el("h3", { class: "stage-title", style: "margin-top:14px", text: "Pinned Daily Habits ('meditate' always on)" }),
    el("div", { class: "input-row" }, [
      habitInput,
      el("button", {
        type: "button",
        class: "btn btn-dark",
        text: "Add",
        onclick: () => {
          const val = habitInput.value.trim();
          if (val && !state.settings.pinnedDailyHabits.some((x) => x.toLowerCase() === val.toLowerCase())) {
            state.settings.pinnedDailyHabits.push(val);
            ensurePinnedHabits(currentPlan(), state.settings);
            saveState();
            render();
          }
        }
      })
    ]),
    el("div", { class: "chip-wrap" }, state.settings.pinnedDailyHabits.map((h) =>
      el("button", {
        type: "button",
        class: "chip",
        text: h.toLowerCase() === "meditate" ? `${h} (always)` : `${h} ✕`,
        onclick: () => {
          if (h.toLowerCase() === "meditate") return;
          state.settings.pinnedDailyHabits = state.settings.pinnedDailyHabits.filter((x) => x !== h);
          saveState();
          render();
        }
      })
    )),
    el("h3", { class: "stage-title", style: "margin-top:14px", text: "Personal Dopamenu" }),
    el("div", { class: "input-row" }, [
      dopaInput,
      el("button", {
        type: "button",
        class: "btn btn-dark",
        text: "Add",
        onclick: () => {
          const val = dopaInput.value.trim();
          if (val) { state.settings.dopamenuItems.push(val); saveState(); render(); }
        }
      })
    ]),
    el("div", { class: "chip-wrap" }, state.settings.dopamenuItems.map((d) =>
      el("button", {
        type: "button",
        class: "chip",
        text: `${d} ✕`,
        onclick: () => {
          state.settings.dopamenuItems = state.settings.dopamenuItems.filter((x) => x !== d);
          saveState();
          render();
        }
      })
    )),
    el("h3", { class: "stage-title", style: "margin-top:14px", text: "Cross-Device Backup (macOS ↔ Phone)" }),
    el("div", { class: "chip-wrap" }, [
      el("button", {
        type: "button",
        class: "btn btn-dark",
        text: "Export dayboot-state.json",
        onclick: () => {
          downloadFile("dayboot-state.json", JSON.stringify(state, null, 2), "application/json");
          statusMessage = "Downloaded backup JSON.";
          render();
        }
      }),
      fileInput,
      el("button", {
        type: "button",
        class: "btn btn-soft",
        text: "Import Backup JSON",
        onclick: () => fileInput.click()
      }),
      el("button", {
        type: "button",
        class: "btn btn-soft",
        text: "Download TODAY.md",
        onclick: () => {
          downloadFile("TODAY.md", renderTodayMarkdown(state, currentPlan()), "text/markdown;charset=utf-8");
          statusMessage = "Downloaded TODAY.md agent brief.";
          render();
        }
      }),
      el("button", {
        type: "button",
        class: "btn btn-soft",
        text: "Download today.json",
        onclick: () => {
          downloadFile("today.json", JSON.stringify(renderTodayJSON(state, currentPlan()), null, 2), "application/json");
          statusMessage = "Downloaded simplified today.json.";
          render();
        }
      }),
      el("button", {
        type: "button",
        class: "btn btn-soft",
        text: "Phone Setup Guide",
        onclick: () => { activeTab = "setup"; render(); }
      })
    ]),
    el("label", { style: "display:flex;align-items:center;gap:8px;margin-top:10px;font-size:13px" }, [
      el("input", {
        type: "checkbox",
        checked: Boolean(state.settings.exportPrivateReflections),
        style: "width:20px;height:20px;min-height:20px",
        onchange: (e) => { state.settings.exportPrivateReflections = e.target.checked; saveState(); render(); }
      }),
      el("span", { text: "Include private reflections (mantra, self care, win) in TODAY.md / today.json" })
    ]),
    el("h3", { class: "stage-title", style: "margin-top:14px", text: "DayBoot Hub Sync (Optional — Windows / Linux / Pi / LAN)" }),
    el("p", { class: "meta-note", text: "Connect to a self-hosted `dayboot serve` Hub (e.g. Raspberry Pi or home PC) to sync Mac, Windows, Linux, iPhone, and Android seamlessly." }),
    el("div", { style: "display:flex;flex-direction:column;gap:6px;margin-top:6px" }, [
      hubUrlInput,
      hubTokenInput,
      el("div", { class: "chip-wrap" }, [
        el("button", {
          type: "button",
          class: "btn btn-dark btn-compact",
          text: "Test Hub",
          onclick: async () => {
            hubConfig.url = hubUrlInput.value.trim().replace(/\/+$/, "");
            hubConfig.token = hubTokenInput.value.trim();
            saveHubConfig(hubConfig);
            statusMessage = await testHubConnection();
            render();
          }
        }),
        el("button", {
          type: "button",
          class: "btn btn-soft btn-compact",
          text: "Pull from Hub",
          onclick: async () => {
            hubConfig.url = hubUrlInput.value.trim().replace(/\/+$/, "");
            hubConfig.token = hubTokenInput.value.trim();
            saveHubConfig(hubConfig);
            statusMessage = await pullFromHub();
            render();
          }
        }),
        el("button", {
          type: "button",
          class: "btn btn-soft btn-compact",
          text: "Push to Hub",
          onclick: async () => {
            hubConfig.url = hubUrlInput.value.trim().replace(/\/+$/, "");
            hubConfig.token = hubTokenInput.value.trim();
            saveHubConfig(hubConfig);
            statusMessage = await pushToHub();
            render();
          }
        })
      ])
    ]),
    statusMessage ? el("p", { class: "meta-note", style: "margin-top:8px", text: statusMessage }) : null
  ]);
}

function renderBottomNav() {
  const tabs = [
    ["today", "Today", "★"],
    ["park", "Park", "＋"],
    ["stuck", "Stuck?", "?"],
    ["wrap", "Wrap", "☾"],
    ["history", "History", "▤"],
    ["settings", "Settings", "⚙"]
  ];
  return el("nav", { class: "bottom-nav", "aria-label": "DayBoot companion tabs" }, tabs.map(([id, label, icon]) =>
    el("button", {
      type: "button",
      class: activeTab === id ? "active" : "",
      "aria-current": activeTab === id ? "page" : null,
      onclick: () => { activeTab = id; statusMessage = ""; render(); }
    }, [
      el("span", { "aria-hidden": "true", text: icon }),
      el("span", { text: label })
    ])
  ));
}

// Re-check day rollover when returning to the app on mobile
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible") {
    const newKey = dayKey(new Date(), state.settings.resetHour);
    if (newKey !== currentKey) {
      ensureToday();
      saveState();
      if (!currentPlan().completedAt && state.settings.strictBlockerEnabled) {
        viewMode = "boot";
      }
      render();
    }
  }
});

// Register offline Service Worker
if ("serviceWorker" in navigator) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("./sw.js").catch(() => {});
  });
}

render();
