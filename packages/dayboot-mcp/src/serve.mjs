#!/usr/bin/env node
/**
 * DayBoot Zero-Dependency Hub Server (Linux / Windows / Raspberry Pi / macOS)
 * Serves the installable PWA (apps/mobile/) and exposes a local-first sync API
 * so any mix of Windows, Linux, Pi, macOS, iPhone, and Android can share one hub
 * over localhost, LAN, or Tailscale.
 *
 * Security invariants:
 * - Default bind is 127.0.0.1 (loopback only).
 * - Binding to a non-loopback host for write routes fails CLOSED unless DAYBOOT_TOKEN / --token is set
 *   (or --allow-unauthenticated-lan is passed explicitly).
 * - Static file serving strictly enforces root containment (no path traversal).
 */
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";
import {
  resolveDataDir,
  buildInboxEvent,
  writeInboxEvent,
  readTodayJson,
  readTodayMarkdown,
  queryTaskHistory
} from "./bridge.mjs";
import {
  loadOrCreateState,
  saveStateAndExports,
  ingestInboxInNode
} from "./state-engine.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const DEFAULT_STATIC_DIR = path.resolve(__dirname, "../../../apps/mobile");
const MAX_BODY_BYTES = 10 * 1024 * 1024;

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".webmanifest": "application/manifest+json; charset=utf-8",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".ico": "image/x-icon",
  ".md": "text/markdown; charset=utf-8"
};

function isLoopbackHost(host) {
  return host === "127.0.0.1" || host === "localhost" || host === "::1";
}

function constantTimeEquals(a, b) {
  const ab = Buffer.from(String(a || ""));
  const bb = Buffer.from(String(b || ""));
  if (ab.length !== bb.length) return false;
  return crypto.timingSafeEqual(ab, bb);
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    let bytes = 0;
    const chunks = [];
    req.on("data", (chunk) => {
      bytes += chunk.length;
      if (bytes > MAX_BODY_BYTES) {
        reject(Object.assign(new Error("Payload too large"), { statusCode: 413 }));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on("end", () => {
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString("utf8")));
      } catch {
        reject(Object.assign(new Error("Invalid JSON body"), { statusCode: 400 }));
      }
    });
    req.on("error", reject);
  });
}

function sendJson(res, status, obj) {
  const body = JSON.stringify(obj, null, 2);
  res.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff"
  });
  res.end(body);
}

export function createHubServer({
  dataDir = resolveDataDir(),
  staticDir = DEFAULT_STATIC_DIR,
  host = "127.0.0.1",
  token = process.env.DAYBOOT_TOKEN || "",
  allowUnauthenticatedLan = false
} = {}) {
  const resolvedStatic = path.resolve(staticDir);
  const nonLoopback = !isLoopbackHost(host);
  if (nonLoopback && !token && !allowUnauthenticatedLan) {
    throw new Error(
      "Refusing to bind DayBoot Hub to a non-loopback address without --token / DAYBOOT_TOKEN (fail closed). Pass --token <secret> or bind to 127.0.0.1."
    );
  }

  // Ensure initial state & exports exist immediately on startup
  ingestInboxInNode(dataDir);

  function checkAuth(req) {
    if (!token) return !nonLoopback || allowUnauthenticatedLan;
    const hdr = req.headers.authorization || "";
    const provided = hdr.startsWith("Bearer ") ? hdr.slice(7).trim() : String(req.headers["x-dayboot-token"] || "");
    return constantTimeEquals(provided, token);
  }

  const server = http.createServer(async (req, res) => {
    const url = new URL(req.url || "/", `http://${req.headers.host || "localhost"}`);
    const pathname = decodeURIComponent(url.pathname);

    try {
      // Public liveness check (no personal data)
      if (pathname === "/api/health" && req.method === "GET") {
        const { currentKey } = loadOrCreateState(dataDir);
        return sendJson(res, 200, {
          ok: true,
          version: "1.2.0",
          platform: process.platform,
          arch: process.arch,
          dayKey: currentKey,
          authRequired: Boolean(token)
        });
      }

      if (pathname.startsWith("/api/")) {
        if (!checkAuth(req)) {
          return sendJson(res, 401, { error: "Unauthorized. Provide Authorization: Bearer <DAYBOOT_TOKEN>." });
        }

        if (pathname === "/api/today" && req.method === "GET") {
          return sendJson(res, 200, readTodayJson(dataDir));
        }
        if (pathname === "/api/today.md" && req.method === "GET") {
          const md = readTodayMarkdown(dataDir);
          res.writeHead(200, {
            "Content-Type": "text/markdown; charset=utf-8",
            "Cache-Control": "no-store",
            "X-Content-Type-Options": "nosniff"
          });
          return res.end(md);
        }
        if (pathname === "/api/history" && req.method === "GET") {
          const daysParam = url.searchParams.get("days");
          const result = queryTaskHistory({
            query: url.searchParams.get("query") || undefined,
            days: daysParam ? Number(daysParam) : undefined,
            from: url.searchParams.get("from") || undefined,
            to: url.searchParams.get("to") || undefined,
            onlyCompleted: url.searchParams.get("completed") === "true"
          }, dataDir);
          return sendJson(res, 200, result);
        }
        if (pathname === "/api/state" && req.method === "GET") {
          ingestInboxInNode(dataDir);
          const { state } = loadOrCreateState(dataDir);
          return sendJson(res, 200, state);
        }
        if (pathname === "/api/state" && req.method === "POST") {
          const body = await readJsonBody(req);
          saveStateAndExports(body, dataDir);
          const ingest = ingestInboxInNode(dataDir);
          return sendJson(res, 200, { ok: true, ingest });
        }
        if (pathname === "/api/inbox" && req.method === "POST") {
          const body = await readJsonBody(req);
          const evt = buildInboxEvent(body.op, body);
          const written = writeInboxEvent(evt, dataDir);
          const ingest = ingestInboxInNode(dataDir);
          return sendJson(res, 201, { ok: true, eventId: written.event.eventId, ingest });
        }
        if (pathname === "/api/sync" && req.method === "POST") {
          const ingest = ingestInboxInNode(dataDir);
          return sendJson(res, 200, { ok: true, ingest });
        }
        return sendJson(res, 404, { error: "API route not found" });
      }

      // Static PWA serving with strict path-traversal containment
      if (req.method !== "GET" && req.method !== "HEAD") {
        res.writeHead(405);
        return res.end("Method Not Allowed");
      }
      const rel = pathname === "/" ? "index.html" : pathname.replace(/^\/+/, "");
      const candidate = path.resolve(resolvedStatic, rel);
      if (candidate !== resolvedStatic && !candidate.startsWith(resolvedStatic + path.sep)) {
        res.writeHead(403);
        return res.end("Forbidden");
      }
      let target = candidate;
      if (!fs.existsSync(target) || fs.statSync(target).isDirectory()) {
        target = path.join(resolvedStatic, "index.html");
      }
      const ext = path.extname(target).toLowerCase();
      res.writeHead(200, {
        "Content-Type": MIME[ext] || "application/octet-stream",
        "X-Content-Type-Options": "nosniff"
      });
      if (req.method === "HEAD") return res.end();
      fs.createReadStream(target).pipe(res);
    } catch (err) {
      const code = err?.statusCode || 500;
      sendJson(res, code, { error: err instanceof Error ? err.message : String(err) });
    }
  });

  return server;
}

// Run directly if executed as CLI binary
if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(fileURLToPath(import.meta.url))) {
  const args = process.argv.slice(2);
  const flagVal = (name, fallback) => {
    const i = args.indexOf(`--${name}`);
    return i >= 0 && args[i + 1] ? args[i + 1] : fallback;
  };
  const host = flagVal("host", process.env.DAYBOOT_HOST || "127.0.0.1");
  const port = Number(flagVal("port", process.env.DAYBOOT_PORT || "41777"));
  const dataDir = path.resolve(flagVal("dir", resolveDataDir()));
  const token = flagVal("token", process.env.DAYBOOT_TOKEN || "");
  const allowUnauthenticatedLan = args.includes("--allow-unauthenticated-lan");

  const server = createHubServer({ dataDir, host, token, allowUnauthenticatedLan });
  server.listen(port, host, () => {
    console.log(`DayBoot Hub running on http://${host}:${port}`);
    console.log(`Data dir: ${dataDir}`);
    console.log(`Auth: ${token ? "Bearer token enabled" : (isLoopbackHost(host) ? "Loopback-only" : "UNAUTHENTICATED LAN")}`);
  });
}
