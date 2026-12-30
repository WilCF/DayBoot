---
status: "accepted"
date: 2026-12-30
decision-makers: "WilCF (project owner)"
consulted: "tech-stack-selection + ci-cd-and-automation 2026-12-30"
informed: "Public contributors"
---

# Build the mobile & web companion as a zero-dependency ES-module PWA

## Context and Problem Statement

We want DayBoot to install cleanly on iPhone, Android, and desktop browsers from GitHub Pages with near-instant startup, full offline functionality, zero build-tool fragility, and minimal security attack surface.

## Decision Drivers

* Zero runtime npm dependencies (`security-and-hardening` Step 6: prefer stdlib)
* Offline-first caching via Service Worker (`sw.js`)
* Native `node --test` testability on Node 20+ without installing Jest/Vitest/Playwright
* Easy public-domain remixing: anyone can open/edit HTML/CSS/JS directly

## Considered Options

* Pure HTML + CSS + ES Modules + Service Worker (zero runtime dependencies)
* React + Vite + TypeScript + Workbox
* SvelteKit static build

## Decision Outcome

Chosen option: "Pure HTML + CSS + ES Modules + Service Worker", because DayBoot's UI is focused and finite (8 planning stages + 5 companion tabs), so framework churn and bundler pipelines add cost without meaningful user benefit.

### Consequences

* Good, because `apps/mobile/` deploys directly to GitHub Pages with no `npm install` needed in production.
* Good, because every DOM insertion uses safe `textContent` / explicit HTML escaping (zero XSS risk from task titles or imported JSON).
* Bad, because contributors accustomed to JSX must use lightweight DOM builder helpers in `apps/mobile/src/ui.js`.

### Confirmation

- `apps/mobile` ships zero `node_modules` dependencies.
- `node --test apps/mobile/tests/*.test.mjs` passes in CI.
- Reversal trigger: if contributor PRs repeatedly stall on manual DOM wiring or UI complexity triples, reconsider a lightweight typed component layer.
