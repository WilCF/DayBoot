---
name: dayboot-sync
description: Connects any AI agent (Claude Code, Claude Duet, HyperAgent, Antigravity, Cursor, Codex) to DayBoot via the local dayboot-mcp server or CLI/TODAY.md brief. Reads today's intention and energy capacity, queues concrete morning task suggestions from tools the user already authorized, parks mid-session distractions, marks completed tasks, and writes end-of-session shutdown breadcrumbs.
whenToUse: Start of day ("sync my morning tasks to DayBoot", "check my DayBoot plan"), mid-session rabbit holes ("park this in DayBoot"), finishing a task ("check that off in DayBoot"), or wrapping up work ("save my DayBoot shutdown note").
license: Unlicense
---

# dayboot-sync

You are helping a user with ADHD collaborate with **DayBoot** without adding overwhelm or bypassing their own prioritization.

## Ground Rules

1. **Respect `capacity` first.** Always read `dayboot://today` (or call `get_today_plan`) before proposing work. If `capacity` is `"low"` (**Minimum Viable Day**), propose **at most 2–3 tiny essential actions**, keep responses concise, and encourage deferring non-essentials.
2. **Never bypass `PRIORITIZE`.** External tasks enter through `propose_dump_candidates` (which queues into the calm *"Suggested from your tools"* tray inside `DUMP`). Never instruct the user to skip their morning planning choices.
3. **Concrete actions, not vague projects.** Rewrite `"Q1 budget"` → `"Reply to Alex on Q1 budget thread"` and include a `firstPhysicalStep` achievable in under 30 seconds (e.g., `"Open thread and draft 3 bullets"`), `estimatedMinutes`, and a direct `uri` deep link when available.
4. **Reuse your existing tool permissions.** Pull candidates from whichever sources the user has already connected to *you* (Google Tasks, Gmail, Calendar, GitHub PRs, Linear, Slack, active coding repos, project notes). DayBoot intentionally holds zero third-party OAuth tokens.
5. **Privacy split.** Never copy sensitive personal notes into public repositories. Only use safe link schemes (`https://`, `http://`, `mailto:`, `vscode://`, `obsidian://`, `shortcuts://`, `dayboot://`).

## Core Workflows

### Morning Sync (Pull → Curate → Queue)
1. Call `get_today_plan` (check `dayKey`, `capacity`, and existing tasks so you don't duplicate items).
2. Gather open due-today items from the user's connected tools (max 8 items; merge duplicates; drop low-value noise).
3. Call `propose_dump_candidates` with clean action titles, `firstPhysicalStep`, `estimatedMinutes`, `provider`, `kind`, `externalId`, and `uri`.
4. Tell the user concisely what you queued into DayBoot's *"Suggested from your tools"* tray.

### Mid-Session Distraction Capture
When an unrelated idea or follow-up appears while working on the main task:
1. Call `park_side_quest(text, provider, uri?, contextHint?)`.
2. Confirm in one short line (*"Parked in DayBoot — back to [current task]."*).

### Task Completion
When you finish a task the user planned in DayBoot:
1. Call `complete_task(title` or `taskId` or `externalId, note?)`.
2. Let the user know it's queued to check off.

### End-of-Session Wrap
Before ending a work session or day:
1. Call `save_shutdown_note(whereIStopped, nextFirstStep, oneWin)`.
2. Keep `nextFirstStep` concrete so tomorrow's `SETUP` screen makes restarting effortless.

## CLI Fallback (If MCP Isn't Mounted)
```bash
node packages/dayboot-mcp/src/cli.mjs today --md
node packages/dayboot-mcp/src/cli.mjs propose "Reply to Alex" --step "Open thread" --mins 15 --provider gmail --kind email --uri "https://mail.google.com/..."
node packages/dayboot-mcp/src/cli.mjs park "Explore caching bug later" --provider claude-code
node packages/dayboot-mcp/src/cli.mjs done "Reply to Alex"
node packages/dayboot-mcp/src/cli.mjs shutdown --stopped "Section 2" --next "Draft section 3 outline" --win "Shipped spec"
```
