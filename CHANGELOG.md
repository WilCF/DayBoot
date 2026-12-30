# Changelog

All notable changes to DayBoot are documented here.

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
