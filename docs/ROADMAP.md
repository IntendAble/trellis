# Roadmap

## MVP (v0.1.0)

| Milestone | Content |
|---|---|
| M0 | **Done.** Documentation: requirements, architecture, data model, behavior contracts, UI design system, security, testing, decisions, contributor files |
| M1 | **Done.** Foundation: Xcode project, package, menu bar lifecycle (ADR 0005), persistence container, dependency injection, CI |
| M2 | **Done.** Domain rules (`TaskTree`), test-driven |
| M3 | **Done.** Persistence repositories, schema V1, store with undo and recovery |
| M4 | Core UI: list, create/edit, hierarchy, expand/collapse, completion, progress, delete with undo, drag and drop, keyboard — **done** |
| M5 | Categories and priority |
| M6 | Pinning and hiding |
| M7 | Search, filtering, sorting |
| M8 | Settings: appearance, completed tasks, launch at login, default sort, shortcuts, about |
| M9 | UI polish, dark mode, animation, empty states, accessibility |
| M10 | Final quality pass, documentation check, v0.1.0 tag (source-only release) |

## Future possibilities

These are ideas, not commitments, in no particular order. None are being built.

- Protected tasks with encryption and device-owner authentication ([ADR 0006](decisions/0006-protected-tasks-deferred.md))
- iCloud / CloudKit synchronization
- Import and export
- Downloadable signed (and possibly notarized) builds
- Reminders and notifications
- Widgets
- Translations
- More customization (themes, row density)
- Additional macOS integrations (Shortcuts actions, a global hotkey)

## Explicitly not planned

Accounts, a backend or remote APIs, payments or subscriptions, team collaboration, AI-powered task management.
