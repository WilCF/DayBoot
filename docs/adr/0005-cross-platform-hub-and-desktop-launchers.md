---
status: "accepted"
date: 2027-01-01
decision-makers: "WilCF (project owner, requested Windows, Linux, Raspberry Pi, and mixed-setup compatibility)"
consulted: "tech-stack-selection + security-and-hardening 2027-01-01"
informed: "Public contributors"
---

# Add zero-dependency Node Hub (`dayboot serve`) and thin native OS launchers for Windows, Linux, and Raspberry Pi

## Context and Problem Statement

DayBoot shipped with a native macOS SwiftUI/AppKit app and a browser-based mobile PWA. Users asked to run DayBoot natively on Windows, Linux, Raspberry Pi (including headless servers and desk touchscreens), and any mixed-device combination without losing DayBoot's zero-dependency, local-first, public-domain (The Unlicense) design.

## Decision Drivers

* Runs effortlessly on low-RAM ARM hardware (e.g., Raspberry Pi Zero 2 W / Pi 4 / Pi 5)
* Zero runtime npm dependencies (minimal supply-chain risk)
* Single source of truth for state (`state.json`), inbox events, and UI (`apps/mobile/`)
* Fail-closed security when exposed on a LAN or Tailscale tailnet
* Thin, auditable OS launchers instead of bundling Chromium via Electron

## Considered Options

* Zero-dependency `node:http` Hub (`dayboot serve`) + standalone Node inbox/outbox engine + thin PowerShell (Windows), XDG/systemd (Linux), and Pi kiosk/service launchers
* Electron cross-platform wrapper — rejected: adds 150+ MB bundle, heavy RAM usage on Pi, large dependency surface
* Tauri (Rust + WebView) — rejected: requires Rust/platform build toolchains not installed here and heavier cross-compile matrix for Pi ARMv7/ARM64

## Decision Outcome

Chosen option: "Zero-dependency `node:http` Hub + thin OS launchers", because it runs directly on Node 20+ on macOS, Windows, Linux, and Raspberry Pi with ~25 MB RAM, reuses the exact WCAG 2.2 AA PWA (`apps/mobile/`), and fails closed without a Bearer token on non-loopback binds.

### Consequences

* Good, because Windows/Linux/Pi users get standalone `TODAY.md`/`today.json` export, `inbox/` ingestion, desktop notifications, app/kiosk autostart, and optional LAN/Tailscale Hub sync with zero third-party packages.
* Good, because any mix of Mac + Windows + Linux + Pi + iPhone + Android can share one Hub or Syncthing folder seamlessly.
* Bad, because browser app/kiosk mode on Windows/Linux is slightly easier to Alt+Tab out of than macOS's AppKit `.screenSaver` overlay (documented honestly in `docs/PLATFORMS.md`).

### Confirmation

- `packages/dayboot-mcp/tests/hub-and-engine.test.mjs` verifies fail-closed non-loopback bind, Bearer auth, path-traversal protection, state validation, and inbox ingest/mirroring.
- `.github/workflows/ci.yml` runs tests on `ubuntu-latest`, `windows-latest`, and `macos-15`, including `bash -n` and PowerShell parser checks.
