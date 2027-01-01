/**
 * Deterministic source reconciliation: compares read-only snapshots of calendars,
 * reminders and agent tasks with today's DayBoot plan. No network, no AI.
 *
 * Snapshots live in <dataDir>/sources/*.json. All text in them is untrusted data:
 * it is only ever copied into length-clamped inbox fields, never interpreted.
 */
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { getPaths, buildInboxEvent, writeInboxEvent, readTodayJson, readTodayMarkdown } from "./bridge.mjs";

export const MAX_SNAPSHOT_AGE_HOURS = 12;
const pad = (n) => String(n).padStart(2, "0");
const clock = (m) => `${pad(Math.floor(m / 60) % 24)}:${pad(m % 60)}`;

/** Wall-clock day and minute of an instant, in this Mac's time zone. */
function localParts(date) {
  return {
    day: `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`,
    minutes: date.getHours() * 60 + date.getMinutes()
  };
}

/** Turn "2027-01-01T10:00:00" in an IANA zone into an instant. */
export function zonedToDate(local, timeZone) {
  if (!timeZone || /(?:Z|[+-]\d\d:?\d\d)$/.test(local)) return new Date(local);
  const wanted = Date.parse(`${local}Z`);
  const fmt = new Intl.DateTimeFormat("en-US", {
    timeZone, hourCycle: "h23", year: "numeric", month: "2-digit", day: "2-digit",
    hour: "2-digit", minute: "2-digit", second: "2-digit"
  });
  const wallClock = (t) => {
    const p = Object.fromEntries(fmt.formatToParts(new Date(t)).map((x) => [x.type, x.value]));
    return Date.parse(`${p.year}-${p.month}-${p.day}T${p.hour}:${p.minute}:${p.second}Z`);
  };
  let t = wanted;
  for (let i = 0; i < 2; i++) t += wanted - wallClock(t);
  return new Date(t);
}

export function durationMinutes(iso) {
  const m = /^P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:\d+S)?)?$/.exec(iso || "");
  if (!m) return 0;
  const [w, d, h, min] = m.slice(1).map((x) => Number(x || 0));
  return ((w * 7 + d) * 24 + h) * 60 + min;
}

export function normalizeTitle(title) {
  return String(title || "")
    .toLowerCase()
    .replace(/\b\d+\s*(?:minutes?|mins?|hours?|hrs?|m|h)\b/g, " ")
    .replace(/[^\p{L}\p{N}]+/gu, " ")
    .trim();
}

/** Equal after normalizing, or one title (3+ words) fully contained in the other. */
export function sameTask(a, b) {
  const x = normalizeTitle(a);
  const y = normalizeTitle(b);
  if (!x || !y) return false;
  if (x === y) return true;
  const [short, long] = [x.split(" "), y.split(" ")].sort((p, q) => p.length - q.length);
  return short.length >= 3 && ` ${long.join(" ")} `.includes(` ${short.join(" ")} `);
}

/** Parse Duet's note. Wrapped lines are rejoined; each item ends in "(id ...)". */
export function parseAgentNote(body) {
  const text = String(body || "").replace(/\r\n/g, "\n");
  const updated = /Updated:\s*(\d{4}-\d{2}-\d{2})/.exec(text)?.[1];
  const tasks = [];
  const skipped = [];
  for (const chunk of text.split(/^\s*[*•-]\s+/m).slice(1)) {
    const line = chunk.replace(/\s+/g, " ").trim();
    const id = /\(id\s+([\w-]+)\)\s*$/.exec(line);
    if (!id) { skipped.push(line); continue; }
    const rest = line.slice(0, id.index).trim();
    const label = /^((?:Your task|Waiting on you)[^:]*):\s*/i.exec(rest);
    const [title, ...next] = rest.slice(label ? label[0].length : 0).split(/\.?\s+Next:\s+/);
    tasks.push({
      id: id[1],
      title: title.replace(/\.$/, ""),
      step: next.join(" ").replace(/\.$/, ""),
      hint: label?.[1]
    });
  }
  return { updated, tasks, skipped };
}

/** "10:30 (45 min)" from TODAY.md; today.json does not carry the time box. */
export function parseTimeBox(markdown) {
  const m = /\*\*Top Priority time box:\*\*\s*(\d{1,2}):(\d{2})\s*\((\d+) min\)/.exec(markdown || "");
  if (!m) return null;
  const start = Number(m[1]) * 60 + Number(m[2]);
  return { start, end: start + Number(m[3]) };
}

export function readSources(dataDir) {
  const dir = path.join(dataDir, "sources");
  const read = (name) => {
    try {
      return JSON.parse(fs.readFileSync(path.join(dir, name), "utf8"));
    } catch (err) {
      return err.code === "ENOENT" ? null : { error: `${name} is not readable JSON` };
    }
  };
  return { fastmail: read("fastmail.json"), reminders: read("reminders.json"), config: read("config.json") || {} };
}

const planTasks = (t) => [t.topPriority, ...(t.important || []), ...(t.smallTasks || []), ...(t.unprioritizedDump || [])].filter(Boolean);

/**
 * Pure comparison. Returns what to queue, time clashes, and everything that
 * could not be checked, so silence never looks like "no problems".
 */
export function reconcile({ today, markdown, sources, now = new Date() }) {
  const day = today.dayKey;
  const out = { day, planComplete: today.isUnlocked === true, proposals: [], clashes: [], notChecked: [], skipped: [] };
  const clockNow = localParts(now);
  if (!day || day !== clockNow.day) {
    out.stale = true;
    out.notChecked.push(`DayBoot is still on ${day || "no day"}; waiting for its ${clockNow.day} sheet`);
    return out;
  }

  const config = sources.config || {};
  const own = new Set((config.selfEmails || []).map((e) => e.toLowerCase()));
  const ignored = new Set(config.ignoreCalendarIds || []);
  const top = today.topPriority;
  const tasks = planTasks(today);
  const add = (item) => {
    const inPlan = tasks.find((t) =>
      (t.origin?.provider === item.provider && t.origin?.externalId === item.externalId) || sameTask(t.title, item.title));
    const queued = out.proposals.find((p) => sameTask(p.title, item.title));
    if (inPlan || queued) {
      out.skipped.push({ title: item.title, why: inPlan ? `already in plan as "${inPlan.title}"` : "listed by another source" });
    } else {
      out.proposals.push(item);
    }
  };
  const usable = (snapshot, label) => {
    const age = (now - new Date(snapshot?.fetchedAt)) / 36e5;
    const problem = !snapshot ? "no snapshot yet"
      : snapshot.error ? snapshot.error
      : snapshot.day !== day ? `snapshot is for ${snapshot.day}`
      : !(age >= -0.1 && age <= MAX_SNAPSHOT_AGE_HOURS) ? "snapshot is too old" : null;
    if (problem) out.notChecked.push(`${label}: ${problem}`);
    return !problem;
  };

  if (usable(sources.fastmail, "Fastmail")) {
    const { events, note } = sources.fastmail;
    if (!Array.isArray(events)) {
      out.notChecked.push("Fastmail calendar: no events list in the snapshot");
    } else {
      const timed = [];
      for (const raw of events) {
        const e = { ...raw, title: String(raw.title || "").trim() || "Untitled event" };
        const skip = (why) => out.skipped.push({ title: e.title, why });
        if (Object.keys(e.calendarIds || {}).some((id) => ignored.has(id))) { skip("ignored calendar"); continue; }
        if ((e.participants || []).some((p) => own.has((p.email || "").toLowerCase()) && p.status === "declined")) { skip("declined"); continue; }
        if (e.isAllDay) {
          if (String(e.start).slice(0, 10) === day) {
            add({ provider: "fastmail", kind: "calendar", externalId: e.id, title: e.title, hint: "All day" });
          }
          continue;
        }
        const startsAt = localParts(zonedToDate(e.start, e.timeZone));
        if (startsAt.day !== day) continue;
        const start = startsAt.minutes;
        const end = start + durationMinutes(e.duration);
        // DayBoot's own exported time box comes back as "★ <top priority>".
        if (/^★/.test(e.title) && (!top || sameTask(e.title, top.title))) { skip("DayBoot's own time box"); continue; }
        timed.push({ id: e.id, title: e.title, start, end });
        if (end <= clockNow.minutes) { skip("already over"); continue; }
        add({
          provider: "fastmail", kind: "calendar", externalId: e.id, title: e.title,
          minutes: Math.max(1, Math.min(720, end - start)), hint: `${clock(start)}–${clock(end)}`
        });
      }

      const box = parseTimeBox(markdown);
      if (box && top && !top.isCompleted) {
        const hits = timed.filter((e) => e.start < box.end && e.end > box.start && !sameTask(e.title, top.title));
        const length = box.end - box.start;
        // First gap of the right length, from the later of the box start and now.
        let free = Math.max(box.start, Math.ceil(clockNow.minutes / 15) * 15);
        for (const e of [...timed].sort((a, b) => a.start - b.start)) {
          if (e.start < free + length && e.end > free) free = e.end;
        }
        for (const e of hits) {
          out.clashes.push({
            eventId: e.id, event: e.title, eventTime: `${clock(e.start)}–${clock(e.end)}`,
            task: top.title, taskTime: `${clock(box.start)}–${clock(box.end)}`,
            nextFree: free + length <= 1440 ? clock(free) : null, over: box.end <= clockNow.minutes
          });
        }
      }
    }

    if (typeof note !== "string") {
      out.notChecked.push("Duet note: not in the snapshot");
    } else {
      const parsed = parseAgentNote(note);
      if (parsed.updated !== day) out.notChecked.push(`Duet note: last updated ${parsed.updated || "on an unknown date"}`);
      if (parsed.skipped.length) out.notChecked.push(`Duet note: ${parsed.skipped.length} line(s) without a task id`);
      for (const t of parsed.tasks) {
        add({ provider: "claude-duet", kind: "agent", externalId: t.id, title: t.title, step: t.step, hint: t.hint });
      }
    }
  }

  if (usable(sources.reminders, "Reminders")) {
    for (const r of sources.reminders.items || []) {
      if (r.due && r.due.slice(0, 10) <= day) {
        add({
          provider: "apple-reminders", kind: "task", externalId: r.id, title: r.title,
          hint: r.due.slice(0, 10) < day ? `Overdue since ${r.due.slice(0, 10)}` : "Due today"
        });
      }
    }
  }
  return out;
}

/** Same item + same day => same id, so DayBoot drops repeats, even dismissed ones. */
export function stableEventId(day, provider, externalId) {
  return `sync-${day}-${crypto.createHash("sha256").update(`${provider}\0${externalId}`).digest("hex").slice(0, 24)}`;
}

function alreadyHandled(dataDir, day) {
  const seen = new Set();
  const paths = getPaths(dataDir);
  try {
    const plan = JSON.parse(fs.readFileSync(paths.stateFile, "utf8")).plans?.[day];
    for (const id of plan?.processedEventIds || []) seen.add(id);
  } catch { /* DayBoot still drops repeats itself */ }
  for (const dir of [paths.inboxDir, paths.processedDir]) {
    if (!fs.existsSync(dir)) continue;
    for (const f of fs.readdirSync(dir).filter((n) => n.endsWith(".json"))) {
      try { seen.add(JSON.parse(fs.readFileSync(path.join(dir, f), "utf8")).eventId); } catch { /* not ours */ }
    }
  }
  return seen;
}

/** Run a comparison. Nothing is written unless apply is true. */
export function runReconcile(dataDir, { now = new Date(), apply = false } = {}) {
  const result = reconcile({
    today: readTodayJson(dataDir), markdown: readTodayMarkdown(dataDir), sources: readSources(dataDir), now
  });
  const events = result.proposals.map((p) => buildInboxEvent("propose_task", {
    eventId: stableEventId(result.day, p.provider, p.externalId),
    title: p.title, firstPhysicalStep: p.step, estimatedMinutes: p.minutes,
    origin: { provider: p.provider, kind: p.kind, externalId: p.externalId, contextHint: p.hint }
  }));
  const seen = result.stale ? new Set() : alreadyHandled(dataDir, result.day);
  const fresh = events.filter((e) => !seen.has(e.eventId));
  result.toQueue = fresh.map((e) => e.title);
  if (apply) for (const e of fresh) writeInboxEvent(e, dataDir);
  result.applied = apply;

  // Alerts go out once each per day; the record also keeps repeats quiet.
  const alerts = result.clashes.filter((c) => !c.over).map((c) => ({
    key: `clash:${c.eventId}:${c.taskTime}`,
    text: `${c.task} (${c.taskTime}) overlaps ${c.event} (${c.eventTime}).${c.nextFree ? ` Next free: ${c.nextFree}.` : ""}`
  }));
  if (result.planComplete) {
    for (const n of result.notChecked) alerts.push({ key: `gap:${n}`, text: `Not checked — ${n}` });
  }
  const file = path.join(dataDir, "sources", "status.json");
  let status = {};
  try { status = JSON.parse(fs.readFileSync(file, "utf8")); } catch { /* first run */ }
  const told = status.day === result.day ? status.told || [] : [];
  result.alerts = alerts.filter((a) => !told.includes(a.key)).map((a) => a.text);
  if (apply && result.alerts.length) {
    const next = JSON.stringify({ day: result.day, told: [...new Set([...told, ...alerts.map((a) => a.key)])] });
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(`${file}.tmp`, next, { mode: 0o600 });
    fs.renameSync(`${file}.tmp`, file);
  }
  return result;
}
