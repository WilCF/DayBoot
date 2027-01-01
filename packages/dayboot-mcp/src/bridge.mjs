import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import crypto from "node:crypto";

export const INBOX_SCHEMA_VERSION = 1;
export const ALLOWED_URI_SCHEMES = new Set([
  "https:",
  "http:",
  "mailto:",
  "vscode:",
  "obsidian:",
  "shortcuts:",
  "dayboot:"
]);
export const ALLOWED_ORIGIN_KINDS = new Set([
  "agent",
  "email",
  "task",
  "calendar",
  "repo",
  "manual"
]);
export const ALLOWED_OPS = new Set([
  "propose_task",
  "park_side_quest",
  "complete_task",
  "save_shutdown_note"
]);

export function resolveDataDir(env = process.env) {
  if (env.DAYBOOT_DIR && env.DAYBOOT_DIR.trim()) {
    return path.resolve(env.DAYBOOT_DIR.trim());
  }
  const home = os.homedir();
  if (process.platform === "darwin") {
    return path.join(home, "Library", "Application Support", "DayBoot");
  }
  if (process.platform === "win32") {
    const appData = env.APPDATA || path.join(home, "AppData", "Roaming");
    return path.join(appData, "DayBoot");
  }
  const xdg = env.XDG_DATA_HOME || path.join(home, ".local", "share");
  return path.join(xdg, "dayboot");
}

export function getPaths(dataDir = resolveDataDir()) {
  const exportDir = path.join(dataDir, "export");
  const inboxDir = path.join(dataDir, "inbox");
  return {
    dataDir,
    stateFile: path.join(dataDir, "state.json"),
    exportDir,
    todayJson: path.join(exportDir, "today.json"),
    todayMd: path.join(exportDir, "TODAY.md"),
    inboxDir,
    processedDir: path.join(inboxDir, "processed"),
    rejectedDir: path.join(inboxDir, "rejected")
  };
}

export function isSafeUri(uri) {
  if (uri === undefined || uri === null || uri === "") return true;
  if (typeof uri !== "string" || uri.length > 2048) return false;
  try {
    const parsed = new URL(uri);
    return ALLOWED_URI_SCHEMES.has(parsed.protocol.toLowerCase());
  } catch {
    return false;
  }
}

export function clampString(value, maxLen) {
  if (typeof value !== "string") return undefined;
  const trimmed = value.trim();
  if (!trimmed) return undefined;
  return trimmed.slice(0, maxLen);
}

export function normalizeOrigin(rawOrigin) {
  if (!rawOrigin || typeof rawOrigin !== "object" || Array.isArray(rawOrigin)) {
    return undefined;
  }
  const provider = clampString(rawOrigin.provider, 64);
  if (!provider) return undefined;

  const origin = { provider };
  if (rawOrigin.kind && ALLOWED_ORIGIN_KINDS.has(rawOrigin.kind)) {
    origin.kind = rawOrigin.kind;
  }
  const externalId = clampString(rawOrigin.externalId, 256);
  if (externalId) origin.externalId = externalId;

  if (rawOrigin.uri !== undefined && rawOrigin.uri !== null && rawOrigin.uri !== "") {
    if (!isSafeUri(rawOrigin.uri)) {
      throw new Error(`Unsafe or invalid origin URI scheme: ${rawOrigin.uri}`);
    }
    origin.uri = rawOrigin.uri.trim();
  }

  const contextHint = clampString(rawOrigin.contextHint, 280);
  if (contextHint) origin.contextHint = contextHint;

  origin.syncedAt = new Date().toISOString();
  return origin;
}

export function buildInboxEvent(op, fields = {}) {
  if (!ALLOWED_OPS.has(op)) {
    throw new Error(`Unsupported inbox op: ${op}`);
  }
  const event = {
    schemaVersion: INBOX_SCHEMA_VERSION,
    eventId: clampString(fields.eventId, 128) || `evt-${crypto.randomUUID()}`,
    op,
    createdAt: new Date().toISOString()
  };

  if (op === "propose_task") {
    const title = clampString(fields.title, 240);
    if (!title) throw new Error("propose_task requires a non-empty 'title'.");
    event.title = title;
    const step = clampString(fields.firstPhysicalStep, 280);
    if (step) event.firstPhysicalStep = step;
    const done = clampString(fields.doneEnough, 280);
    if (done) event.doneEnough = done;
    if (fields.estimatedMinutes !== undefined) {
      const mins = Math.round(Number(fields.estimatedMinutes));
      if (!Number.isFinite(mins) || mins < 1 || mins > 720) {
        throw new Error("estimatedMinutes must be an integer between 1 and 720.");
      }
      event.estimatedMinutes = mins;
    }
  } else if (op === "park_side_quest") {
    const title = clampString(fields.title ?? fields.text, 240);
    if (!title) throw new Error("park_side_quest requires a non-empty 'title' or 'text'.");
    event.title = title;
  } else if (op === "complete_task") {
    const taskId = clampString(fields.taskId, 128);
    const title = clampString(fields.title, 240);
    if (!taskId && !title) {
      throw new Error("complete_task requires 'taskId' or 'title'.");
    }
    if (taskId) event.taskId = taskId;
    if (title) event.title = title;
    const note = clampString(fields.note, 400);
    if (note) event.note = note;
  } else if (op === "save_shutdown_note") {
    const stopped = clampString(fields.whereIStopped, 400);
    const next = clampString(fields.nextFirstStep, 400);
    const win = clampString(fields.oneWin, 400);
    if (!stopped && !next && !win) {
      throw new Error("save_shutdown_note requires at least one of whereIStopped, nextFirstStep, or oneWin.");
    }
    if (stopped) event.whereIStopped = stopped;
    if (next) event.nextFirstStep = next;
    if (win) event.oneWin = win;
  }

  const origin = normalizeOrigin(fields.origin);
  if (origin) event.origin = origin;
  return event;
}

/**
 * Atomic write-then-rename into <dataDir>/inbox/<ts>-<uuid>.json so DayBoot
 * never observes a half-written event file.
 */
export function writeInboxEvent(event, dataDir = resolveDataDir()) {
  const paths = getPaths(dataDir);
  fs.mkdirSync(paths.inboxDir, { recursive: true });
  const stamp = new Date().toISOString().replace(/[:.]/g, "-");
  const filename = `${stamp}-${crypto.randomUUID().slice(0, 8)}.json`;
  const target = path.join(paths.inboxDir, filename);
  const tmp = path.join(paths.inboxDir, `.${filename}.tmp`);
  fs.writeFileSync(tmp, JSON.stringify(event, null, 2) + "\n", { encoding: "utf8", mode: 0o600 });
  fs.renameSync(tmp, target);
  return { file: target, event };
}

export function readTodayJson(dataDir = resolveDataDir()) {
  const paths = getPaths(dataDir);
  if (fs.existsSync(paths.todayJson)) {
    return JSON.parse(fs.readFileSync(paths.todayJson, "utf8"));
  }
  return {
    schemaVersion: 1,
    status: "not_exported_yet",
    message: "Open DayBoot once (or complete a save) to generate export/today.json."
  };
}

export function readTodayMarkdown(dataDir = resolveDataDir()) {
  const paths = getPaths(dataDir);
  if (fs.existsSync(paths.todayMd)) {
    return fs.readFileSync(paths.todayMd, "utf8");
  }
  return "# DayBoot\n\nNo `export/TODAY.md` found yet. Open DayBoot to generate today's brief.\n";
}

export function inspectDoctor(dataDir = resolveDataDir()) {
  const paths = getPaths(dataDir);
  const countJson = (dir) => {
    if (!fs.existsSync(dir)) return 0;
    return fs.readdirSync(dir).filter((f) => f.endsWith(".json") && !f.startsWith(".")).length;
  };
  return {
    dataDir: paths.dataDir,
    hasStateFile: fs.existsSync(paths.stateFile),
    hasTodayJson: fs.existsSync(paths.todayJson),
    hasTodayMd: fs.existsSync(paths.todayMd),
    pendingInboxEvents: countJson(paths.inboxDir),
    processedInboxEvents: countJson(paths.processedDir),
    rejectedInboxEvents: countJson(paths.rejectedDir)
  };
}
