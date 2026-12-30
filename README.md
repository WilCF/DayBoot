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
| **iPhone / iPad** | Zero-dependency offline PWA (`apps/mobile/`) | Install via Safari → Add to Home Screen + Apple Shortcuts Automation + optional Guided Access ([Mobile Setup Guide](docs/MOBILE_SETUP.md)) |
| **Android** | Zero-dependency offline PWA (`apps/mobile/`) | Install via Chrome → Install app + Modes & Routines / Tasker + optional App Pinning ([Mobile Setup Guide](docs/MOBILE_SETUP.md)) |
| **Windows / Linux / Web** | Same zero-dependency PWA (`apps/mobile/`) | Open hosted GitHub Pages URL or serve locally |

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
│   └── mobile/         # Zero-dependency offline-first PWA (iPhone, Android, Web)
├── design/             # Single-source tokens (JSON, CSS, SCSS) + WCAG AA matrix
├── schemas/            # Shared dayboot-state.v1.schema.json backup contract
├── scripts/            # Deterministic token & cross-platform icon generators
├── docs/               # Spec, System Design, ADRs, Pre-mortem, Reviews, Mobile Guide
└── .github/workflows/  # CI verification + GitHub Pages deployment
```

---

## Verification Checks

```bash
# Single-source design tokens + 33/33 WCAG 2.2 AA contrast pairings
node scripts/build-design-tokens.mjs --check

# Mobile / Web PWA unit & security tests
node --test apps/mobile/tests/*.test.mjs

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
- [ADRs](docs/adr/) — [0001 Dual-Surface Architecture](docs/adr/0001-dual-surface-macos-plus-pwa.md) · [0002 Clean-Room Unlicense Content](docs/adr/0002-clean-room-public-domain-content.md) · [0003 Shared Local-First Schema](docs/adr/0003-local-first-shared-state-schema.md) · [0004 Zero-Dependency Mobile PWA](docs/adr/0004-zero-dependency-mobile-pwa.md)
- [Design System & Contrast Matrix](docs/DESIGN_SYSTEM.md)
- [Mobile Setup Guide (iOS & Android)](docs/MOBILE_SETUP.md)
- [Pre-mortem](docs/PRE_MORTEM.md) · [Design, A11y, Security & Verification Reviews](docs/REVIEWS.md) · [CI Pipeline Record](docs/CI_PIPELINE.md)
- [Attributions & License Boundaries](docs/ATTRIBUTIONS.md)
- [Contributing](CONTRIBUTING.md) · [Code of Conduct](CODE_OF_CONDUCT.md) · [Security Policy](SECURITY.md) · [Changelog](CHANGELOG.md)

## License

Dedicated to the public domain under **[The Unlicense](LICENSE)**. See [docs/ATTRIBUTIONS.md](docs/ATTRIBUTIONS.md) for conceptual inspirations (the *"Plan Your Day in 15 minutes"* planning sheet and neurodivergent-affirming coaching frameworks).
