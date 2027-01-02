# DayBoot

**A calm, local-first ADHD morning planning gate and daily companion — for macOS, iPhone, Android, and desktop web.**

Released into the public domain under **[The Unlicense](LICENSE)**. Zero accounts. Zero telemetry. Zero cloud servers.

---

## Why DayBoot?

Opening a laptop or phone straight into feeds, notifications, and half-finished tabs is a trap for executive function. DayBoot creates a gentle **first interaction of the day**:

1. **You got this.** (sage banner)
2. **RITUAL** — Guided 3-breath pacer (4s in · 2s hold · 6s out) + **Capacity check** (*Low / Minimum Viable Day*, *Steady*, *High*) + **Body-Needs quick scan** (water, food, meds, move, rest).
3. **SETUP** — Name today's sheet + pull in yesterday's unfinished items or the restart note left by your **Evening Shutdown**.
4. **DUMP** — Brain-dump tasks quickly. **`meditate` is pinned automatically every single day** (plus any custom daily habits you add).
5. **EDIT** — Live **"Project?"** detector nudges vague nouns (like `"Presentation"` or `"Taxes"`) into visible physical actions, with optional *first 30-second step*, *done enough*, and duration estimates.
6. **PRIORITIZE** — Clean 1 / 3 / 5 cap matching the original planning sheet: **1 × `top priority`** (coral), **3 × `important or urgent`** (warm cream — relaxed on Low/MVD days), **5 × `small task`** (sage green — `meditate` auto-slots here). Includes a neutral resistance check.
7. **TIME BOX** — Give your top priority a real start time on a visual timeline, export **Calendar `.ics`**, and optionally guard an upcoming appointment to stop waiting mode.
8. **SELF CARE** — One small daily intention with quick picks from your editable **Dopamenu**.
9. **CLOSING** — Daily mantra + readiness checklist → **Now Go Own Your Day.**

After unlocking, DayBoot stays available as a quiet companion with **2-minute warm-up & focus timers**, a **Side-Quest Parking Lot**, **clean-room "When You Feel Stuck" coaching cards**, a 60-second **Evening Shutdown (`Wrap`)**, non-punitive **History**, and **Mac ↔ Phone JSON backup/restore**.

---

## Platforms

| Platform | Implementation | How It Launches Daily |
| --- | --- | --- |
| **macOS 14+** | Native SwiftUI/AppKit (`apps/macos/`) — ~2.7 MB binary, multi-display `.screenSaver` blocker + menu bar companion | LaunchAgent on login + wake-from-sleep / reset-hour rollover (`4:00 AM` default) |
| **Windows 10/11** | `dayboot serve` Hub + Edge/Chrome App/Kiosk launcher (`apps/windows/`) | `install-startup.ps1` Scheduled Task at logon |
| **Linux (X11/Wayland)** | `dayboot serve` Hub + Chromium/Chrome App/Kiosk launcher (`apps/linux/`) | `install-linux.sh` XDG autostart + CLI/MCP shims |
| **Raspberry Pi** | Hardened `systemd` Hub service + optional desk touchscreen kiosk (`apps/pi/`) | `install-pi.sh` (`--kiosk` optional) over LAN / Tailscale |
| **iPhone / iPad** | Zero-dependency offline PWA (`apps/mobile/`) | Install via Safari → Add to Home Screen + Apple Shortcuts Automation + optional Guided Access ([Mobile Setup Guide](docs/MOBILE_SETUP.md)) |
| **Android** | Zero-dependency offline PWA (`apps/mobile/`) | Install via Chrome → Install app + Modes & Routines / Tasker + optional App Pinning ([Mobile Setup Guide](docs/MOBILE_SETUP.md)) |
| **Mixed Setups** | Any combination via self-hosted `dayboot serve` Hub, Syncthing/iCloud/Drive mirror folder, or JSON backup | See **[docs/PLATFORMS.md](docs/PLATFORMS.md)** |

> **Live Web / Mobile App (GitHub Pages):** `https://wilcf.github.io/DayBoot/` *(deploys automatically via `.github/workflows/pages.yml`)*

---

## Quick Start

### macOS App (Native Full-Screen Blocker)
Requires macOS 14+ and Swift 6 (Xcode Command Line Tools).

```bash
git clone https://github.com/WilCF/DayBoot.git
cd DayBoot

# Run DayBootCore self-tests
./apps/macos/scripts/run-selftest.sh

# Build DayBoot.app bundle (with AppIcon.icns)
./apps/macos/scripts/build-app.sh

# Try it immediately
open apps/macos/build/DayBoot.app

# Auto-start every morning on login (installs to /Applications/DayBoot.app + LaunchAgent)
./apps/macos/scripts/install-launch-agent.sh
```

> **Emergency Unlock on macOS:** Triple-click the lock icon in the top-right header **or** press **`⌘⇧⌥E`** whenever something urgent needs your Mac immediately. No guilt — reopen today's sheet from the menu bar anytime.

To remove auto-launch later:
```bash
./apps/macos/scripts/uninstall-launch-agent.sh
```

### Windows 10/11 (PowerShell)
Requires Node.js 22+ (zero npm dependencies). Uses Edge or Chrome in app/kiosk mode backed by the local `dayboot serve` Hub.

```powershell
git clone https://github.com/WilCF/DayBoot.git
cd DayBoot

powershell -ExecutionPolicy Bypass -File .\apps\windows\start-dayboot.ps1
```

Launch full-screen kiosk mode (optional):
```powershell
powershell -ExecutionPolicy Bypass -File .\apps\windows\start-dayboot.ps1 -Kiosk
```

Auto-start every day at logon (registers the `DayBootMorningGate` Scheduled Task; add `-Kiosk` or `-HubUrl https://your-hub:41777` if desired):
```powershell
powershell -ExecutionPolicy Bypass -File .\apps\windows\install-startup.ps1
```

Remove the logon task later:
```powershell
powershell -ExecutionPolicy Bypass -File .\apps\windows\uninstall-startup.ps1
```

> **Windows state:** `%APPDATA%\DayBoot\state.json` (override with `DAYBOOT_DIR` or `-DataDir`).

### Linux (X11 / Wayland)
Requires Node.js 22+ and `curl` (optional: Chromium, Chrome, Brave, or Edge; falls back to `xdg-open`).

```bash
git clone https://github.com/WilCF/DayBoot.git
cd DayBoot

./apps/linux/dayboot-launch.sh
```

Install `~/.local/bin/dayboot`, `~/.local/bin/dayboot-mcp`, the desktop launcher, and XDG autostart (add `--kiosk`, `--hub https://your-hub:41777`, or `--no-autostart` as needed):
```bash
./apps/linux/install-linux.sh
```

Remove launchers and CLI shims later:
```bash
./apps/linux/uninstall-linux.sh
```

> **Linux state:** `~/.local/share/dayboot/state.json` (honors `XDG_DATA_HOME` and `DAYBOOT_DIR`).

### Raspberry Pi (`systemd` Hub + Optional Desk Kiosk)
Requires Node.js 20+ (Node 22 recommended; Pi Zero 2 W, Pi 3, Pi 4, or Pi 5). Installs a hardened `dayboot-hub.service` (`NoNewPrivileges`, `ProtectSystem=strict`, `ReadWritePaths`, `PrivateTmp`), generates a `chmod 600` Bearer token in `~/.config/dayboot/hub.env`, and listens on port `41777`.

```bash
git clone https://github.com/WilCF/DayBoot.git
cd DayBoot

./apps/pi/install-pi.sh
```

Add a dedicated Chromium touchscreen kiosk on boot (install `chromium` first if needed):
```bash
./apps/pi/install-pi.sh --kiosk
```

Read your generated Bearer token locally on the Pi:
```bash
grep DAYBOOT_TOKEN ~/.config/dayboot/hub.env
```

Remove the service and kiosk autostart later:
```bash
./apps/pi/uninstall-pi.sh
```

### Mixed-Device Syncing (Any Combination)
Every surface shares `dayboot-state.v1` and `dayboot-inbox.v1`, so you can mix macOS, Windows, Linux, Raspberry Pi, iPhone, and Android using whichever topology fits:

1. **Always-On Hub (Recommended for LAN / Tailscale)**
   Run `./apps/pi/install-pi.sh` on a Pi (or run the Hub manually on any Mac, Windows, or Linux host — avoid exposing port `41777` to the public internet; prefer LAN or Tailscale):
   ```bash
   node packages/dayboot-mcp/src/cli.mjs serve --host 0.0.0.0 --port 41777 --token YOUR_SECRET
   ```
   - **Phones / web / desktops:** Open **DayBoot → Settings → DayBoot Hub Sync**, enter your Hub URL (e.g. `http://YOUR-PI.local:41777` or your Tailscale URL) and Bearer token, then click **Test Hub**, **Pull from Hub**, or **Push to Hub**.
   - **Windows / Linux launchers:** Pass `-HubUrl http://YOUR-PI.local:41777` to `install-startup.ps1` or `--hub http://YOUR-PI.local:41777` to `install-linux.sh`.
   - **Agents on any machine:** `POST /api/inbox` with `Authorization: Bearer YOUR_SECRET` and a JSON body like `{"op":"propose_task","title":"Review PR #42","provider":"github"}`.
2. **Zero-Hub Folder Sync (Syncthing, iCloud Drive, Dropbox, or Google Drive)**
   Point DayBoot (macOS Settings or `settings.syncFolderPath` in `state.json`) at a shared folder. Saves atomically mirror `TODAY.md` and `today.json` and read `inbox/`. On headless machines, run `dayboot sync` (or `node packages/dayboot-mcp/src/cli.mjs sync`) via cron or Task Scheduler.
3. **Manual Cross-Device Backup**
   Use **Settings → Export / Import Backup JSON** to move `dayboot-state.json` between any two devices (strictly validated against `schemas/dayboot-state.v1.schema.json`).

> See **[docs/PLATFORMS.md](docs/PLATFORMS.md)** for the full platform matrix and security notes.

### iPhone, Android & Desktop Web
Open **`https://wilcf.github.io/DayBoot/`** and follow **[docs/MOBILE_SETUP.md](docs/MOBILE_SETUP.md)** — or run locally with zero install:
```bash
python3 -m http.server 8080 --directory apps/mobile
```

---

## Architecture

```mermaid
flowchart LR
  Tokens["design/tokens.json\n(Single-source generator)"] --> CSS["tokens.css / tokens.scss"]
  Tokens --> SwiftTok["GeneratedTokens.swift"]
  Schema["schemas/dayboot-state.v1.schema.json"] <--> Mac["apps/macos\n(SwiftUI + AppKit)"]
  Schema <--> PWA["apps/mobile\n(Zero-dep iOS/Android/Web PWA)"]
  CSS --> PWA
  SwiftTok --> Mac
```

```
DayBoot/
├── apps/
│   ├── macos/          # Native SwiftUI/AppKit kiosk blocker + menu bar companion
│   ├── windows/        # PowerShell App/Kiosk launcher + Scheduled Task logon installer
│   ├── linux/          # X11/Wayland App/Kiosk launcher + XDG autostart + CLI shims
│   ├── pi/             # Hardened systemd Hub unit + Pi desk touchscreen kiosk installer
│   └── mobile/         # Zero-dependency offline-first PWA (iPhone, Android, Web, Hub UI)
├── packages/
│   └── dayboot-mcp/    # Zero-dependency MCP server, CLI, standalone sync engine & LAN Hub
├── skills/
│   └── dayboot-sync/   # Portable SKILL.md for Claude Code/Duet, HyperAgent, Antigravity, etc.
├── design/             # Single-source tokens (JSON, CSS, SCSS) + WCAG AA matrix
├── schemas/            # Shared state v1 + append-only inbox v1 JSON schemas
├── scripts/            # Deterministic token & cross-platform icon generators
├── docs/               # Spec, System Design, ADRs, Agent Guide, Mobile Guide, Reviews
└── .github/workflows/  # CI verification + GitHub Pages deployment
```

---

## Universal AI Agent Integration (`dayboot-mcp` + `TODAY.md` + `inbox/`)

DayBoot stays **zero-OAuth and local-first** while working with **any AI agent** (Claude Code, Claude Duet, HyperAgent, Antigravity, Cursor, Codex, etc.):

- **Single-writer outbox:** Every save atomically writes `export/today.json` and `export/TODAY.md` (optionally mirrored to iCloud Drive, Syncthing, Dropbox, or Obsidian). Private reflections (`mantra`, `selfCare`, `bodyNeeds`, shutdown win) stay local unless you opt in.
- **Append-only inbox:** Agents drop validated `dayboot-inbox.v1` events (`propose_task`, `park_side_quest`, `complete_task`, `save_shutdown_note`) into `inbox/`. Proposed items wait in a calm **"Suggested from your tools"** tray inside `DUMP` — they never hijack your 1/3/5 slots.
- **Zero-dependency MCP server & CLI:** `packages/dayboot-mcp/` exposes `dayboot://today`, `dayboot://today-md`, `get_today_plan`, `propose_dump_candidates`, `park_side_quest`, `complete_task`, and `save_shutdown_note`.
- **Portable skill:** Drop [`skills/dayboot-sync/SKILL.md`](skills/dayboot-sync/SKILL.md) into your agent so it uses your already-connected Gmail, Google Tasks, Calendar, GitHub, or project context to feed DayBoot.
- **No-MCP & mobile fallback:** Use **Paste Agent Brief** inside `DUMP` (accepts Markdown `- [ ]` bullets or JSON) or the Android **Share Target** / iOS Shortcuts URL (`?share_title=...&share_url=...`).

See **[docs/AGENT_INTEGRATION.md](docs/AGENT_INTEGRATION.md)** for copy-paste MCP configs and run `node packages/dayboot-mcp/src/cli.mjs doctor` to inspect your setup.

---

## Verification Checks

```bash
# Single-source design tokens + 33/33 WCAG 2.2 AA contrast pairings
node scripts/build-design-tokens.mjs --check

# Mobile / Web PWA unit & security tests
node --test apps/mobile/tests/*.test.mjs

# Universal MCP server & CLI integration tests
node --test packages/dayboot-mcp/tests/*.test.mjs

# macOS Swift core self-tests & release build
./apps/macos/scripts/run-selftest.sh
./apps/macos/scripts/build-app.sh
```

---

## Privacy & Local-First Guarantee

- **macOS state:** `~/Library/Application Support/DayBoot/state.json`
- **Mobile / Web state:** Browser `localStorage` (`dayboot.state.v1`)
- Zero telemetry, zero crash reporting, zero analytics, zero remote API calls.
- Move data between Mac and phone anytime using **Settings → Export / Import Backup JSON** (validated strictly before replacing existing data).

---

## Documentation & Engineering Records

- [Specification](docs/specs/2026-12-30-dayboot-cross-platform.md)
- [System Design](docs/architecture/SYSTEM_DESIGN.md)
- [ADRs](docs/adr/) — [0001 Dual-Surface Architecture](docs/adr/0001-dual-surface-macos-plus-pwa.md) · [0002 Clean-Room Unlicense Content](docs/adr/0002-clean-room-public-domain-content.md) · [0003 Shared Local-First Schema](docs/adr/0003-local-first-shared-state-schema.md) · [0004 Zero-Dependency Mobile PWA](docs/adr/0004-zero-dependency-mobile-pwa.md) · [0005 Cross-Platform Hub & Launchers](docs/adr/0005-cross-platform-hub-and-desktop-launchers.md)
- [Design System & Contrast Matrix](docs/DESIGN_SYSTEM.md)
- [Cross-Platform Guide (Windows / Linux / Pi / Mixed Setups)](docs/PLATFORMS.md)
- [AI Agent Integration Guide (MCP / CLI / Skill)](docs/AGENT_INTEGRATION.md)
- [Mobile Setup Guide (iOS & Android)](docs/MOBILE_SETUP.md)
- [Pre-mortem](docs/PRE_MORTEM.md) · [Design, A11y, Security & Verification Reviews](docs/REVIEWS.md) · [CI Pipeline Record](docs/CI_PIPELINE.md)
- [Attributions & License Boundaries](docs/ATTRIBUTIONS.md)
- [Contributing](CONTRIBUTING.md) · [Code of Conduct](CODE_OF_CONDUCT.md) · [Security Policy](SECURITY.md) · [Changelog](CHANGELOG.md)

## License

Dedicated to the public domain under **[The Unlicense](LICENSE)**. See [docs/ATTRIBUTIONS.md](docs/ATTRIBUTIONS.md) for conceptual inspirations (the *"Plan Your Day in 15 minutes"* planning sheet and neurodivergent-affirming coaching frameworks).
