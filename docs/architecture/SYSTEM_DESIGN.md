# System Design: DayBoot

```
ENTRY: forward-design
MODE: normal

SYSTEM BOUNDARY
  purpose:  Reduce morning executive-function friction by presenting one calm, local-first daily planning gate before general computer/phone use, then offering lightweight focus & recovery supports during the day.
  actors:   Primary user (ADHD / neurodivergent-friendly workflow), macOS WindowServer/LaunchAgent, iOS/Android browser & Shortcuts/Routines automation, GitHub Actions CI + GitHub Pages static host.
  boundary: inside (mutable): DayBootCore (Swift), DayBoot macOS app, DayBoot PWA (JS/HTML/CSS/SW), design token generator, JSON v1 schema, local state file, CI/Pages workflows.
            outside (given): macOS ScreenTime/TCC APIs, Apple FamilyControls entitlement program, Android DeviceAdmin OS policy, user's external Calendar app, third-party websites linked for reading.
            explicitly excluded: any cloud backend, user accounts, telemetry, remote sync server, or background analytics pipeline.
  flows:    in: user inputs (ritual breaths, tasks, capacities, shutdown reflections), imported JSON backups, wall-clock/wake events.
            out: local state.json / localStorage writes, .ics calendar files, optional local body-check notifications, exported JSON backups, full-screen lock overlays.

STOCKS AND RATES
  open_tasks_today       | inflow: morning dump + carryover + promoted side quests (ASSUMED: 3–12 items/day; falsifier: users regularly dump >30 items/day) | outflow: completed + parked + dropped (ASSUMED: 3–12/day; falsifier: >20% growth week-over-week) | unbounded? y (if carryover auto-imports everything blindly)
  side_quest_parking_lot | inflow: stray ideas captured mid-day (ASSUMED: 1–5/day; falsifier: >15/day) | outflow: promoted to Today + deleted during review (ASSUMED: manual triage) | unbounded? y (requires gentle review cap)
  plan_history           | inflow: 1 DayPlan per logical day (MEASURED by schema constraint: <=1 per dayKey) | outflow: none (local JSON; ~2–4 KB/day ≈ 1 MB/year) | unbounded? n (practical bound <10 MB/decade)
  bypass_fatigue         | inflow: lock interruptions during urgent tasks or low-capacity crashes (ASSUMED; falsifier: zero emergency unlocks over 30 days) | outflow: Minimum Viable Day mode + configurable reset hour + relief (ASSUMED) | unbounded? n (guarded)

LOOPS
  L1 | R (reinforcing) | connects [clarity -> completion -> self-trust -> morning engagement] | delay: short (hours, ASSUMED; falsifier: users abandon after day 3 despite completing plans) | overshoot risk: n/a
  L2 | B (balancing)   | connects [wall_clock rollover -> blocker gate -> plan completed -> unlock] | delay: short (minutes, ASSUMED) | overshoot risk: hypothesis-only — if reset hour is midnight instead of 4 AM, late-night users trigger unwanted lockouts (fixed via resetHour default = 4)
  L3 | R (reinforcing) | connects [missed/overloaded tasks -> shame -> avoiding DayBoot -> uninstall/bypass] | delay: short-to-medium (days, ASSUMED; falsifier: retention unchanged with/without MVD mode) | overshoot risk: HIGH conceptual risk — prevented by Minimum Viable Day, non-punitive history, zero streak-reset shaming, and explicit Emergency Unlock
  L4 | B (balancing)   | connects [hyperfocus time -> body-check notification -> hydration/movement/quest check] | delay: medium (90 min default, user-configurable) | overshoot risk: hypothesis-only — too-frequent alerts cause alarm blindness, so default is 90m and user can turn off

SYMPTOM vs DRIVER
  symptom/target: People with ADHD open their computer/phone and drift into reactive tabs before setting intention, or abandon rigid productivity trackers under guilt.
  structural driver: Unstructured first-interaction environment + working-memory overload + all-or-nothing streak/guilt loops (L3).
  driver confidence: ASSUMED-grounded (no longitudinal telemetry collected by design — local-first privacy invariant).
  why suppressing symptom won't remove driver: Blocking apps alone without reducing activation energy (3-breath ritual, project-vs-task clarification, 1-3-5 slot cap, Minimum Viable Day, Emergency Unlock) turns the blocker into an adversary that users force-quit or uninstall.

ARCHETYPE
  skipped — no recurrence (forward design).

INTERVENTIONS (ranked, highest leverage first)
  tier1 | Shift goal from "maximize completed checkboxes" to "accessible intention + safe recovery" (Minimum Viable Day, compassionate history with zero red-X shame) | feasibility: high | blast radius: low | delayed-reversal risk: low
  tier2 | Single-source state schema & explicit information visibility (1/3/5 cap, vague-project hint, live timer, side-quest parking lot, Evening Shutdown feeding tomorrow's first step) | feasibility: high | blast radius: low | delayed-reversal risk: low
  tier3 | Balancing feedback loops (4 AM reset hour, optional 90m body check, explicit Emergency Unlock, Guided Step-by-Step toggle to avoid sheet overwhelm) | feasibility: high | blast radius: low | delayed-reversal risk: low
  tier4 | Split macOS native blocker + zero-dep cross-platform PWA sharing one JSON contract & single-source token manifest | feasibility: high | blast radius: medium | delayed-reversal risk: low (Type 2; plain files)
  tier5 | Parameter tuning (breath pacing seconds, default 45m time box, 4 AM reset hour, 90m check interval) | feasibility: high | blast radius: trivial | delayed-reversal risk: trivial
  leverage-inversion check: Tier 1-3 structural choices directly target L3 (shame/abandonment) and cognitive overload; tier-5 defaults remain configurable.
  escalation path: n/a

AGENTS (F10)
  no automated agents — n/a (pure client-side apps + deterministic CI scripts).

CHOSEN STRUCTURE
  Dual-surface local-first architecture:
  1. apps/macos/   — Native SwiftUI/AppKit kiosk blocker + menu bar companion (no network, 100% offline).
  2. apps/mobile/  — Zero-dependency installable PWA (iOS, Android, desktop browsers) served via GitHub Pages.
  3. design/       — Single-source token manifest + generator script emitting CSS, SCSS, Swift, and contrast proofs.
  4. schemas/      — Shared JSON Schema v1 for lossless cross-device backup/restore.

SECOND-ORDER CHAIN
  decision: Make the morning gate genuinely blocking on macOS with zero X button, while also shipping a mobile PWA.
  first-order: Users finish a structured 3-to-10 minute morning plan before drifting into feeds or email.
  order-2: effect [urgent mid-day crises or panicky restarts feel trapped] | responder [user] | likelihood [likely — close analogy to strict screen-time blockers] | timing [immediate] | feedback [amplify bypass/uninstall — L3]
  order-3: effect [user disables LaunchAgent permanently and loses daily support] | responder [user] | likelihood [possible — bare estimate, ASSUMED] | timing [lagged (days)] | feedback [amplify abandonment]
  incentives created/destroyed: Creates incentive to keep task dumps realistic (1-3-5 cap) and honest about energy (MVD mode). Removes shame-driven streak-chasing incentives.
  10x scale test: At 10x years of daily use (3,650 plans, ~10 MB JSON), localStorage on mobile Safari (typically 5 MB quota) COULD overflow if plans grow verbose -> guard: compact JSON + visible export/prune warning if >2 MB; macOS filesystem has no practical issue. At 10x repo contributors, hand-edited CSS/Swift tokens drift -> guard: CI runs `build-design-tokens.mjs --check` and rejects drift.
  pruned (decision-irrelevant): Multi-tenant server scaling, database sharding (no backend exists).

GUARDS
  L3 shame/lockout panic -> Triple-click lock icon + Cmd+Shift+Option+E Emergency Unlock + Minimum Viable Day (skips required important slot) + no red broken-streak counters | rests-on-ASSUMED-links: order-3
  Midnight surprise lock -> Configurable resetHour defaulting to 4:00 AM | rests-on-ASSUMED-links: L2 delay
  Unbounded carryover/side-quest growth -> Carryover is opt-in per chip (never auto-dumped blindly); Parking Lot shows open count badge | rests-on-ASSUMED-links: open_tasks_today
  Design token drift across Swift/CSS/SCSS -> CI runs single-source generator `--check` | rests-on-ASSUMED-links: none
  Safari localStorage 5 MB ceiling at multi-year scale -> Warn user + offer JSON backup export when storage exceeds 2 MB | rests-on-ASSUMED-links: none (browser quota fact)

HANDOFFS
  decision-records-to-write (-> writing-adrs):
    - 0001-dual-surface-macos-plus-pwa.md
    - 0002-clean-room-public-domain-content.md
    - 0003-local-first-shared-state-schema.md
    - 0004-zero-dependency-mobile-pwa.md
  technology sub-decisions (-> tech-stack-selection): mobile/cross-platform framework (scored in ADR-0001 & ADR-0004).
```
