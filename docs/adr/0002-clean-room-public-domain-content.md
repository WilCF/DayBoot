---
status: "accepted"
date: 2026-12-30
decision-makers: "WilCF (project owner, explicitly requested The Unlicense)"
consulted: "security-and-hardening + brainstorming-to-spec license audit 2026-12-30"
informed: "Public contributors"
---

# Rewrite all coaching copy clean-room for public-domain (The Unlicense) release

## Context and Problem Statement

The repository owner requested publishing DayBoot under **The Unlicense** (public domain). During pre-publish audit, the early local prototype contained text closely paraphrased from a copyrighted third-party PDF (*The Therapist's ADHD Field Guide*, Jen Hyatt, LMFT) and referenced a third-party trademark (*Wall of Awful®*, Brendan Mahan). Dedicating third-party copyrighted wording to the public domain is legally invalid and unfair to the original author.

## Decision Drivers

* Valid, unencumbered public-domain dedication under The Unlicense
* Respect for neurodivergent clinicians and authors who created helpful frameworks
* Preserve all helpful practical *concepts* while shipping 100% original prose

## Considered Options

* Clean-room rewrite of all coaching card copy + `docs/ATTRIBUTIONS.md` credit & reading links
* Bundle original quotes/PDF under a mixed license (rejected: violates The Unlicense goal and redistribution rights)
* Remove all coaching cards entirely (rejected: diminishes usefulness of the app)

## Decision Outcome

Chosen option: "Clean-room rewrite of all coaching card copy + `docs/ATTRIBUTIONS.md`", because ideas/workflows are not copyrighted whereas expressive phrasing is; rewriting every card independently keeps DayBoot genuinely public domain while pointing readers directly to the original author's site.

### Consequences

* Good, because downstream users can legally copy, fork, sell, or remix DayBoot without license contamination.
* Good, because original clinicians retain full ownership and receive respectful attribution links.
* Bad, because contributors must avoid pasting verbatim quotes from external books/PDFs in PRs (noted in `CONTRIBUTING.md`).

### Confirmation

- `.gitignore` excludes `*.pdf` and `*.xlsx`.
- `docs/ATTRIBUTIONS.md` lists external inspirations and license boundaries.
- Repository grep checks confirm no PDF/XLSX binaries or verbatim copied blocks enter git history.
