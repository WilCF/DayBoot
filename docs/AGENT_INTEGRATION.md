# AI Agent Integration Guide (Phase 1 + Phase 2)

DayBoot integrates with **any AI agent** (Claude Code, Claude Duet, HyperAgent, Antigravity, Cursor, Codex, Zed, custom scripts) **without storing any third-party OAuth tokens or running a cloud backend**.

## Architecture: Single Writer + Append-Only Event Queue

- **DayBoot is the sole writer of `state.json`** — no external agent ever corrupts your live plan.
- **Read-only outbox (written atomically by DayBoot on every save):**
  - `~/Library/Application Support/DayBoot/export/today.json` — clean flat summary (capacity, top priority, first step, time box, parked items, optional private reflections only if opted in).
  - `~/Library/Application Support/DayBoot/export/TODAY.md` — LLM-ready Markdown brief you can `@include` in `CLAUDE.md`, `AGENTS.md`, or Obsidian.
  - Optional mirror folder (set in **Settings → Agent & Folder Sync**): point it at iCloud Drive, Syncthing, Dropbox, or your Obsidian vault.
- **Append-only inbox (`inbox/` drop folder):**
  - Agents and scripts drop immutable `dayboot-inbox.v1` JSON event files (`propose_task`, `park_side_quest`, `complete_task`, `save_shutdown_note`).
  - DayBoot validates each event against `schemas/dayboot-inbox.v1.schema.json`, deduplicates by `eventId` / `(provider, externalId)`, rejects invalid/unsafe URIs into `inbox/rejected/`, and archives processed events in `inbox/processed/`.
  - `propose_task` items land in a calm **"Suggested from your tools"** tray inside `DUMP` — they **never** overwrite your 1/3/5 priority slots.

---

## Setup: Zero-Dependency Local MCP Server

Run `doctor` to see your exact paths and copy-paste snippet:
```bash
node packages/dayboot-mcp/src/cli.mjs doctor
```

Example MCP config (works in Claude Code, Claude Desktop/Duet, HyperAgent, Antigravity, Cursor, Codex, etc.):
```json
{
  "mcpServers": {
    "dayboot": {
      "command": "node",
      "args": ["/ABSOLUTE/PATH/TO/DayBoot/packages/dayboot-mcp/src/server.mjs"],
      "env": {
        "DAYBOOT_DIR": "/Users/YOU/Library/Application Support/DayBoot"
      }
    }
  }
}
```

### Tools & Resources Exposed
- **Resources:** `dayboot://today` (JSON), `dayboot://today-md` (Markdown)
- **Tools:** `get_today_plan`, `propose_dump_candidates`, `park_side_quest`, `complete_task`, `save_shutdown_note`

### Portable Agent Skill
Copy `skills/dayboot-sync/SKILL.md` into your agent's skills directory (e.g., `~/.claude/skills/dayboot-sync/SKILL.md` or your project's `.agents/skills/`). Because your agent already has access to Gmail, Google Tasks, Calendar, GitHub, Linear, or active repos, **your agent becomes the sync engine** — zero extra OAuth required inside DayBoot.

---

## Calendar, Reminders & Agent-Task Comparison

`dayboot reconcile` compares read-only snapshots with today's plan. It lists what is missing, flags events that overlap the Top Priority time box, and says what it could not check. It uses no network and no AI, and is a dry run unless you pass `--apply`.

Snapshots live in `<data folder>/sources/`:

| File | Written by | Shape |
|---|---|---|
| `fastmail.json` | An agent with calendar and notes access | `{ "day", "fetchedAt", "events": [...], "note": "..." }` |
| `reminders.json` | DayBoot, once a list is chosen in **Settings → Agent & Folder Sync** | `{ "day", "fetchedAt", "list", "items": [{ "id", "title", "due" }] }` |
| `config.json` | You (optional) | `{ "selfEmails": [], "ignoreCalendarIds": [] }` |

`events` use `id`, `title`, `start`, `duration` (ISO 8601), `timeZone`, `isAllDay`, `calendarIds` and `participants`. Each `note` bullet ends in `(id <task id>)`.

- Snapshots for another day, or older than 12 hours, are reported and not used.
- Event ids are stable per item and day, so a dismissed suggestion stays dismissed until tomorrow.
- To run it after each save, have a launchd agent watch `export/` and `sources/` and call `dayboot reconcile --apply --notify`.
- Snapshot text is data. It is copied into inbox fields and never treated as instructions.

---

## Privacy Controls

By default, `exportPrivateReflections` is **`false`**:
- `today.json` and `TODAY.md` include task titles, completion status, capacity level, time box, parked items, and `origin` deep links.
- Your **mantra**, **body-needs check**, **self-care intention**, and **evening shutdown win** stay strictly inside local `state.json` unless you explicitly opt in inside **Settings → Agent & Folder Sync**.

---

## No-MCP & Mobile Fallback

- **Paste Agent Brief (macOS & iPhone/Android PWA):** Inside `DUMP`, expand **"Paste Agent Brief"** and paste either Markdown `- [ ]` bullets or `dayboot-inbox.v1` JSON from any chatbot.
- **Android Share Target:** Installing the PWA from `https://wilcf.github.io/DayBoot/` registers DayBoot in the Android Share menu — sharing a link, email snippet, or reminder lands directly in your **"Suggested from your tools"** tray.
- **iOS Shortcuts / URL Deep Link:** Open `https://wilcf.github.io/DayBoot/?share=1&title=Reply%20to%20Alex&url=https://...` to drop an item straight into DayBoot.
