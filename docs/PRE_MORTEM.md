# Pre-mortem: DayBoot Public Release

**Failure statement:** It is 2027-01-30. The DayBoot public release failed: a user on macOS got trapped out of an urgent Zoom call with no obvious exit, another user's public fork surfaced copyrighted text falsely marked public domain, and mobile Safari users lost stale offline updates after a bad Service Worker cache.

### Risk sweep (unranked)
- **Technical:** macOS `.screenSaver` blocker swallows `Cmd+Tab`/`Cmd+Q` during an emergency; Service Worker serves stale assets after deploy; imported malformed JSON wipes `localStorage`/state; XSS via task titles containing `<script>` or quotes inside the PWA; Swift 6 macro build failure on CLT-only Macs.
- **Process:** GitHub Pages workflow silently fails or gets 403 on `.github/workflows/*`; design tokens drift between Swift and CSS; public repo committed before checking secret/PDF/copyright exclusions.
- **Assumptions:** Users always know triple-click emergency exit; iPhone/Android users expect full OS-level app blocking automatically from a PWA; every user has midnight = end of day (false for night owls).
- **External:** Apple CLT toolchain omits `XCTest` and `SwiftUIMacros`; iOS Safari enforces ~5 MB `localStorage` quota and restricts background web app blocking without `FamilyControls` entitlements.
- **People:** ADHD users abandon DayBoot under shame if missed days show red failure indicators or if strict validation blocks a depleted nervous system.

### What the plan most needed to be true
- The macOS Emergency Unlock is discoverable and always works even when keyboard shortcuts are suppressed.
- Clean-room coaching copy is genuinely original and free of third-party copyrighted wording.
- Mobile PWA clearly communicates what browsers can and cannot lock (no overpromising OS kiosk mode on iOS/Android).
- Both macOS Swift and JS PWA pass real automated tests on this machine before pushing to GitHub.

### Top risks (likelihood × impact)

| # | Risk (plan-specific) | Likelihood | Impact | Traced to |
| --- | --- | --- | --- | --- |
| 1 | macOS user trapped during urgent situation | M | H | `BlockerWindowManager.swift` kiosk `PresentationOptions` |
| 2 | Third-party copyrighted text or PDF leaked into Unlicense repo | M | H | Early prototype coaching copy + `LICENSE` |
| 3 | Imported JSON corrupts/wipes local data or injects HTML in PWA | L | H | `apps/mobile/src/store.js` & DOM rendering |
| 4 | Service Worker caches broken/stale app shell indefinitely | M | M | `apps/mobile/sw.js` caching strategy |
| 5 | Token/schema drift between macOS and PWA | M | M | Dual-surface architecture (`ADR-0001`) |

### Prevention requirements

**Risk 1: macOS user trapped during urgent situation**
- Necessary conditions: Kiosk mode active AND no working escape shortcut/UI affordance AND user panics.
- Prevention requirement: Provide BOTH triple-click lock icon AND `Cmd+Shift+Option+E` emergency unlock, clearly mentioned in `README.md` and tooltip; never block `Ctrl+Opt+Cmd+Power` or Safe Boot; restore `NSApp.presentationOptions = []` in `applicationWillTerminate` and on unlock.
- Owner: IMPLEMENTER (macOS) + VERIFIER
- Checkpoint: Code inspection of `BlockerWindowManager.swift` + `DailyBootView.swift` verifying both escape paths and clean teardown.
- Ship gate: blocks full plan.

**Risk 2: Copyrighted text/PDF leaked into Unlicense repo**
- Necessary conditions: Unreviewed coaching copy or reference `.pdf`/`.xlsx` committed.
- Prevention requirement: Rewrite all coaching cards from scratch; add `*.pdf`/`*.xlsx` to `.gitignore`; run regex grep audit across staged repo for third-party trademarks/author footers/verbatim phrases before push.
- Owner: IMPLEMENTER + VERIFIER
- Checkpoint: `git ls-files` confirms zero `.pdf`/`.xlsx`; grep audit exits clean (documented in `docs/REVIEWS.md`).
- Ship gate: blocks full plan.

**Risk 3: Malformed JSON import or XSS in PWA**
- Necessary conditions: Raw `innerHTML` with unescaped user strings OR unvalidated JSON import overwriting storage.
- Prevention requirement: Render all user text via `textContent` / strict DOM helper (no unsafe `innerHTML` with user strings); validate imported JSON strictly against required schema shape before mutating state; keep rollback copy in memory until validation passes.
- Owner: IMPLEMENTER (PWA) + VERIFIER
- Checkpoint: `node --test apps/mobile/tests/dayboot.test.mjs` includes malformed JSON rejection test + XSS string test.
- Ship gate: blocks full plan.

**Risk 4: Stale Service Worker cache**
- Necessary conditions: Cache-first strategy never checks version or cleans old caches.
- Prevention requirement: Version `CACHE_NAME` explicitly in `sw.js`, delete obsolete caches on `activate`, use network-first for HTML/JSON navigation and stale-while-revalidate for static assets, and skipWaiting cleanly.
- Owner: IMPLEMENTER (PWA)
- Checkpoint: Static inspection + `sw.js` unit/syntax check in CI.
- Ship gate: blocks step: Pages deploy.

**Risk 5: Design token drift across Swift & CSS**
- Necessary conditions: Hand-editing `GeneratedTokens.swift` or `tokens.css` independently.
- Prevention requirement: Single-source `scripts/build-design-tokens.mjs` generates all outputs from `design/tokens.json` and runs `--check` in CI.
- Owner: IMPLEMENTER + CI
- Checkpoint: `node scripts/build-design-tokens.mjs --check` exits 0 locally and in `.github/workflows/ci.yml`.
- Ship gate: blocks full plan.

### Gate summary
- Blocks full plan: Risks 1, 2, 3, 5.
- Blocks specific step only: Risk 4 (Pages deploy).
