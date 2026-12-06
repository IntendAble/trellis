# Roadmap

## MVP (v0.1.0)

| Milestone | Content |
|---|---|
| M0 | **Done.** Documentation: requirements, architecture, data model, behavior contracts, UI design system, security, testing, decisions, contributor files |
| M1 | **Done.** Foundation: Xcode project, package, menu bar lifecycle (ADR 0005), persistence container, dependency injection, CI |
| M2 | **Done.** Domain rules (`TaskTree`), test-driven |
| M3 | **Done.** Persistence repositories, schema V1, store with undo and recovery |
| M4 | Core UI: list, create/edit, hierarchy, expand/collapse, completion, progress, delete with undo, drag and drop, keyboard — **done** |
| M5 | Categories and priority — **done** |
| M6 | Due dates, local reminders, menu bar due count — **done** ([design](superpowers/specs/2026-12-03-due-dates-reminders-design.md), [ADR 0007](decisions/0007-local-reminders.md)) |
| M7 | Pinning and hiding — **done** |
| M8 | Search, filtering, sorting (incl. "Due date" sort and "Due" filter; refuse priority/category changes on context-only rows — BC-PRI-1, BC-CAT-3) — **done** |
| M9 | Settings: appearance, completed tasks, launch at login, default sort, shortcuts, about — **done** |
| M10 | UI polish, dark mode, animation, empty states, accessibility — **done** |
| M11 | Final quality pass, documentation check, v0.1.0 tag (source-only release) |

## 0.2

| Milestone | Scope |
|---|---|
| M12 | Backup, Markdown and CSV export, backup import (replace or add) — **done** ([design](superpowers/specs/2026-12-06-import-export-design.md), [ADR 0008](decisions/0008-import-export.md)) |

## Future possibilities

These are ideas, not commitments, in no particular order. None are being built.

- Protected tasks with encryption and device-owner authentication ([ADR 0006](decisions/0006-protected-tasks-deferred.md))
- iCloud / CloudKit synchronization
- Importing from other apps (Things, Reminders, Todoist…)
- Downloadable signed (and possibly notarized) builds
- Widgets
- Translations
- More customization (themes, row density)
- Additional macOS integrations (Shortcuts actions, a global hotkey)

## Explicitly not planned

Accounts, a backend or remote APIs, payments or subscriptions, team collaboration, AI-powered task management.
