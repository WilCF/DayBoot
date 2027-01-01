import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { resolveDataDir, buildInboxEvent, writeInboxEvent } from "../src/bridge.mjs";
import { ingestInboxInNode, loadOrCreateState, saveStateAndExports } from "../src/state-engine.mjs";
import { createHubServer } from "../src/serve.mjs";
import { detectNotifier } from "../src/notify.mjs";

function makeTempDir() {
  return fs.mkdtempSync(path.join(os.tmpdir(), "dayboot-hub-test-"));
}

test("resolveDataDir honors DAYBOOT_DIR override cleanly", () => {
  const custom = path.join(os.tmpdir(), "custom-dayboot-dir");
  assert.equal(resolveDataDir({ DAYBOOT_DIR: custom }), path.resolve(custom));
});

test("standalone Node engine ingests inbox, deduplicates, rejects unsafe URIs, and mirrors TODAY.md", () => {
  const dataDir = makeTempDir();
  const mirrorDir = makeTempDir();
  try {
    const { state, currentKey } = loadOrCreateState(dataDir);
    state.settings.syncFolderPath = mirrorDir;
    state.plans[currentKey].mantra = "Private local mantra";
    saveStateAndExports(state, dataDir);

    const good = buildInboxEvent("propose_task", {
      eventId: "hub-evt-1",
      title: "Prep Raspberry Pi desk screen",
      firstPhysicalStep: "Flash OS image",
      estimatedMinutes: 30,
      origin: { provider: "github", kind: "repo", externalId: "issue-9", uri: "https://github.com/WilCF/DayBoot/issues/9" }
    });
    writeInboxEvent(good, dataDir);

    // Duplicate externalId should be skipped
    const dup = buildInboxEvent("propose_task", {
      eventId: "hub-evt-2",
      title: "Prep Pi screen duplicate",
      origin: { provider: "github", externalId: "issue-9" }
    });
    writeInboxEvent(dup, dataDir);

    // Unsafe URI should be quarantined to rejected/
    fs.writeFileSync(
      path.join(dataDir, "inbox", "999-bad.json"),
      JSON.stringify({ schemaVersion: 1, eventId: "bad-1", op: "propose_task", createdAt: new Date().toISOString(), title: "Bad", origin: { provider: "x", uri: "javascript:alert(1)" } })
    );

    const report = ingestInboxInNode(dataDir);
    assert.equal(report.processed, 1);
    assert.equal(report.duplicates, 1);
    assert.equal(report.rejected, 1);

    const md = fs.readFileSync(path.join(mirrorDir, "TODAY.md"), "utf8");
    assert.ok(md.includes("Prep Raspberry Pi desk screen"));
    assert.equal(md.includes("Private local mantra"), false);
    assert.ok(fs.existsSync(path.join(mirrorDir, "today.json")));
    assert.ok(fs.existsSync(path.join(dataDir, "inbox", "rejected", "999-bad.json")));
  } finally {
    fs.rmSync(dataDir, { recursive: true, force: true });
    fs.rmSync(mirrorDir, { recursive: true, force: true });
  }
});

test("Hub server fails closed when binding non-loopback without a token", () => {
  const dataDir = makeTempDir();
  try {
    assert.throws(() => createHubServer({ dataDir, host: "0.0.0.0", token: "" }), /Refusing to bind/);
  } finally {
    fs.rmSync(dataDir, { recursive: true, force: true });
  }
});

test("Hub HTTP API serves PWA, enforces Bearer auth, prevents traversal, and syncs state/inbox", async () => {
  const dataDir = makeTempDir();
  const token = "test-secret-token-123";
  const server = createHubServer({ dataDir, host: "127.0.0.1", token });

  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const { port } = server.address();
  const base = `http://127.0.0.1:${port}`;
  const auth = { Authorization: `Bearer ${token}`, "Content-Type": "application/json" };

  try {
    const health = await fetch(`${base}/api/health`).then((r) => r.json());
    assert.equal(health.ok, true);
    assert.equal(health.authRequired, true);

    const unauth = await fetch(`${base}/api/today`);
    assert.equal(unauth.status, 401);

    const html = await fetch(`${base}/`);
    assert.equal(html.status, 200);
    assert.ok((await html.text()).includes("DayBoot"));

    const traversal = await fetch(`${base}/..%2f..%2fetc%2fpasswd`);
    assert.equal(traversal.status, 403);

    const posted = await fetch(`${base}/api/inbox`, {
      method: "POST",
      headers: auth,
      body: JSON.stringify({ op: "propose_task", title: "Test Linux sync task", provider: "cli" })
    });
    assert.equal(posted.status, 201);

    const badState = await fetch(`${base}/api/state`, {
      method: "POST",
      headers: auth,
      body: JSON.stringify({ broken: true })
    });
    assert.ok(badState.status >= 400);

    const stateRes = await fetch(`${base}/api/state`, { headers: auth });
    assert.equal(stateRes.status, 200);
    const fullState = await stateRes.json();
    const firstPlan = Object.values(fullState.plans)[0];
    assert.ok(firstPlan.inboxSuggestions.some((s) => s.title === "Test Linux sync task"));

    const hist = await fetch(`${base}/api/history?query=meditate&days=7`, { headers: auth }).then((r) => r.json());
    assert.equal(hist.matchedCount, 1);

    const md = await fetch(`${base}/api/today.md`, { headers: auth }).then((r) => r.text());
    assert.ok(md.includes("Test Linux sync task"));
  } finally {
    server.close();
    fs.rmSync(dataDir, { recursive: true, force: true });
  }
});

test("detectNotifier returns valid descriptor without throwing", () => {
  const info = detectNotifier();
  assert.equal(typeof info.kind, "string");
  assert.equal(typeof info.available, "boolean");
});
