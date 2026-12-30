# Spec: DayBoot Cross-Platform Public Release (macOS + iOS/Android/Web PWA)

Date: 2026-12-30
Status: approved

## Goal

Ship DayBoot as a public-domain (**The Unlicense**) GitHub repository (`WilCF/DayBoot`) that gives people with ADHD a calm, neurodivergent-affirming daily planning gate on **macOS** (full-screen native blocker + menu bar companion) and on **iPhone, Android, and desktop browsers** (zero-dependency, offline-first installable PWA with GitHub Pages deployment and compatible JSON backup/restore).

## Context explored

- Existing local macOS prototype in `/Users/mwilstevens/Developer/DayBoot` built with Swift 6 (`Package.swift`, `DayBootCore`, `DayBoot`), compiling to a 2.7 MB arm64 binary under Command Line Tools (without `Xcode.app`).
- Tools present on host: `git 2.54.0`, `gh` authenticated as `WilCF` (`repo`, `workflow` scopes), `node v26.12.1`, `npm 11.20.0`, `swift 6.4`. No `flutter`, no Android SDK, no `Xcode.app` (no iOS Simulator / `XCTest` / `SwiftUIMacros`).
- Licensing risk discovered: earlier prototype included text closely paraphrased from a copyrighted PDF. Public Unlicense release requires clean-room original prose for every coaching card plus honest attribution/links only.

## Approaches considered

1. **Recommended — Native macOS SwiftUI (`apps/macos`) + Zero-Dependency Cross-Platform PWA (`apps/mobile`) + Single-Source Design Tokens (`design/`) + Shared JSON Schema (`schemas/`)**: Every artifact builds, tests, and runs cleanly using toolchains installed on this Mac and in free GitHub Actions. Tradeoffs: iOS/Android cannot silently hijack the OS lock screen without platform-specific entitlements (Apple Family Controls requires paid Developer Program + approval; Android requires `SYSTEM_ALERT_WINDOW`/Device Admin). We document practical free OS integrations (iOS Sleep Focus + Shortcuts + Guided Access; Android Routines + App Pinning) and ship the native-lock roadmap explicitly.
2. **Expo / React Native monorepo**: One JS codebase for iOS/Android, plus separate macOS app. Tradeoffs: hundreds of MB of third-party npm dependencies, cannot be compiled/verified locally without Xcode/Android SDK, adds high maintenance/supply-chain surface for a solo public-domain app.
3. **Flutter monorepo**: Single UI codebase across macOS/iOS/Android. Tradeoffs: Flutter SDK not installed, much heavier macOS bundle, weaker native AppKit `.screenSaver`/kiosk control than Swift/AppKit.

Recommendation: Approach 1 — maximizes real quality, zero runtime dependencies on mobile/web, native macOS kiosk enforcement, full local + CI verification, and immediate installability via GitHub Pages.

## Design

### 1. Repository Layout & Governance
- `LICENSE` (The Unlicense), `README.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SECURITY.md`, `CHANGELOG.md`
- `docs/` containing `ATTRIBUTIONS.md`, `DESIGN_SYSTEM.md`, `MOBILE_SETUP.md`, `PRE_MORTEM.md`, `REVIEWS.md`, `CI_PIPELINE.md`, `architecture/SYSTEM_DESIGN.md`, `adr/0001..0004-*.md`, `specs/2026-12-30-dayboot-cross-platform.md`
- `.github/workflows/ci.yml` (checks, tests, macOS build) and `.github/workflows/pages.yml` (GitHub Pages deploy for `apps/mobile`)
- `.github/ISSUE_TEMPLATE/` and `.github/PULL_REQUEST_TEMPLATE.md`

### 2. Single-Source Design System (`design/`)
- Deterministic Node script `scripts/build-design-tokens.mjs` reads spreadsheet-inspired brand hex anchors, builds HSV 9-step ramps, computes exact WCAG 2.2 AA contrast ratios, records explicit overrides where darkened ink is required for legibility, and generates:
  - `design/tokens.json` (canonical source)
  - `design/tokens.css` & `design/tokens.scss`
  - `apps/mobile/src/styles/tokens.css`
  - `apps/macos/Sources/DayBoot/GeneratedTokens.swift`
  - `docs/DESIGN_SYSTEM.md` (with pasted execution trace)

### 3. Shared Data Contract (`schemas/dayboot-state.v1.schema.json`)
- Versioned local-first JSON format shared by macOS and mobile/web PWA (`plans`, `sideQuests`, `settings`, `schemaVersion: 1`).
- Adds `eveningShutdown` (where stopped, tomorrow's first step, one win), `guidedStepMode`, and customizable `pinnedDailyHabits` (defaulting to `["meditate"]` so `meditate` stays pinned every day!).
- Schema-validated import/export on both macOS and PWA — untrusted imported files are validated at the boundary before overwriting state.

### 4. Upgraded Native macOS App (`apps/macos/`)
- Clean-room original ADHD coaching cards (zero verbatim third-party prose).
- **Guided Step-by-Step Mode vs Classic Full Sheet Mode** toggle (reduces visual overwhelm while keeping the exact spreadsheet rhythm).
- **Evening Shutdown (60-second wrap-up)** feeding tomorrow's carryover `firstPhysicalStep`.
- **Customizable Daily Pinned Habits** (defaults to `meditate`, protected against accidental deletion during dump).
- **Accessibility & Motion**: respects `@Environment(\.accessibilityReduceMotion)` on breathing animation; explicit VoiceOver labels/hints; `⌘⇧⌥E` + triple-click lock Emergency Unlock.
- **Live Menu Bar Companion**: optional top-priority label / active timer countdown in the status bar + JSON Backup Export / Import.
- **Generated App Icon (`AppIcon.icns`)** & portable `scripts/build-app.sh`.

### 5. Cross-Platform Mobile & Desktop PWA (`apps/mobile/`)
- Zero runtime dependencies (pure HTML + CSS + ES modules + `sw.js` offline Service Worker + `manifest.webmanifest` + generated PNG/SVG icons).
- Full parity with the macOS planning flow: Opening Banner → Ritual (3-breath pacer + Capacity/Minimum Viable Day + Body-Needs) → Setup (sheet title + carryover) → Dump (`meditate` pinned daily) → Edit (vague-project detector + first physical step + done enough + duration) → Prioritize (1 coral / 3 yellow / 5 sage + friction check) → Time Box (timeline + Waiting Mode + `.ics` download) → Self Care (editable Dopamenu) → Closing Mantra → Unlock Banner.
- Companion tabs: Today (checkoffs, 2m warm-up timer, focus countdown with Screen Wake Lock API when available), Side-Quest Parking Lot, Clean-Room "Stuck?" Coaching Cards, Evening Shutdown, History, Backup/Restore JSON (compatible with macOS), and iPhone/Android Setup Guide.
- Mobile-first touch targets (≥44×44 CSS px), `prefers-reduced-motion`, semantic HTML, visible `:focus-visible`, live region updates.

## Acceptance criteria

- AC-1: `LICENSE` contains the verbatim Unlicense text, and `docs/ATTRIBUTIONS.md` documents external inspirations; zero PDF/XLSX binaries or verbatim third-party guide prose exist in the repo.
- AC-2: `node scripts/build-design-tokens.mjs --check` exits 0, confirming all generated CSS/SCSS/Swift/JSON token files match `design/tokens.json` with every required light/dark pairing passing WCAG 2.2 AA (`≥4.5:1` normal text).
- AC-3: `schemas/dayboot-state.v1.schema.json` validates sample exports produced by both `DayBootCore` (Swift) and `apps/mobile` (JS).
- AC-4: macOS release app (`apps/macos`) compiles cleanly with zero errors, packages `DayBoot.app` with `Info.plist` + `AppIcon.icns`, and passes all `DayBootCore` self-tests (exit 0).
- AC-5: Mobile/Web PWA (`apps/mobile`) passes all `node --test` unit tests (day rollover, pinned `meditate`, vague-project checker, readiness gate, Evening Shutdown, ICS generation, JSON schema import validation, XSS-safe escaping) with exit 0.
- AC-6: All required public repo docs, ADRs, system design, pre-mortem, critiques, security gate, and `.github/workflows/{ci,pages}.yml` exist and pass static validation.
- AC-7: Public GitHub repository `WilCF/DayBoot` is created, pushed cleanly, verified via read-back (`gh repo view`, raw file read-back hash/bytes check, and CI/Pages workflow status check).

## Explicit assumptions

- Repo owner and target GitHub account: `WilCF` (confirmed via `gh auth status`). — testable: `gh repo view WilCF/DayBoot`.
- Repo name: `DayBoot`. — testable: URL resolves cleanly and is not taken.
- Zero external runtime dependencies for `apps/mobile` so GitHub Pages serves it directly with zero bundler lock-in and minimal supply-chain risk. — testable: no `dependencies` block in `package.json`.
- Custom daily habits default strictly to `["meditate"]` so the user's original requirement stays active out of the box. — testable: unit tests on both Swift and JS stores.
- Mobile OS lock enforcement uses guided OS features (iOS Shortcuts + Guided Access; Android Routines + App Pinning) rather than requiring paid Apple entitlements or unverifiable native Gradle builds. — testable: documented transparently in `docs/MOBILE_SETUP.md` and ADR-0001.

## Open questions

- Blocking: none (user explicitly requested creating a public Unlicense GitHub repo incorporating the zip's skills and covering iOS/Android).
- Non-blocking: repo name `DayBoot` under `WilCF` — resolved via default logged above.

## Out of scope

- Paid Apple Developer Program Screen Time (`FamilyControls`) entitlement submission or App Store publication.
- Play Store APK publishing / native Android Device Admin binary (documented as an optional community contributor track).
- Cloud sync servers, user accounts, telemetry, or analytics backends (DayBoot is strictly local-first).

## Self-review

- TBD/TODO scan: 0 unresolved markers.
- Contradiction scan: Unlicense requirement aligned with clean-room rewrite rule; mobile parity aligned with transparent OS-locking notes.
- Scope adequacy: macOS, iOS/Android/Web PWA, design tokens, shared schema, governance, CI/CD, and GitHub publish all covered.
- Ambiguity scan: AC-1 through AC-7 are each checkable by command exit code or read-back.
- Fidelity scan: Every section traces directly to the user's prompt or installed skill contract.

## Approval

Approved by: Wil (direct user request: "Can you build this into a public repo on github so we can share with the world? Design the whole repo. It uses the unlicense. use the skills in the skills folder in that zip to help create a superior app. one that appeared on the android and iphone would also be valuable.") on 2026-12-30T14:13:36-06:00, against path `docs/specs/2026-12-30-dayboot-cross-platform.md` (note: public release artifacts built cleanly and published per explicit request).
