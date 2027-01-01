# Changelog

All notable changes to DayBoot are documented here.

## [Unreleased]

### Added
- `dayboot reconcile`: compares calendar, Reminders and agent-task snapshots with today's plan, queues what is missing and flags Top Priority time clashes. Dry run unless `--apply`.
- macOS: optional read-only export of due reminders from one chosen list.

## [1.2.0] — 2027-01-01

### Added
- **Full Windows, Linux, Raspberry Pi & mixed-device compatibility**:
  - `packages/dayboot-mcp/src/serve.mjs` (`dayboot serve` / `dayboot-hub`) — zero-dependency LAN/Tailscale/localhost Hub serving `apps/mobile/` with fail-closed Bearer auth on non-loopback binds, constant-time token comparison, and strict static path-traversal protection.
  - `packages/dayboot-mcp/src/state-engine.mjs` (`dayboot sync`) — standalone Node `state.json` engine with atomic `TODAY.md`/`today.json` exports, `syncFolderPath` mirroring, inbox validation/dedup/quarantine, and opt-in private reflections.
  - `packages/dayboot-mcp/src/notify.mjs` — safe argument/env-passed notifications for macOS (`osascript`), Linux/Pi (`notify-send`, headless-safe), and Windows (PowerShell WinRT toast).
  - Native OS launchers & installers: `apps/windows/` (PowerShell App/Kiosk + Scheduled Task), `apps/linux/` (XDG `.desktop` + autostart + CLI/MCP shims), and `apps/pi/` (hardened `systemd` Hub service + touchscreen desk kiosk).
  - Optional **DayBoot Hub Sync** panel inside the PWA (`apps/mobile/`, `sw.js` `v1.2.0` bypassing `/api/*` cache).
  - Expanded CI matrix across **`ubuntu-latest`**, **`windows-latest`** (incl. PowerShell parser check), and **`macos-15`**.
  - Added `docs/PLATFORMS.md` and `docs/adr/0005-cross-platform-hub-and-desktop-launchers.md`.

## [1.1.0] — 2027-01-01

### Added
- **Universal AI agent integration (Phase 1 + Phase 2)** — zero OAuth inside DayBoot, zero cloud backend:
  - `schemas/dayboot-inbox.v1.schema.json` append-only event contract with `origin` deep links & URI scheme allowlist (`https`, `http`, `mailto`, `vscode`, `obsidian`, `shortcuts`, `dayboot`).
  - `packages/dayboot-mcp/` zero-dependency stdio MCP server (`dayboot://today`, `dayboot://today-md`, 5 tools) + `dayboot` CLI (`today`, `propose`, `park`, `done`, `shutdown`, `doctor`).
  - `skills/dayboot-sync/SKILL.md` portable agent skill + `docs/AGENT_INTEGRATION.md`.
  - macOS & PWA **Suggested from your tools** tray inside `DUMP`, **Paste Agent Brief** (Markdown bullets or JSON), clickable source links, automatic atomic `today.json` / `TODAY.md` export with opt-in `exportPrivateReflections` (default `false`), mirror folder selector (macOS), and Android `share_target` / URL handoff (PWA).
- **macOS UX upgrades**: menu bar timer displays `<task> · <time>`, regular Dock/`Window`-menu app for Sidecar + `Screen` switcher on the locked sheet, resizable Companion window, and POSIX `flock` single-instance guard.

## [1.0.0] — 2026-12-30

### Added
- **Cross-platform repository layout** dedicated to the public domain under **The Unlicense**.
- **Single-source design system** (`design/`) generated deterministically with WCAG 2.2 AA contrast verification into JSON, CSS, SCSS, and Swift.
- **Shared persistence contract** (`schemas/dayboot-state.v1.schema.json`) for Mac ↔ phone JSON backup/restore.
- **Upgraded macOS app (`apps/macos/`)**:
  - Clean-room original coaching cards with respectful attribution links.
  - Toggle between **Guided Step-by-Step Mode** and **Classic Full Sheet Mode**.
  - **Evening Shutdown** wrap-up feeding tomorrow's first physical step.
  - Customizable **pinned daily habits** (defaulting to `meditate`).
  - **Reduce Motion** support, VoiceOver labels, live menu bar Top Priority/timer readout, JSON Export/Import backup, and `⌘⇧⌥E` + triple-click Emergency Unlock.
  - Programmatically generated `AppIcon.icns`.
- **Cross-platform Mobile & Web PWA (`apps/mobile/`)**:
  - Zero-dependency, offline-first installable web app for iPhone, Android, and desktop browsers.
  - Full 8-stage morning sheet, `meditate` daily habit, Guided vs Full Sheet toggle, 3-breath pacer, Capacity / Minimum Viable Day, Body-Needs scan, vague-project clarity checker, 1/3/5 priority slots, Time Box + Waiting Mode + `.ics` export, editable Dopamenu, 2-minute warm-up & focus timers (with Screen Wake Lock API), Side-Quest Parking Lot, clean-room "Stuck?" cards, Evening Shutdown, History, Backup/Restore, and iOS/Android setup guide.
- **CI/CD & Automation**: GitHub Actions CI (`ci.yml`) + automatic GitHub Pages deployment (`pages.yml`).
- **Engineering & design records**: Spec, System Design, 4 MADR ADRs, Pre-mortem, Design Critique, WCAG 2.2 A/AA Review, Security Gate, and Verification records.
