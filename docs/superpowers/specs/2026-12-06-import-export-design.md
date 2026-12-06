# Import and export — design

Status: proposed 2026-12-06, awaiting approval. Scope change: import/export was out of MVP scope (CLAUDE.md); the user asked for it on 2026-12-06. Recorded in ADR 0008 when built.

## Why

1. **Backup and moving Macs.** A full copy of every task and category in a file that Trellis reads back exactly.
2. **Using tasks elsewhere.** Markdown and CSV exports for documents and spreadsheets.

Importing from other apps (Things, Reminders, Todoist…) is a later step; the backup format is the only import for now.

## Goals, non-goals, anti-goals

- Goals: lossless backup round trip; readable Markdown/CSV; import that never loses data silently; one undo step per import.
- Non-goals: sync, automatic scheduled backups, settings in the backup, importing Markdown/CSV or other apps' files.
- Anti-goals: an import that deletes or overwrites tasks without the user confirming and without a copy of what was there; any network access; a format that can't be read back by a later Trellis.

## Approaches considered

- Import behaviour: **A** replace everything, **B** add next to current tasks, **C** ask each time. **User chose C.**
- Backup format: JSON (chosen: readable, versionable, Foundation `Codable`) vs a copy of the SwiftData store file (rejected: tied to the schema and SQLite internals, can't be validated or merged).

## Formats

### Backup (`.trellis-backup.json`, UTF-8 JSON)

```json
{
  "format": "app.trellis.backup",
  "formatVersion": 1,
  "appVersion": "0.2.0",
  "exportedAt": "2026-12-06T10:00:00Z",
  "categories": [ { "id", "name", "symbolName", "color", "sortIndex", "createdAt", "updatedAt" } ],
  "tasks": [ { "id", "parentID", "title", "notes", "sortIndex", "isCompleted", "completedAt",
               "priority", "categoryID", "pinnedAt", "hiddenAt",
               "due": { "day": "2026-12-05" } | { "at": "2026-12-05T17:00:00Z" } | null,
               "createdAt", "updatedAt" } ]
}
```

Every field of `TaskItem` and `Category`, ISO 8601 dates, enums as their raw values. Hidden and completed tasks included. Settings were added later (2026-12-06, optional `settings` object; see ADR 0008 amendment).

### Markdown (`.md`)

One section per root list, nested bullets two spaces per level, GitHub task checkboxes:

```markdown
# Trellis — 6 Dec 2026

- [ ] Launch website  ‼ · Work · due 8 Dec 17:00
  - [x] Write copy
  - [ ] Pick photos · due tomorrow
    > Ask Dana about the hero image.
```

Attributes after the title, separated by " · ": priority mark (↓ − ! ‼), category name, "due ‹date›", "pinned", "hidden". Notes as a quote block under the task. Dates are absolute (no "tomorrow") in the file. All tasks in custom order, ignoring the popover's filters, search and sort.

### CSV (`.csv`, RFC 4180, UTF-8 with header)

`Title,Path,Level,Completed,Completed at,Priority,Category,Due,Notes,Pinned,Hidden,Created,Updated` — one row per task in tree (custom) order; Path is the ancestors' titles joined with " › "; dates ISO 8601 (`Due` is `2026-12-05` or `2026-12-05T17:00:00Z`).

## Import (backup only)

1. Choose a file (open panel). Trellis reads and validates it: right `format`, a `formatVersion` it knows, decodable, unique ids. Then it runs the normal repair rules (BC-STORE-4) on the imported tasks. An invalid file changes nothing: "This file isn't a Trellis backup Trellis can read." (or "…was made by a newer Trellis. Update Trellis to import it.").
2. A dialog shows what's in it ("312 tasks and 6 categories, exported 6 Dec 2026") and asks:
   - **Replace my tasks** — everything currently in Trellis is replaced by the backup. Before anything changes, Trellis saves an automatic backup of the current data to `~/Library/Application Support/Trellis/Backups/Before import ‹date time›.trellis-backup.json` (never deleted automatically) and says where.
   - **Add to my tasks** — imported tasks are added after the current root tasks, keeping their hierarchy, completion, priority, notes, dates, pin and hide state. Every imported task and category gets a new id. An imported category whose name matches an existing one (ignoring case) is merged into it; others are added at the end. If the backup's task ids are already in Trellis (the same backup imported before), the dialog warns: "Some of these tasks are already in Trellis. Adding makes copies."
   - **Cancel.**
3. Either choice is one change: one write transaction for tasks and categories, one undo step (⌘Z restores the previous state). Reminders and the menu bar count follow automatically.
4. Refused while data is loading or recovering (BC-STORE-3).

## Export

Save panel with a default name (`Trellis ‹yyyy-MM-dd›.trellis-backup.json`, `.md`, `.csv`). Writes atomically; a write error shows "Couldn't save the export. ‹reason›". Export never changes task data.

## Where

- Settings → new **Data** tab: "Back up…", "Export as Markdown…", "Export as CSV…", "Import backup…", plus a line saying where automatic pre-import backups are kept and a "Show in Finder" button.
- Popover gear menu: "Export ▸" (Backup…, Markdown…, CSV…) and "Import backup…".

## Architecture

- `TrellisDomain/Services/Backup.swift`: `Codable` backup document, `BackupCodec.encode(tree:catalog:appVersion:now:)` / `decode(_:) throws -> BackupDocument`, `BackupMerge.adding(_:to:)` (new ids, category merge, append). Pure, Foundation only.
- `TrellisDomain/Services/Exporters.swift`: `MarkdownExporter`, `CSVExporter` (pure, injected `calendar`/`now`).
- `TaskStore.replaceAll(tree:catalog:)` and `TaskStore.add(…)` as single undoable changes; the repositories gain one transaction that writes both tasks and categories (`apply(categories:tasks:)`).
- App: `DataTransferModel` (panels behind a protocol for tests), `DataSettingsView`, gear-menu items.
- No schema change.

## Security and privacy

Files go only where the user chooses (and the automatic pre-import backup folder). No network. Exports are plain text and not encrypted; the Data tab says so in one line. Logs record counts only.

## Left to the builder

Exact dialog layout; Markdown date wording; how many automatic backups to keep (default: keep all).
