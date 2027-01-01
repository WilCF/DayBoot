#!/usr/bin/env node
/**
 * DayBoot Local MCP Server (stdio JSON-RPC 2.0, zero runtime dependencies)
 * Exposes read-only today context + safe append-only inbox tools so ANY MCP-compatible
 * AI agent (Claude Code, Claude Duet, HyperAgent, Antigravity, Cursor, Codex, etc.)
 * can collaborate with DayBoot without OAuth tokens or race conditions.
 */

import readline from "node:readline";
import {
  resolveDataDir,
  buildInboxEvent,
  writeInboxEvent,
  readTodayJson,
  readTodayMarkdown,
  queryTaskHistory
} from "./bridge.mjs";
import { taskHistory } from "./history.mjs";

const PROTOCOL_VERSION = "2024-11-05";
const SERVER_INFO = { name: "dayboot-mcp", version: "1.0.0" };
const DATA_DIR = resolveDataDir();

const TOOLS = [
  {
    name: "get_today_plan",
    description: "Read the user's current DayBoot daily plan, capacity level (low/steady/high), top priority, first physical step, time box, and parked side quests. Always respect 'low' (Minimum Viable Day) capacity.",
    inputSchema: {
      type: "object",
      properties: {
        format: { type: "string", enum: ["json", "markdown"], default: "json" }
      }
    }
  },
  {
    name: "get_task_history",
    description: "Read-only track record across past days: how often a task was planned and checked off. Use for questions like 'how often did I meditate last week?'. Set from/to for a calendar week; otherwise it covers the last `days` days. Days without a plan are unknown, not missed.",
    inputSchema: {
      type: "object",
      properties: {
        task: { type: "string", maxLength: 240, description: "Words in the task title. Omit for all tasks." },
        from: { type: "string", description: "First day, YYYY-MM-DD." },
        to: { type: "string", description: "Last day, YYYY-MM-DD. Defaults to the latest recorded day." },
        days: { type: "integer", minimum: 1, maximum: 3660, default: 7 }
      }
    }
  },
  {
    name: "get_task_history",
    description: "Read-only historical lookup across all saved DayBoot days in state.json (kept indefinitely; never auto-deleted). Answers questions like 'how often did I meditate last week?' or 'show completed tasks matching X'. Omits private reflections (mantra, self-care, body check).",
    inputSchema: {
      type: "object",
      properties: {
        query: { type: "string", maxLength: 120, description: "Case-insensitive substring match on task title (e.g. 'meditate')." },
        days: { type: "integer", minimum: 1, maximum: 3650, description: "Look back N days from today (e.g. 7 for last week, 30 for last month)." },
        from: { type: "string", description: "Optional inclusive start date (YYYY-MM-DD)." },
        to: { type: "string", description: "Optional inclusive end date (YYYY-MM-DD)." },
        onlyCompleted: { type: "boolean", default: false }
      }
    }
  },
  {
    name: "propose_dump_candidates",
    description: "Queue 1-10 concrete task suggestions into DayBoot's 'Suggested from your tools' tray inside DUMP. Never bypasses user prioritization. Write concrete action verbs, not vague project names.",
    inputSchema: {
      type: "object",
      required: ["items"],
      properties: {
        items: {
          type: "array",
          minItems: 1,
          maxItems: 10,
          items: {
            type: "object",
            required: ["title"],
            properties: {
              title: { type: "string", minLength: 1, maxLength: 240 },
              firstPhysicalStep: { type: "string", maxLength: 280 },
              doneEnough: { type: "string", maxLength: 280 },
              estimatedMinutes: { type: "integer", minimum: 1, maximum: 720 },
              provider: { type: "string", maxLength: 64 },
              kind: { type: "string", enum: ["agent", "email", "task", "calendar", "repo", "manual"] },
              externalId: { type: "string", maxLength: 256 },
              uri: { type: "string", maxLength: 2048 },
              contextHint: { type: "string", maxLength: 280 }
            }
          }
        }
      }
    }
  },
  {
    name: "park_side_quest",
    description: "Capture an unrelated distraction, idea, or follow-up into DayBoot's Side-Quest Parking Lot so the user stays focused on their current task.",
    inputSchema: {
      type: "object",
      required: ["text"],
      properties: {
        text: { type: "string", minLength: 1, maxLength: 240 },
        provider: { type: "string", maxLength: 64 },
        uri: { type: "string", maxLength: 2048 },
        contextHint: { type: "string", maxLength: 280 }
      }
    }
  },
  {
    name: "complete_task",
    description: "Queue a request to mark a matching DayBoot task complete (by taskId, externalId, or title).",
    inputSchema: {
      type: "object",
      properties: {
        taskId: { type: "string", maxLength: 128 },
        title: { type: "string", maxLength: 240 },
        note: { type: "string", maxLength: 400 },
        provider: { type: "string", maxLength: 64 },
        externalId: { type: "string", maxLength: 256 }
      }
    }
  },
  {
    name: "save_shutdown_note",
    description: "Leave end-of-session breadcrumbs for DayBoot's Evening Shutdown so tomorrow's SETUP surfaces the next tiny step automatically.",
    inputSchema: {
      type: "object",
      properties: {
        whereIStopped: { type: "string", maxLength: 400 },
        nextFirstStep: { type: "string", maxLength: 400 },
        oneWin: { type: "string", maxLength: 400 },
        provider: { type: "string", maxLength: 64 }
      }
    }
  }
];

const RESOURCES = [
  {
    uri: "dayboot://today",
    name: "Today's DayBoot Plan (JSON)",
    description: "Simplified read-only snapshot of today's plan, capacity, priorities, and parked side quests.",
    mimeType: "application/json"
  },
  {
    uri: "dayboot://today-md",
    name: "Today's DayBoot Brief (Markdown)",
    description: "Concise LLM-friendly Markdown summary of today's plan.",
    mimeType: "text/markdown"
  },
  {
    uri: "dayboot://history",
    name: "DayBoot 30-Day Task History (JSON)",
    description: "Read-only 30-day task completion summary across saved days (excludes private reflections).",
    mimeType: "application/json"
  }
];

function send(message) {
  process.stdout.write(JSON.stringify(message) + "\n");
}

function sendResult(id, result) {
  send({ jsonrpc: "2.0", id, result });
}

function sendError(id, code, message) {
  send({ jsonrpc: "2.0", id, error: { code, message } });
}

function handleToolCall(name, args = {}) {
  if (name === "get_today_plan") {
    const format = args.format === "markdown" ? "markdown" : "json";
    const text = format === "markdown"
      ? readTodayMarkdown(DATA_DIR)
      : JSON.stringify(readTodayJson(DATA_DIR), null, 2);
    return { content: [{ type: "text", text }] };
  }

  if (name === "get_task_history") {
    return { content: [{ type: "text", text: JSON.stringify(taskHistory(DATA_DIR, args), null, 2) }] };
  }

  if (name === "get_task_history") {
    const history = queryTaskHistory(args, DATA_DIR);
    return { content: [{ type: "text", text: JSON.stringify(history, null, 2) }] };
  }

  if (name === "propose_dump_candidates") {
    const items = Array.isArray(args.items) ? args.items.slice(0, 10) : [];
    if (items.length === 0) {
      throw new Error("items must be a non-empty array.");
    }
    const queued = items.map((item) => {
      const origin = item.provider
        ? {
            provider: item.provider,
            kind: item.kind,
            externalId: item.externalId,
            uri: item.uri,
            contextHint: item.contextHint
          }
        : undefined;
      const evt = buildInboxEvent("propose_task", {
        title: item.title,
        firstPhysicalStep: item.firstPhysicalStep,
        doneEnough: item.doneEnough,
        estimatedMinutes: item.estimatedMinutes,
        origin
      });
      return writeInboxEvent(evt, DATA_DIR);
    });
    return {
      content: [{
        type: "text",
        text: JSON.stringify({
          queued: queued.length,
          note: "Items queued into DayBoot's 'Suggested from your tools' inbox tray (priority slots untouched).",
          eventIds: queued.map((q) => q.event.eventId)
        }, null, 2)
      }]
    };
  }

  if (name === "park_side_quest") {
    const origin = args.provider
      ? { provider: args.provider, kind: "agent", uri: args.uri, contextHint: args.contextHint }
      : undefined;
    const evt = buildInboxEvent("park_side_quest", { text: args.text, origin });
    const res = writeInboxEvent(evt, DATA_DIR);
    return {
      content: [{ type: "text", text: JSON.stringify({ parked: evt.title, eventId: res.event.eventId }, null, 2) }]
    };
  }

  if (name === "complete_task") {
    const origin = (args.provider || args.externalId)
      ? { provider: args.provider || "agent", externalId: args.externalId }
      : undefined;
    const evt = buildInboxEvent("complete_task", {
      taskId: args.taskId,
      title: args.title,
      note: args.note,
      origin
    });
    const res = writeInboxEvent(evt, DATA_DIR);
    return {
      content: [{ type: "text", text: JSON.stringify({ queued: "complete_task", eventId: res.event.eventId }, null, 2) }]
    };
  }

  if (name === "save_shutdown_note") {
    const origin = args.provider ? { provider: args.provider, kind: "agent" } : undefined;
    const evt = buildInboxEvent("save_shutdown_note", {
      whereIStopped: args.whereIStopped,
      nextFirstStep: args.nextFirstStep,
      oneWin: args.oneWin,
      origin
    });
    const res = writeInboxEvent(evt, DATA_DIR);
    return {
      content: [{ type: "text", text: JSON.stringify({ queued: "save_shutdown_note", eventId: res.event.eventId }, null, 2) }]
    };
  }

  throw new Error(`Unknown tool: ${name}`);
}

function handleMessage(msg) {
  if (!msg || msg.jsonrpc !== "2.0") return;
  const { id, method, params } = msg;

  // Notifications carry no id
  if (id === undefined || id === null) return;

  try {
    if (method === "initialize") {
      sendResult(id, {
        protocolVersion: PROTOCOL_VERSION,
        capabilities: {
          tools: {},
          resources: {}
        },
        serverInfo: SERVER_INFO
      });
    } else if (method === "ping") {
      sendResult(id, {});
    } else if (method === "resources/list") {
      sendResult(id, { resources: RESOURCES });
    } else if (method === "resources/read") {
      const uri = params?.uri;
      if (uri === "dayboot://today") {
        sendResult(id, {
          contents: [{ uri, mimeType: "application/json", text: JSON.stringify(readTodayJson(DATA_DIR), null, 2) }]
        });
      } else if (uri === "dayboot://today-md") {
        sendResult(id, {
          contents: [{ uri, mimeType: "text/markdown", text: readTodayMarkdown(DATA_DIR) }]
        });
      } else if (uri === "dayboot://history") {
        sendResult(id, {
          contents: [{ uri, mimeType: "application/json", text: JSON.stringify(queryTaskHistory({ days: 30 }, DATA_DIR), null, 2) }]
        });
      } else {
        sendError(id, -32002, `Resource not found: ${uri}`);
      }
    } else if (method === "tools/list") {
      sendResult(id, { tools: TOOLS });
    } else if (method === "tools/call") {
      const name = params?.name;
      const args = params?.arguments || {};
      try {
        sendResult(id, handleToolCall(name, args));
      } catch (err) {
        sendResult(id, {
          isError: true,
          content: [{ type: "text", text: err instanceof Error ? err.message : String(err) }]
        });
      }
    } else {
      sendError(id, -32601, `Method not found: ${method}`);
    }
  } catch (err) {
    sendError(id, -32603, err instanceof Error ? err.message : String(err));
  }
}

const rl = readline.createInterface({ input: process.stdin, crlfDelay: Infinity });
rl.on("line", (line) => {
  const trimmed = line.trim();
  if (!trimmed) return;
  try {
    handleMessage(JSON.parse(trimmed));
  } catch {
    sendError(null, -32700, "Parse error");
  }
});
