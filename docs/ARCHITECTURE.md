# Architecture

This document describes how Trellis is built. Rationale for the big choices lives in the [decision records](decisions/).

## Overview

```
┌──────────────────────────── App target "Trellis" ────────────────────────────┐
│ App/            TrellisApp (@main), AppDelegate, AppDependencies (bootstrap)  │
│ App/MenuBar/    popover root, launch-failure view                             │
│ Presentation/   Views, Components, ViewModels (TaskStore, UndoHistory),       │
│                 DesignSystem                                                  │
└───────────────────────────────┬──────────────────────────────────────────────┘
                                │ depends on
┌───────────────── Local package "TrellisCore" (Packages/TrellisCore) ──────────┐
│ TrellisDomain       value-type models, TaskTree rules, CategoryCatalog,       │
│                     queries, repair, change sets, repository protocols        │
│                     (imports Foundation only)                                 │
│ TrellisPersistence  SwiftData schema, migration plan, container factory,      │
│                     SwiftDataStore (implements the repository protocols)      │
└──────────────────────────────────────────────────────────────────────────────┘
```

The package boundary is enforced by the compiler: `TrellisDomain` cannot import SwiftUI or SwiftData. The brief's suggested `Domain/`, `Infrastructure/`, `Tests/UnitTests` and `Tests/IntegrationTests` map onto `TrellisDomain`, `TrellisPersistence`, `TrellisDomainTests` (unit) and `TrellisPersistenceTests` (integration). A separate use-case layer is intentionally omitted: `TaskTree` operations plus the store cover it without extra indirection.

## Application lifecycle and menu bar

- `LSUIElement = YES` in `Info.plist`: no Dock icon, not in Cmd+Tab.
- The popover hosts the SwiftUI root view (~360 pt wide).
- The task list inside it is an AppKit `NSTableView` with AppKit rows (`Presentation/Views/Outline/`), wrapped by the SwiftUI `TaskListView`, which keeps keyboard focus and key handling — see [ADR 0011](decisions/0011-appkit-task-list.md). Rows being typed (rename, draft, notes, `#tag` suggestions) stay SwiftUI in hosting views inside the table.
- Settings is a SwiftUI `Settings` scene; opening it explicitly activates the app so the window comes to the front from an accessory app.
- **Mechanism:** `MenuBarController` owns an AppKit `NSStatusItem` and a transient `NSPopover` hosting `MenuBarContent` — see [ADR 0010](decisions/0010-appkit-status-item.md) (it replaced `MenuBarExtra`, [ADR 0005](decisions/0005-menu-bar-lifecycle.md), so the popover can be opened from code). `TrellisApp` has only the `Settings` scene and creates the controller once the app has finished launching.

## Layer responsibilities

| Layer | Owns | Must not |
|---|---|---|
| Domain (`TrellisDomain`) | All task and category rules: hierarchy limits, cycles, ordering, completion, progress, visibility, filtering, sorting, search, repair, change sets | Import SwiftUI/SwiftData; perform I/O |
| Persistence (`TrellisPersistence`) | Mapping domain values to SwiftData records, transactions, schema versions | Contain business rules; be referenced from views |
| Store (`TaskStore`) | Current state, mutation pipeline, undo/redo, seeding, error surfacing | Re-implement domain rules |
| Views | Layout, input, focus, animation | Contain business logic; call repositories |

## Data flow

1. A view calls a store intent, for example `store.mutateTasks { tree, now in try tree.indent(id, now: now) }`.
2. The store runs the edit on copies of `TaskTree` / `CategoryCatalog`. A thrown domain error becomes `lastError`; nothing changes.
3. On success the store records the previous snapshot for undo, publishes the new state immediately (views update), and computes a `TaskChangeSet` / `CategoryChangeSet` between old and new state.
4. Change sets are written through the repository protocols. Writes are serialized; each change set is one SwiftData transaction (`save()` once).
5. **If a write fails**, the store re-fetches everything from the repository and rebuilds its state from it. The repository is the source of truth, so this is correct even when later edits were already applied in memory. The error is shown and undo/redo history is cleared. (This refines the design spec's "roll back to the previous tree", which would be wrong once later edits exist.)

## Dependency injection

`AppBootstrap.make(storeURL:defaults:)` is the composition root. It builds the `ModelContainer`, the `SwiftDataStore` repository, and the `TaskStore`, then passes the store and the list model to views as initializer parameters. There are no singletons. Tests construct `TaskStore` with an in-memory repository and an isolated `UserDefaults` suite.

## Persistence

- SwiftData, store file `~/Library/Application Support/Trellis/Trellis.store`.
- Records mirror the domain structs field for field. **No SwiftData relationships**: parent and category links are UUID fields, and the domain enforces integrity.
- Repositories expose `fetch…()` and `apply(changeSet)`; deleting a category and clearing its task assignments happens in a single transaction.
- Schema is versioned from day one (`TrellisSchemaV1`, current `TrellisSchemaV2`, `TrellisMigrationPlan`). Details: [DATA_MODEL.md](DATA_MODEL.md).
- At launch, `TaskTree.repaired` checks invariants and fixes violations without dropping records; fixes are persisted.

## Reminders

`ReminderScheduler` (app target, `@MainActor`) owns local notifications. It never schedules incrementally: after any
change to tasks (observed on `TaskStore`) or reminder settings (`UserDefaults`), on launch, wake, day, clock and time zone
changes (debounced 0.5 s) it computes `ReminderPlan.requests` (pure, in `TrellisDomain`) and diffs that against the
pending `due.<taskID>.<minutes>` requests through `NotificationCenterClient` (real: `UNUserNotificationCenter`; tests: a
fake). Snoozes (`snooze.<taskID>`) are kept while their task is active with the same date. Notification actions reach it
through `AppDelegate` (the `UNUserNotificationCenterDelegate`), which queues them until the scheduler exists; the
scheduler queues them again until the store has loaded. Opening the popover from a notification calls
`MenuBarController.open()`. The unit test host never creates the scheduler,
because it shares the app's bundle id and would replace the user's real pending reminders.

`DayClock` publishes "now" for day-relative UI (the menu bar count) and refreshes on the same system notifications.

## Import and export

Pure domain code does the formats: `BackupCodec` (encode, decode with format/version checks, `contents(of:)` with repair), `BackupMerge.adding` (new ids, category merge by name), `MarkdownExporter`, `CSVExporter`. `TaskStore.replaceAll` and `addImported` apply an import as one undo step through `CategoryRepository.apply(categories:tasks:)`, one transaction that undo and redo also use. `DataTransferModel` (app) runs panels and alerts through the `FileDialogs` protocol (`SystemFileDialogs` in the app, a fake in tests) and writes the automatic pre-import backup before a replace. See [ADR 0008](decisions/0008-import-export.md).

## Localization

One String Catalog, `Trellis/Resources/Localizable.xcstrings`, in the app target holds every user-visible string in English and 18 languages (BC-I18N-1). `TrellisDomain` has no resources and no translations: the app passes text in its own language through small values — `DefaultCategoryNames` (first-launch seeding), `MarkdownLabels` (export heading and marks) and `BackupFallbacks` (names for empty titles at import) — built by `AppLanguage`, which also gives the interface language's locale (`Bundle.main.preferredLocalizations.first`, honouring a per-app language) for export dates. `scripts/sync-strings.sh` fills the catalog from the build's `.stringsdata` and deletes unused strings; CI fails if that changes the committed catalog. `LocalizationCatalogTests` checks every key has all languages, matching placeholders and the plural forms each language needs. `scripts/catalog_tool.py` exports strings for translators and merges drafts back as `needs_review`. The test scheme is pinned to English. Contributor guide: [docs/TRANSLATING.md](TRANSLATING.md).

## Memory

SwiftUI keeps a closed window's views, and the images and caches they loaded, alive. The Settings scene's content is wrapped in `ReleasedWhenClosed`, which swaps it for an empty placeholder when the window closes (`NSWindow.willCloseNotification`) and builds it again when the window becomes key or visible. Typed category names are still saved: their `onDisappear` commit runs when the content goes. The popover keeps its views so it reopens instantly with its scroll position (FR-APP-5). `Info.plist` sets `LSEnvironment` → `MallocSpaceEfficient=1`, so libmalloc returns freed pages to macOS straight away; it's an undocumented libmalloc switch, harmless if a future macOS ignores it. `malloc_zone_pressure_relief` was measured and returns nothing on current macOS, so it isn't used. Measured on the release build (2026-12-06): launch 19 → 14 MB; popover opened and closed 31–34 → 26 MB.

## Security boundaries

Trellis is local-only: no network code, no accounts, no telemetry. Data at rest is protected by the macOS user account and FileVault. Logs never contain user content. See [SECURITY.md](SECURITY.md).

## Error handling

- Domain errors are typed (`TaskTreeError`). The UI prevents most of them up front (disabled actions, rejected drop targets); any that reach the store become a short inline message.
- Persistence errors trigger the reload described above and a non-blocking banner, and are logged with `os.Logger` (subsystem `app.trellis`) without user content.
- A store that cannot be opened at launch produces a failure state in the popover; the file is never touched.

## Concurrency

Swift 6 language mode with complete strict concurrency. Domain types are `Sendable` values. `TaskStore` is `@MainActor`. `SwiftDataStore` is a `@ModelActor` actor, so SwiftData work happens off the main thread.
