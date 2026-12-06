# Data model

## Domain entities

### TaskItem

| Field | Type | Default | Constraint |
|---|---|---|---|
| `id` | `UUID` | new | stable, unique |
| `parentID` | `UUID?` | `nil` | `nil` = root; otherwise an existing task; no cycles; depth ≤ 4 |
| `title` | `String` | — | normalized: whitespace runs → one space, trimmed, non-empty |
| `notes` | `String` | `""` | free text |
| `isCompleted` | `Bool` | `false` | independent of parent and children |
| `completedAt` | `Date?` | `nil` | set when completed, cleared when reopened |
| `priority` | `TaskPriority` | `.none` | `none, low, medium, high, urgent` (raw 0–4) |
| `categoryID` | `UUID?` | `nil` | existing category or `nil`; setting it on a task also sets it on every descendant; a new subtask copies its parent's value at creation |
| `sortIndex` | `Int` | position | contiguous `0..<n` among siblings |
| `pinnedAt` | `Date?` | `nil` | non-nil = pinned; orders the pinned section |
| `hiddenAt` | `Date?` | `nil` | non-nil = hidden by itself (not via an ancestor) |
| `due` | `DueDate?` | `nil` | `.day(year:month:day:)` (a Gregorian calendar day, independent of time zone and of the user's chosen calendar) or `.moment(Date)` (an instant); never inherited; kept when completed |
| `createdAt` | `Date` | now | immutable |
| `updatedAt` | `Date` | now | bumped by every change to this task |

### Category

| Field | Type | Constraint |
|---|---|---|
| `id` | `UUID` | stable, unique |
| `name` | `String` | normalized like titles; unique case-insensitively |
| `symbolName` | `String` | SF Symbol name from a curated list |
| `color` | `CategoryColor` | named token: gray, red, orange, yellow, green, mint, teal, blue, indigo, purple, pink, brown |
| `sortIndex` | `Int` | contiguous `0..<n` |
| `createdAt`, `updatedAt` | `Date` | as for tasks |

Derived, never stored: depth, progress, effective hidden state, breadcrumbs.

## Relationships

- Hierarchy: `TaskItem.parentID → TaskItem.id`.
- Category: `TaskItem.categoryID → Category.id`.
- Both are plain UUID fields. SwiftData relationships are deliberately not used ([ADR 0003](decisions/0003-task-hierarchy.md)).

## Invariants (enforced by `TaskTree`)

1. `parentID` refers to an existing task or is `nil`.
2. No cycles; a task is never its own ancestor.
3. Depth ≤ 4 (root = 1). A move is rejected when `depth(new parent) + subtreeHeight(task) > 4`.
4. Siblings' `sortIndex` is contiguous `0…n-1`, renumbered after every structural change.
5. `categoryID` refers to an existing category or is `nil`.

## Load-time repair

On launch the store passes fetched records through `TaskTree.repaired(_:validCategoryIDs:)`. It never deletes a record:

| Violation | Fix |
|---|---|
| Duplicate id | keep the record with the latest `updatedAt` |
| Missing parent | task becomes a root, appended at the end |
| Cycle | the task in the cycle with the earliest `createdAt` becomes a root |
| Depth > 4 | task re-parented to its level-3 ancestor (lands at level 4); deeper descendants likewise |
| Dangling `categoryID` | set to `nil` |
| `sortIndex` gaps or duplicates | renumbered by (`sortIndex`, `createdAt`) |

Repairs are persisted; the log records counts only.

Due fields are repaired when a record is read (`TaskRecord.due`): if both `dueDay` and `dueAt` are set, `dueAt` wins; an unparsable `dueDay` reads as no date. The store logs the count of such records. When it reads them, `SwiftDataStore` also writes the repaired fields back (one save; the record is never removed), so the repair happens once.

## SwiftData schema (V2)

`TrellisSchemaV2: VersionedSchema`, version 2.0.0. `TrellisSchemaV1` (1.0.0) is the same without `dueDay`/`dueAt`; `TrellisMigrationPlan` migrates V1 → V2 with a lightweight stage (both new fields start `nil`). `TaskRecord`/`CategoryRecord` name the V2 types.

### TaskRecord

| Property | Storage |
|---|---|
| `id` | `UUID`, `@Attribute(.unique)` |
| `parentID` | `UUID?` |
| `title`, `notes` | `String` |
| `isCompleted` | `Bool` |
| `completedAt`, `pinnedAt`, `hiddenAt` | `Date?` |
| `priorityRaw` | `Int` (unknown values read as `.none`) |
| `categoryID` | `UUID?` |
| `sortIndex` | `Int` |
| `dueDay` | `String?`, `"yyyy-MM-dd"` for a date-only due date (V2) |
| `dueAt` | `Date?`, the instant for a due date with a time (V2); at most one of the two is set |
| `createdAt`, `updatedAt` | `Date` |

### CategoryRecord

| Property | Storage |
|---|---|
| `id` | `UUID`, `@Attribute(.unique)` |
| `name`, `symbolName` | `String` |
| `colorRaw` | `String` (unknown values read as `.gray`) |
| `sortIndex` | `Int` |
| `createdAt`, `updatedAt` | `Date` |

### Repository interface

```swift
protocol TaskRepository: Sendable {
    func fetchTasks() async throws -> [TaskItem]
    func apply(_ changes: TaskChangeSet) async throws          // one transaction
}
protocol CategoryRepository: Sendable {
    func fetchCategories() async throws -> [Category]
    func apply(_ changes: CategoryChangeSet) async throws
    func deleteCategory(_ id: UUID, updatingTasks: [TaskItem]) async throws  // one transaction
}
```

A change set holds upserts and deletions computed by diffing two states, so every user action is one save. (The design spec sketched separate `upsert`/`delete` calls; change sets refine that to guarantee one transaction per action.)

## Backup format (ADR 0008)

UTF-8 JSON, keys sorted: `format` = `"app.trellis.backup"`, `formatVersion` = `1`, `appVersion`, `exportedAt`, `categories` (`id`, `name`, `symbolName`, `color` raw value, `sortIndex`, `createdAt`, `updatedAt`) and `tasks` (`id`, `parentID`, `title`, `notes`, `sortIndex`, `isCompleted`, `completedAt`, `priority` 0–4, `categoryID`, `pinnedAt`, `hiddenAt`, `due` = `{"day":"yyyy-MM-dd"}` | `{"at": ISO 8601}` | null, `createdAt`, `updatedAt`) and, optionally, `settings`: an object of setting key → JSON boolean, integer, string or integer list, using the `UserDefaults` keys in `SettingsKeys` (`appearance`, `completedTasksDisplay`, `defaultSort`, `categoryIndicator`, `menuBarCount`, `remindersEnabled`, `reminderOffsets` (three minute offsets, −1 = none), `reminderDateOnlyMinutes`, `reminderSound`, `reminderShowTitles`). Backups made before settings were included have no `settings` key; readers ignore keys and value shapes they don't know. Dates are ISO 8601 with milliseconds. A reader checks `format` and `formatVersion` first and refuses newer versions. Implemented by `BackupCodec` (TrellisDomain); the store schema is unchanged.

## Storage location

`~/Library/Application Support/Trellis/Trellis.store` (plus SwiftData's `-shm`/`-wal` side files).

## Migration policy

- Every schema change adds a new `VersionedSchema` (`TrellisSchemaV2`, …) and a stage in `TrellisMigrationPlan`.
- Use a lightweight stage only when no data transformation is needed; otherwise a custom stage.
- Every stage ships with a migration test that opens a store written by the previous version and checks every record survives.
- Schema changes are never silent: the PR must update this document and the CHANGELOG.
