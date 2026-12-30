# Contributing to DayBoot

Thank you for helping make DayBoot gentler, clearer, and more useful! All contributions are released into the public domain under **The Unlicense** ([LICENSE](LICENSE)).

## Ground Rules

1. **Public-domain cleanliness:** Only submit original code, icons, and copy that you have the right to dedicate under The Unlicense. Do **not** paste verbatim quotes from copyrighted books, PDFs, or therapy guides; link to them as inspiration in `docs/ATTRIBUTIONS.md` instead.
2. **Neurodivergent-affirming design:** Prefer curiosity over coercion, clear boundaries over giant walls of text, and generous escape hatches over shame mechanics (no punitive broken-streak guilt).
3. **Single source of truth:**
   - Edit brand colors/type/spacing in `scripts/build-design-tokens.mjs`, then regenerate (`node scripts/build-design-tokens.mjs`). Do not hand-edit `design/tokens.css`, `tokens.scss`, or `GeneratedTokens.swift`.
   - Keep `schemas/dayboot-state.v1.schema.json` compatible with both `apps/macos` and `apps/mobile`.
4. **Zero-dependency mobile app:** Keep `apps/mobile/` free of runtime npm packages unless an ADR supersedes [ADR-0004](docs/adr/0004-zero-dependency-mobile-pwa.md).
5. **No telemetry or cloud lock-in:** DayBoot stays strictly local-first.

## Local Checks Before Opening a PR

```bash
# 1. Verify design tokens & WCAG 2.2 AA contrast ratios
node scripts/build-design-tokens.mjs --check

# 2. Verify mobile/web PWA unit tests & static safety checks
node --test apps/mobile/tests/*.test.mjs

# 3. Verify macOS Swift core tests & build (macOS 14+)
./apps/macos/scripts/run-selftest.sh
./apps/macos/scripts/build-app.sh
```
