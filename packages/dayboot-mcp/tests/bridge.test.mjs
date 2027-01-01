import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn, execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import {
  isSafeUri,
  buildInboxEvent,
  writeInboxEvent,
  queryTaskHistory,
  inspectDoctor
} from "../src/bridge.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const SERVER = path.resolve(__dirname, "../src/server.mjs");
const CLI = path.resolve(__dirname, "../src/cli.mjs");

function makeTempDir() {
  return fs.mkdtempSync(path.join(os.tmpdir(), "dayboot-mcp-test-"));
}

test("isSafeUri allows expected deep links and blocks unsafe schemes", () => {
  assert.equal(isSafeUri("https://mail.google.com/mail/u/0/#inbox/123"), true);
  assert.equal(isSafeUri("vscode://file/Users/dev/project"), true);
  assert.equal(isSafeUri("obsidian://open?vault=Notes"), true);
  assert.equal(isSafeUri("mailto:alex@example.com"), true);
  assert.equal(isSafeUri("javascript:alert(1)"), false);
  assert.equal(isSafeUri("data:text/html,<script>alert(1)</script>"), false);
  assert.equal(isSafeUri("file:///etc/passwd"), false);
});

test("buildInboxEvent validates payloads and rejects bad URIs or empty fields", () => {
  const evt = buildInboxEvent("propose_task", {
    title: "Reply to Alex on Q1 budget",
    firstPhysicalStep: "Open thread and draft 3 bullets",
    estimatedMinutes: 15,
    origin: {
      provider: "gmail",
      kind: "email",
      externalId: "thr-123",
      uri: "https://mail.google.com/mail/u/0/#inbox/thr-123"
    }
  });
  assert.equal(evt.schemaVersion, 1);
  assert.equal(evt.op, "propose_task");
  assert.equal(evt.origin.provider, "gmail");

  assert.throws(() => buildInboxEvent("propose_task", { title: "   " }));
  assert.throws(() => buildInboxEvent("propose_task", { title: "x", origin: { provider: "web", uri: "javascript:alert(1)" } }));
  assert.throws(() => buildInboxEvent("unknown_op", {}));
});

test("writeInboxEvent writes atomically and doctor counts pending events", () => {
  const dir = makeTempDir();
  try {
    const evt = buildInboxEvent("park_side_quest", { text: "Check bike tire pressure" });
    const written = writeInboxEvent(evt, dir);
    assert.ok(fs.existsSync(written.file));
    const doc = inspectDoctor(dir);
    assert.equal(doc.pendingInboxEvents, 1);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test("CLI propose, park, done, shutdown, and doctor work end-to-end", () => {
  const dir = makeTempDir();
  try {
    execFileSync("node", [CLI, "propose", "Review auth PR #42", "--provider", "github", "--kind", "repo", "--uri", "https://github.com/org/repo/pull/42", "--mins", "25", "--dir", dir]);
    execFileSync("node", [CLI, "park", "Read SQLite WAL docs", "--dir", dir]);
    execFileSync("node", [CLI, "done", "Reply to Alex", "--dir", dir]);
    execFileSync("node", [CLI, "shutdown", "--stopped", "PR review", "--next", "Merge after green CI", "--win", "Shipped fix", "--dir", dir]);
    const doctorOut = JSON.parse(execFileSync("node", [CLI, "doctor", "--dir", dir], { encoding: "utf8" }));
    assert.equal(doctorOut.pendingInboxEvents, 4);
    assert.ok(doctorOut.mcpConfigSnippet.mcpServers.dayboot);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test("MCP stdio server handles initialize, resources, tools, and unsafe URI rejection", async () => {
  const dir = makeTempDir();
  fs.mkdirSync(path.join(dir, "export"), { recursive: true });
  fs.writeFileSync(path.join(dir, "export", "today.json"), JSON.stringify({ dayKey: "2027-01-01", capacity: "low", topPriority: "Ship auth fix" }));
  fs.writeFileSync(path.join(dir, "export", "TODAY.md"), "# DayBoot\n\nCapacity: low\n");

  let child;
  try {
    child = spawn("node", [SERVER], { env: { ...process.env, DAYBOOT_DIR: dir }, stdio: ["pipe", "pipe", "pipe"] });
    const responses = new Map();
    let buf = "";

    child.stdout.on("data", (chunk) => {
      buf += chunk.toString("utf8");
      const lines = buf.split("\n");
      buf = lines.pop();
      for (const line of lines) {
        if (!line.trim()) continue;
        const msg = JSON.parse(line);
        if (msg.id !== undefined) responses.set(msg.id, msg);
      }
    });

    const rpc = (id, method, params = {}) => new Promise((resolve, reject) => {
      child.stdin.write(JSON.stringify({ jsonrpc: "2.0", id, method, params }) + "\n");
      const deadline = Date.now() + 3000;
      const timer = setInterval(() => {
        if (responses.has(id)) {
          clearInterval(timer);
          resolve(responses.get(id));
        } else if (Date.now() > deadline) {
          clearInterval(timer);
          reject(new Error(`Timeout waiting for rpc ${id} (${method})`));
        }
      }, 15);
    });

    const init = await rpc(1, "initialize", { protocolVersion: "2024-11-05", clientInfo: { name: "test", version: "1.0" }, capabilities: {} });
    assert.equal(init.result.serverInfo.name, "dayboot-mcp");

    const resList = await rpc(2, "resources/list");
    assert.equal(resList.result.resources.length, 3);

    const todayRes = await rpc(3, "resources/read", { uri: "dayboot://today" });
    assert.ok(todayRes.result.contents[0].text.includes("low"));

    const toolList = await rpc(4, "tools/list");
    assert.equal(toolList.result.tools.length, 6);

    const propose = await rpc(5, "tools/call", {
      name: "propose_dump_candidates",
      arguments: {
        items: [{ title: "Draft API spec", firstPhysicalStep: "Create file", provider: "claude-code", uri: "vscode://file/spec.md", estimatedMinutes: 30 }]
      }
    });
    assert.ok(!propose.result.isError);
    assert.equal(inspectDoctor(dir).pendingInboxEvents, 1);

    const bad = await rpc(6, "tools/call", {
      name: "propose_dump_candidates",
      arguments: { items: [{ title: "Bad link", provider: "evil", uri: "javascript:alert(1)" }] }
    });
    assert.equal(bad.result.isError, true);

  } finally {
    child?.kill();
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test("queryTaskHistory counts check-offs across days and omits private reflections", () => {
  const dir = makeTempDir();
  try {
    const sampleState = {
      schemaVersion: 1,
      plans: {
        "2026-12-30": {
          dayKey: "2026-12-30",
          mantra: "Private mantra",
          tasks: [
            { title: "meditate", isCompleted: true, isPinnedDaily: true, priorityTier: "small_task" },
            { title: "draft story", isCompleted: false }
          ]
        },
        "2026-12-31": {
          dayKey: "2026-12-31",
          mantra: "Private mantra 2",
          tasks: [
            { title: "meditate", isCompleted: false, isPinnedDaily: true, priorityTier: "small_task" }
          ]
        },
        "2027-01-01": {
          dayKey: "2027-01-01",
          mantra: "Private mantra 3",
          tasks: [
            { title: "Meditate", isCompleted: true, isPinnedDaily: true, priorityTier: "small_task" }
          ]
        }
      },
      sideQuests: [],
      settings: { resetHour: 4 }
    };
    fs.writeFileSync(path.join(dir, "state.json"), JSON.stringify(sampleState));

    const res = queryTaskHistory({ query: "meditate", from: "2026-12-30", to: "2027-01-01" }, dir);
    assert.equal(res.daysInRange, 3);
    assert.equal(res.matchedCount, 3);
    assert.equal(res.completedCount, 2);
    assert.deepEqual(res.daysCompleted, ["2026-12-30", "2027-01-01"]);
    assert.deepEqual(res.daysIncomplete, ["2026-12-31"]);
    assert.equal(JSON.stringify(res).includes("Private mantra"), false);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
