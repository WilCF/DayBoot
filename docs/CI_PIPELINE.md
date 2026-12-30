# CI / CD Pipeline Record

### Pipeline change: Initial CI & GitHub Pages deployment

- Workflows added:
  - `.github/workflows/ci.yml`
  - `.github/workflows/pages.yml`
- Triggers:
  - `ci.yml`: `pull_request`, `push:main`, `workflow_dispatch`
  - `pages.yml`: `push:main` (scoped to `apps/mobile/**`, `design/tokens.json`, `scripts/build-design-tokens.mjs`, `.github/workflows/pages.yml`), `workflow_dispatch`
- What shipped:
  - Shift-left `ubuntu-latest` gate verifying design tokens, WCAG 2.2 AA contrast, JSON schema syntax, clean-room file check (no `.pdf`/`.xlsx`), PWA `node --test` suite, JS syntax, and webmanifest JSON.
  - `macos-15` job running `DayBootCore` self-tests and release Swift build.
  - GitHub Pages deployment publishing `apps/mobile/` after passing token and PWA selftests.
- Rollback path (pre-deploy): `git revert <commit>` or disable Pages in GitHub repository settings. No persistent server database or destructive migration exists.
- Freshness marker: `sw.js` `CACHE_NAME` (`dayboot-pwa-v1.0.0`) bumps on app shell updates and cleans old caches on `activate`.
- Re-run safety: All jobs are read-only checks or idempotent static-site deployments (`concurrency: group: pages`).
