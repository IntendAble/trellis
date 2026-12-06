# 0008. Import and export

- Status: Accepted
- Date: 2026-12-06

## Context

Import and export were listed as out of MVP scope. The product owner asked on 2026-12-06 for a way to back up tasks
(and move them to another Mac) and to get tasks into other apps and documents, and approved the design in
[docs/superpowers/specs/2026-12-06-import-export-design.md](../superpowers/specs/2026-12-06-import-export-design.md).
Importing from other apps is a later step.

## Decision

- **Backup** is a versioned UTF-8 JSON document (`app.trellis.backup`, format version 1) with every task and category
  field, written and read by pure domain code (`BackupCodec`). A copy of the SwiftData store file was rejected: it is
  tied to the schema and SQLite internals, can't be validated before use, and can't be merged.
- **Export** also offers Markdown (an outline with checkboxes) and CSV (one row per task). Neither is imported.
- **Import** asks each time: *Replace my tasks* (after saving the current data to
  `~/Library/Application Support/Trellis/Backups/`, never removed automatically) or *Add to my tasks* (new ids;
  categories merged by name). Either is one transaction and one undo step, refused unless the data has loaded.
- Files are written only where the user chooses, plus the automatic backups folder. No network. Exports aren't
  encrypted, and the Data tab says so.

## Consequences

- A newer backup format must keep `format`/`formatVersion` at the top level so older versions can refuse it clearly.
- The repositories gain one combined category-and-task transaction, which undo and redo now use too.
- Settings has a Data tab; the popover's gear menu has Export and Import items.
- Amended 2026-12-06 (user request): backups also carry the General and Notifications settings in an optional `settings` object (format version unchanged). Import restores them only when the user ticks "Also restore settings from this backup"; keys are allow-listed and values validated. Open at login, notification permission and UI state are left out.
