# Engineering, Design, Accessibility & Security Review Records

This document captures the pre-ship review gates run prior to publishing `WilCF/DayBoot` under The Unlicense.

---

## 1. Design Critique (`DEGRADED-SELF` — single-context author/critic)

```
DESIGN CRITIQUE — DayBoot (apps/macos + apps/mobile) | DEGRADED-SELF
Stated intent: Give ADHD users a calm, local-first daily morning planning gate mirroring the
  "Plan Your Day in 15 minutes" spreadsheet (with 'meditate' pinned daily) plus low-friction
  focus/recovery tools across macOS, iPhone, Android, and desktop web (docs/specs/2026-12-30-dayboot-cross-platform.md).
Coverage:
  [x] Information hierarchy — Examined header bar, sage opening banner, 8-stage left rail, coral readiness CTA.
  [x] Flow / task completion — Walked RITUAL → SETUP → DUMP → EDIT → PRIORITIZE → TIME BOX → SELF CARE → CLOSING → Unlock.
  [x] Affordances & feedback — Examined progress bar, disabled/enabled coral button, timer banner, focus rings.
  [x] Design-system consistency — Both macOS (GeneratedTokens.swift) and PWA (tokens.css) consume design/tokens.json (33/33 AA).
  [x] Content & copy — Clean-room plain-language microcopy; zero shame mechanics or red broken-streak alerts.
  [x] Responsive / states — Mobile stacked layout (<768px), desktop left rail (>=768px), light/dark media tokens, reduced-motion.
  [x] Accessibility concerns — 3 items verified/fixed, routed to Section 2 below (→ #13).
```

Findings:
```
Finding #1  [Important]
  Observation:     apps/mobile/src/app.mjs called full render() every 1s inside focusInterval.
  Consequence:     Typing in Park/Wrap/Settings while a focus timer ran would disrupt input focus/caret [reasoned].
  Recommendation:  Update #focus-timer-clock textContent directly per tick; only re-render on start/stop.
  Status:          FIXED before release.

Finding #2  [Important]
  Observation:     apps/mobile/index.html used `style-src 'self'` while progress bar/timeline used dynamic inline style attributes.
  Consequence:     Strict CSP would block bar widths, hiding progress visually [reasoned].
  Recommendation:  Allow `style-src 'self' 'unsafe-inline'` while keeping `script-src 'self'` strictly locked.
  Status:          FIXED before release.

Finding #3  [Minor]  [→ #13]
  Observation:     macOS Full-Screen Blocker had triple-click lock icon only for emergency unlock.
  Consequence:     Keyboard-only users need an equivalent exit chord [reasoned].
  Recommendation:  Added Cmd+Shift+Option+E shortcut in BlockerPanelWindow.swift with VoiceOver label.
  Status:          FIXED before release.
```

Strengths (do NOT lose in revision):
- Faithfully preserves the calm black → sage → white-rail → coral spreadsheet rhythm across desktop and phone.
- **Minimum Viable Day** mode and **One-step-at-a-time** toggle materially reduce morning overwhelm while keeping `meditate` pinned daily.

---

## 2. WCAG 2.2 A/AA Review (Core Checklist — Static Markup)

```
WCAG 2.2 A/AA REVIEW
Artifact: apps/mobile/index.html + apps/mobile/src/{app.mjs,styles/app.css,styles/tokens.css} — full page
Inspection: static markup & deterministic contrast script (no browser automation runtime in container)
Coverage: Reviewed against the core checklist only.
          A core-checklist pass is a conformance FLOOR, not full WCAG 2.2 conformance.
          A live browser + screen-reader pass remains UNVERIFIABLE until tested by a human with AT.
Counts: PASS 14 | FAIL 0 | UNVERIFIABLE 2 | N/A 0
Blocking: NONE (2.1.1 Keyboard & 2.1.2 No Keyboard Trap pass static inspection)
Conformance: NO FAILURES in reviewed set; 2 UNVERIFIABLE criteria remain — NOT a full conformance claim
```

Key verified items:
- **SC 1.4.3 Contrast (Minimum) (AA):** PASS — 33/33 light & dark token pairings computed via `scripts/build-design-tokens.mjs` (all `≥ 4.5:1`).
- **SC 2.1.1 Keyboard (A) & SC 2.1.2 No Keyboard Trap (A):** PASS — native `<button>`, `<input>`, `<select>`, skip link, visible `:focus-visible` outline (`3px`). No traps in PWA; macOS blocker provides documented `⌘⇧⌥E` + triple-click emergency unlock.
- **SC 2.4.2 Page Titled (A):** PASS — `<title>DayBoot — Plan Your Day in 15 Minutes</title>`.
- **SC 2.4.7 Focus Visible (AA):** UNVERIFIABLE live (static `:focus-visible` outline verified in CSS; visual check pending live browser render).
- **SC 2.5.8 Target Size (Minimum) (AA):** PASS — `min-height: 44px; min-width: 44px;` on buttons and inputs (exceeds 24×24 CSS px floor).
- **SC 4.1.2 Name, Role, Value (A):** UNVERIFIABLE for AT announcement behavior (ARIA labels, `aria-live="polite"`, `aria-pressed`, `aria-current`, native controls present; real VoiceOver/TalkBack test requires human AT).
- **Motion safety (SC 2.3.3 adjunct):** Respects both `prefers-reduced-motion: reduce` (PWA) and `@Environment(\.accessibilityReduceMotion)` (macOS).

---

## 3. Security Gate Record

```
### Security gate: DayBoot Local Persistence, JSON Import & Web PWA Surface

- Surface: Static GitHub Pages PWA (apps/mobile/), local JSON backup import/export, .ics export, macOS LaunchAgent
- Threat model: reach=anyone loading hosted URL or importing a shared JSON file · submit=task titles, imported backup JSON, form inputs · gain=stored XSS in PWA, state wipe via malformed backup, accidental lockout on macOS
- Trust boundaries:
  - Imported JSON backup (PWA) -> validated at apps/mobile/src/core.mjs:validateImportedState() before mutating state
  - Imported JSON backup (macOS) -> validated at apps/macos/Sources/DayBootCore/Store.swift:importBackupJSON() before mutating state
  - DOM rendering (PWA) -> safe el() builder using textContent / createTextNode; zero innerHTML injection (app.replaceChildren() only)
  - .ics calendar export -> RFC 5545 backslash/comma/semicolon/newline escaping in both Store.swift and core.mjs
  - External links/CSP -> script-src 'self'; object-src 'none'; base-uri 'self'; zero third-party CDNs or analytics
- Gates and fail direction:
  - Backup import validator -> fails CLOSED: invalid JSON / missing plans / bad dayKey / out-of-range resetHour throws/returns ok:false and leaves existing state untouched
  - Morning unlock gate -> fails CLOSED on incomplete checklist, with explicit user-triggered Emergency Unlock
- Checks run:
  - node --test apps/mobile/tests/*.test.mjs -> 8 pass, 0 fail (includes malformed JSON & XSS escaping tests)
  - ./apps/macos/scripts/run-selftest.sh -> 22/22 pass (includes malformed JSON rejection & round-trip test)
  - grep -rn "innerHTML" apps/mobile/src/ -> 0 executable uses (comment only)
  - Secret/author scan across apps/, scripts/, design/, schemas/ -> ZERO hits
  - PDF/XLSX binary check -> NONE present
- Findings:
  - [Med] apps/mobile/src/app.mjs:248 — app.innerHTML = "" -> FIXED (replaced with app.replaceChildren())
  - [Med] apps/mobile/index.html — strict style-src blocked dynamic progress bar width -> FIXED (style-src 'self' 'unsafe-inline'; script-src 'self' intact)
- Credentials/scopes: none in app code or runtime (100% offline/local-first)
- PII held: user-entered task lists & optional reflections -> stored strictly on-device (~/Library/Application Support/DayBoot/state.json or browser localStorage) -> sole reader: user
```

---

## 4. Verification-Before-Completion Gate

1. **Claim:** DayBoot builds cleanly on macOS, passes all token/contrast checks, passes all Swift core and PWA unit tests, and is Unlicense-clean.
2. **Proof artifacts (fresh runs on 2026-12-30):**
   - `node scripts/build-design-tokens.mjs --check` → exit 0 (`6` outputs match; `33/33` WCAG 2.2 AA PASS).
   - `node --test apps/mobile/tests/*.test.mjs` → exit 0 (`8` pass, `0` fail).
   - `./apps/macos/scripts/run-selftest.sh` → exit 0 (`22/22` PASS).
   - `./apps/macos/scripts/build-app.sh` → exit 0 (`apps/macos/build/DayBoot.app`, includes `AppIcon.icns`).
   - Clean-room & secret scan → `0` hits, `0` PDF/XLSX files.
3. **Gate result:** `VERIFIED` (local build/tests); remote GitHub repo + CI/Pages read-back appended after push.
