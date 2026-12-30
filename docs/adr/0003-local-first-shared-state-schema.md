---
status: "accepted"
date: 2026-12-30
decision-makers: "WilCF (project owner)"
consulted: "system-design + security-and-hardening 2026-12-30"
informed: "Public contributors"
---

# Use a local-first versioned JSON schema shared between macOS and mobile/web

## Context and Problem Statement

DayBoot users need privacy (task lists and mental-health capacity check-ins are deeply personal) and portability between their Mac and phone without maintaining servers, logins, or cloud databases.

## Decision Drivers

* Zero telemetry, zero accounts, zero cloud cost
* Clean backup/restore across macOS (`state.json`) and iPhone/Android PWA (`localStorage` + JSON download/upload)
* Explicit trust-boundary validation on imported JSON files

## Considered Options

* Versioned local-first JSON (`schemas/dayboot-state.v1.schema.json`) with validated import/export
* Hosted sync backend (Supabase / Firebase) — rejected: introduces auth, privacy liability, ongoing spend, and server ops
* Incompatible per-platform storage formats — rejected: breaks Mac ↔ phone portability

## Decision Outcome

Chosen option: "Versioned local-first JSON (`schemas/dayboot-state.v1.schema.json`)", because a single human-readable file keeps user data 100% sovereign while making cross-device export/import trivial and auditable.

### Consequences

* Good, because there is zero server outage surface and zero PII ever leaves the user's device.
* Good, because users can place exported JSON in iCloud Drive / Syncthing / Dropbox voluntarily if they want sync.
* Bad, because automatic real-time sync between Mac and phone is out of scope for v1.
* Bad, because mobile Safari `localStorage` has a practical ~5 MB cap; mitigated by showing a storage usage indicator and backup nudge above 2 MB.

### Confirmation

- Both Swift (`DayBootStore`) and JS (`store.js`) validate imported state shapes at the boundary before overwriting existing plans.
- Automated tests verify export → import round-trips and malformed-payload rejection.
