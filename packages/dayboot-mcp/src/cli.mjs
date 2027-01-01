#!/usr/bin/env node
/**
 * DayBoot CLI — quick terminal bridge for shell scripts, cron, Claude Code, and humans.
 */

import path from "node:path";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import {
  resolveDataDir,
  buildInboxEvent,
  writeInboxEvent,
  readTodayJson,
  readTodayMarkdown,
  queryTaskHistory,
  inspectDoctor
} from "./bridge.mjs";
import { runReconcile } from "./reconcile.mjs";
import { taskHistory } from "./history.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const serverScript = path.resolve(__dirname, "server.mjs");

function parseFlags(args) {
  const positional = [];
  const flags = {};
  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a.startsWith("--")) {
      const key = a.slice(2);
      const next = args[i + 1];
      if (next !== undefined && !next.startsWith("--")) {
        flags[key] = next;
        i += 1;
      } else {
        flags[key] = true;
      }
    } else {
      positional.push(a);
    }
  }
  return { positional, flags };
}

function main() {
  const [, , cmd, ...rest] = process.argv;
  const { positional, flags } = parseFlags(rest);
  const dataDir = typeof flags.dir === "string" ? path.resolve(flags.dir) : resolveDataDir();

  if (!cmd || cmd === "help" || cmd === "--help" || cmd === "-h") {
    console.log(`DayBoot CLI (zero-dependency local bridge)

Usage:
  dayboot today [--json | --md]
  dayboot history [query] [--days 7] [--from YYYY-MM-DD] [--to YYYY-MM-DD] [--completed] [--json]
  dayboot propose "<title>" [--step "..."] [--done "..."] [--mins 15] [--provider "..."] [--kind task|email|agent|repo] [--id "..."] [--uri "..."] [--hint "..."]
  dayboot park "<text>" [--provider "..."] [--uri "..."]
  dayboot done "<task title>" [--task-id "..."] [--note "..."] [--provider "..."]
  dayboot shutdown [--stopped "..."] [--next "..."] [--win "..."]
  dayboot history ["<task>"] [--days 7] [--from YYYY-MM-DD] [--to YYYY-MM-DD]
  dayboot reconcile [--apply] [--notify] [--now <ISO time>]   (dry run unless --apply)
  dayboot doctor
`);
    return;
  }

  try {
    if (cmd === "today") {
      if (flags.json) {
        console.log(JSON.stringify(readTodayJson(dataDir), null, 2));
      } else {
        process.stdout.write(readTodayMarkdown(dataDir));
      }
      return;
    }

    if (cmd === "history") {
      console.log(JSON.stringify(taskHistory(dataDir, {
        task: positional.join(" "), from: flags.from, to: flags.to, days: flags.days
      }), null, 2));
      return;
    }

    if (cmd === "reconcile") {
      const now = flags.now ? new Date(flags.now) : new Date();
      if (Number.isNaN(now.getTime())) throw new Error("--now must be an ISO time.");
      const result = runReconcile(dataDir, { now, apply: flags.apply === true });
      console.log(JSON.stringify(result, null, 2));
      if (flags.notify === true && flags.apply === true && result.alerts.length) {
        // Text goes in as an argument, never as script source.
        execFileSync("/usr/bin/osascript", [
          "-e", "on run argv", "-e", "display notification (item 1 of argv) with title \"DayBoot sync\"", "-e", "end run",
          "--", result.alerts.join("\n")
        ]);
      }
      return;
    }

    if (cmd === "history") {
      const q = positional.join(" ").trim();
      const res = queryTaskHistory({
        query: q || undefined,
        days: flags.days !== undefined ? Number(flags.days) : undefined,
        from: typeof flags.from === "string" ? flags.from : undefined,
        to: typeof flags.to === "string" ? flags.to : undefined,
        onlyCompleted: Boolean(flags.completed)
      }, dataDir);
      if (flags.json) {
        console.log(JSON.stringify(res, null, 2));
      } else {
        const label = res.query ? `"${res.query}"` : "all tasks";
        console.log(`DayBoot History for ${label} (${res.from || "?"} to ${res.to || "?"})`);
        console.log(`Days in range with plan: ${res.daysInRange} (total saved: ${res.totalDaysWithPlans})`);
        console.log(`Completed: ${res.completedCount} of ${res.matchedCount} entries`);
        if (res.daysCompleted.length) {
          console.log(`Completed days: ${res.daysCompleted.join(", ")}`);
        }
        for (const e of res.entries) {
          console.log(`  ${e.dayKey} [${e.isCompleted ? "x" : " "}] ${e.title}`);
        }
      }
      return;
    }

    if (cmd === "propose") {
      const title = positional.join(" ").trim();
      const origin = flags.provider
        ? {
            provider: String(flags.provider),
            kind: typeof flags.kind === "string" ? flags.kind : undefined,
            externalId: typeof flags.id === "string" ? flags.id : undefined,
            uri: typeof flags.uri === "string" ? flags.uri : undefined,
            contextHint: typeof flags.hint === "string" ? flags.hint : undefined
          }
        : undefined;
      const evt = buildInboxEvent("propose_task", {
        title,
        firstPhysicalStep: typeof flags.step === "string" ? flags.step : undefined,
        doneEnough: typeof flags.done === "string" ? flags.done : undefined,
        estimatedMinutes: flags.mins !== undefined ? Number(flags.mins) : undefined,
        origin
      });
      const res = writeInboxEvent(evt, dataDir);
      console.log(`Queued propose_task (${res.event.eventId}) -> ${res.file}`);
      return;
    }

    if (cmd === "park") {
      const text = positional.join(" ").trim();
      const origin = flags.provider
        ? {
            provider: String(flags.provider),
            kind: "manual",
            uri: typeof flags.uri === "string" ? flags.uri : undefined
          }
        : undefined;
      const evt = buildInboxEvent("park_side_quest", { text, origin });
      const res = writeInboxEvent(evt, dataDir);
      console.log(`Queued park_side_quest (${res.event.eventId}) -> ${res.file}`);
      return;
    }

    if (cmd === "done") {
      const title = positional.join(" ").trim();
      const evt = buildInboxEvent("complete_task", {
        taskId: typeof flags["task-id"] === "string" ? flags["task-id"] : undefined,
        title: title || undefined,
        note: typeof flags.note === "string" ? flags.note : undefined,
        origin: flags.provider ? { provider: String(flags.provider) } : undefined
      });
      const res = writeInboxEvent(evt, dataDir);
      console.log(`Queued complete_task (${res.event.eventId}) -> ${res.file}`);
      return;
    }

    if (cmd === "shutdown") {
      const evt = buildInboxEvent("save_shutdown_note", {
        whereIStopped: typeof flags.stopped === "string" ? flags.stopped : undefined,
        nextFirstStep: typeof flags.next === "string" ? flags.next : undefined,
        oneWin: typeof flags.win === "string" ? flags.win : undefined
      });
      const res = writeInboxEvent(evt, dataDir);
      console.log(`Queued save_shutdown_note (${res.event.eventId}) -> ${res.file}`);
      return;
    }

    if (cmd === "doctor") {
      const info = inspectDoctor(dataDir);
      console.log(JSON.stringify({
        ...info,
        mcpConfigSnippet: {
          mcpServers: {
            dayboot: {
              command: "node",
              args: [serverScript],
              env: { DAYBOOT_DIR: dataDir }
            }
          }
        }
      }, null, 2));
      return;
    }

    console.error(`Unknown command: ${cmd}. Run 'dayboot help'.`);
    process.exit(1);
  } catch (err) {
    console.error(`Error: ${err instanceof Error ? err.message : String(err)}`);
    process.exit(1);
  }
}

main();
