---
status: "accepted"
date: 2026-12-30
decision-makers: "WilCF (project owner, via explicit cross-platform repo request)"
consulted: "tech-stack-selection + system-design analysis 2026-12-30"
informed: "Public contributors"
---

# Use native macOS SwiftUI/AppKit plus a zero-dependency cross-platform PWA

## Context and Problem Statement

DayBoot must run as a real full-screen daily blocker on macOS *and* be genuinely usable on iPhone and Android without shipping unverified broken builds or hundreds of megabytes of dependencies. We need to choose a cross-platform architecture that works with the toolchains actually available (`swift 6.4` CLT, `node 26`, no `Xcode.app`, no Android SDK, no `flutter`).

## Decision Drivers

* Real macOS kiosk blocking (`.screenSaver` overlay across all displays, `NSApplication.PresentationOptions`)
* Immediate installability on iPhone (Safari) and Android (Chrome) at zero cost
* Buildability and testability in local CLT + free GitHub Actions CI
* Minimal supply-chain surface and maximum longevity (Type 2 reversibility)
* Zero paid Apple Developer Program requirement to try or self-host

## Tech Stack Decision Matrix (Weighted WANTs, locked pre-score)

**MUST screen:**
- Must ship as public-domain (The Unlicense) source code — binds (project owner mandate).
- Must build & pass automated checks on this host / free GitHub Actions without paid entitlements — binds (measured fact: no `Xcode.app`, `flutter`, or Android SDK installed).
- Eliminated: *Flutter* (SDK absent; unverified mobile build) and *Expo/React Native* (cannot verify native iOS/Android binaries locally; heavy native toolchain dependency).

**WANT matrix (survivors: Native macOS + Zero-dep PWA vs. Native macOS + Vite/React PWA):**

| Criterion | Weight | macOS + Zero-dep PWA | macOS + Vite/React PWA |
| --- | ---: | ---: | ---: |
| Zero runtime supply-chain risk | 10 | 5 (INFERENCE) = 50 | 3 (INFERENCE) = 30 |
| Instant GitHub Pages deploy (no bundler) | 9 | 5 (FACT: static files) = 45 | 3 (INFERENCE: build step) = 27 |
| Offline-first reliability & size | 8 | 5 (INFERENCE: <60 KB) = 40 | 4 (INFERENCE) = 32 |
| Reversibility / contributor onboarding | 8 | 5 (Type 2, plain ES modules) = 40 | 4 (Type 2) = 32 |
| Complex stateful UI ergonomics | 6 | 3 (INFERENCE) = 18 | 5 (INFERENCE) = 30 |
| **Weighted total** | | **193** | **151** |

Gap = 42 points (well outside the single-weight-step tie band of 10 × 2 = 20). Confidence: medium (bundle/build facts verified locally; ergonomics scores are INFERENCE).

## Considered Options

* Native macOS SwiftUI/AppKit (`apps/macos/`) + zero-dependency installable PWA (`apps/mobile/`)
* Native macOS + Vite/React PWA
* Expo / React Native monorepo
* Flutter single-codebase monorepo

## Decision Outcome

Chosen option: "Native macOS SwiftUI/AppKit + zero-dependency installable PWA", because it preserves true macOS kiosk-level blocking, delivers immediate free iPhone/Android installation via GitHub Pages with zero third-party runtime dependencies, and stays 100% verifiable in CI.

### Consequences

* Good, because macOS gets a tiny native binary (~2.7 MB) with full multi-display blocking and zero webview overhead.
* Good, because iPhone and Android users can install DayBoot today from GitHub Pages with offline support and zero app-store gatekeeping.
* Bad, because iOS/Android PWAs cannot override the OS lock screen automatically; mobile users rely on free OS automations (iOS Shortcuts + Guided Access, Android Routines + App Pinning) unless optional native wrappers are contributed later.
* Bad, because UI logic exists in two clean codebases (Swift + vanilla JS), guarded against drift by `design/tokens.json` and `schemas/dayboot-state.v1.schema.json`.

### Confirmation

- `apps/macos` builds and passes `DayBootCore` self-tests.
- `apps/mobile` passes `node --test` and serves cleanly via `.github/workflows/pages.yml`.
- Reversal trigger: if community contributors actively maintain a paid Apple Developer `FamilyControls` / Android `DeviceAdmin` app and commit to CI signing, add `apps/ios/` or `apps/android/` alongside (not replacing) `apps/mobile/`.
