# Import and Export Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Back up all tasks and categories to a JSON file Trellis reads back exactly, export Markdown and CSV, and import a backup by replacing or adding (asked each time), as one undoable change.

**Architecture:** Pure domain code (`TrellisDomain`) encodes/decodes the backup, merges an imported backup into the current data, and renders Markdown/CSV. `TaskStore` gains two single-undo-step changes (`replaceAll`, `addImported`) written in one repository transaction. An app-side `DataTransferModel` drives files, panels and the confirmation dialog behind protocols so it is testable; Settings gets a Data tab and the popover's gear menu gets Export/Import items.

**Tech Stack:** Swift 6, Foundation `Codable`/`JSONEncoder`, SwiftUI, AppKit `NSSavePanel`/`NSOpenPanel`/`NSAlert`, XCTest.

**Spec:** `docs/superpowers/specs/2026-12-06-import-export-design.md`

## Global Constraints

- No network code, no telemetry, no third-party dependencies; logs record counts only (CLAUDE.md).
- No schema change. Never delete user data except by explicit user action: Replace needs the dialog's confirmation and an automatic pre-import backup written successfully first.
- Backup: `"format": "app.trellis.backup"`, `"formatVersion": 1`, ISO 8601 dates, every `TaskItem`/`Category` field, due as `{"day":"yyyy-MM-dd"}` or `{"at": ISO8601}` or `null`.
- Default file names: `Trellis yyyy-MM-dd.trellis-backup.json`, `Trellis yyyy-MM-dd.md`, `Trellis yyyy-MM-dd.csv`.
- Automatic backups: `~/Library/Application Support/Trellis/Backups/Before import yyyy-MM-dd HH.mm.ss.trellis-backup.json`, never deleted automatically.
- Copy (sentence case, exact): "This file isn't a Trellis backup Trellis can read.", "This backup was made by a newer Trellis. Update Trellis to import it.", "Some of these tasks are already in Trellis. Adding makes copies.", buttons "Replace my tasks", "Add to my tasks", "Cancel"; save error "Couldn't save the export. ‹reason›"; Data tab note "Exports and backups are plain files and aren't encrypted."
- Imports are refused while data is loading, recovering, or failed (BC-STORE-3), like every change.

## Review Focus

1. A backup whose `formatVersion` is higher than 1, or whose `format` is wrong, or that isn't JSON → refused with the right message, nothing changes (Task 1 tests).
2. A backup with broken structure (missing parents, cycles, too deep, dangling category ids) → imported after the normal repair, no record dropped; duplicate task ids → refused as unreadable (Task 1).
3. Add with a category named like an existing one in different case → merged, tasks point at the existing category; tasks of the same backup imported twice → copies with new ids, warning shown (Tasks 1, 4).
4. Replace when the automatic pre-import backup can't be written → import aborted, nothing changes, error shown (Task 4).
5. Notes/titles with commas, quotes, newlines, `#`, `-`, `>` in CSV/Markdown → valid CSV (RFC 4180 quoting) and Markdown that keeps the outline (notes quoted line by line) (Task 2).

---

### Task 1: Backup format and merge (domain)

**Files:**
- Create: `Packages/TrellisCore/Sources/TrellisDomain/Services/Backup.swift`
- Test: `Packages/TrellisCore/Tests/TrellisDomainTests/BackupTests.swift`

**Interfaces:**
- Produces:
  - `public struct BackupDocument: Equatable, Sendable { public var appVersion: String; public var exportedAt: Date; public var tasks: [TaskItem]; public var categories: [Category] }`
  - `public enum BackupError: Error, Equatable { case unreadable, newerVersion }`
  - `public enum BackupCodec { static let format = "app.trellis.backup"; static let formatVersion = 1; static func encode(_ doc: BackupDocument) throws -> Data; static func decode(_ data: Data) throws(BackupError) -> BackupDocument }` — encode sorted keys + pretty printed; private `Codable` DTOs (domain types stay non-Codable).
  - `public struct BackupContents { tree: TaskTree; catalog: CategoryCatalog; repair: RepairReport }` and `BackupCodec.contents(of: BackupDocument) -> BackupContents` (runs `TaskTree.repaired(_:validCategoryIDs:)`; categories renumbered by `sortIndex`).
  - `public enum BackupMerge { static func adding(_ doc: BackupDocument, to tree: TaskTree, catalog: CategoryCatalog, now: Date) -> (tree: TaskTree, catalog: CategoryCatalog); static func overlaps(_ doc: BackupDocument, tree: TaskTree) -> Bool }`

- [ ] **Step 1: Write failing tests**
  - `test_roundTrip_keepsEveryField` — a tree with nested tasks, notes, completed (+completedAt), every priority, category, pinned, hidden, `.day` and `.moment` due; `decode(encode(doc)) == doc`.
  - `test_encode_writesFormatAndVersion` — JSON object has `"format":"app.trellis.backup"`, `"formatVersion":1`, due encoded as `{"day":"2026-12-05"}` / `{"at":"…Z"}`.
  - `test_decode_wrongFormat_isUnreadable`, `test_decode_notJSON_isUnreadable`, `test_decode_duplicateTaskIDs_isUnreadable` → `.unreadable`.
  - `test_decode_newerVersion_isRefused` (`formatVersion: 2`) → `.newerVersion`.
  - `test_contents_repairsBrokenStructureWithoutDroppingRecords` — orphan parent, cycle, dangling category id → task count unchanged, `repair.isEmpty == false`.
  - `test_adding_givesNewIDs_appendsAfterRoots_keepsHierarchyAndState` — current root "Existing"; backup root "A" with child "B" (completed, pinned, `.day` due) → roots `["Existing","A"]`, B under A, ids not in the backup, state kept.
  - `test_adding_mergesCategoryByNameIgnoringCase_andAddsNewOnesLast` — current "Work"; backup "work" + "Garden" → one Work (existing id, existing name/colour), "Garden" appended; imported tasks point at existing Work / new Garden ids.
  - `test_overlaps_trueWhenBackupTaskIDsAlreadyPresent`.
- [ ] **Step 2: Run** `swift test --package-path Packages/TrellisCore --filter BackupTests` — Expected: build fails (types missing).
- [ ] **Step 3: Implement** in `Backup.swift`. `adding`: map every imported task id and parent id to a fresh `UUID()`; roots get `sortIndex` after the current roots in their backup order; category id map by lowercased name to existing, else new id appended with `sortIndex` after the last; unknown category ids → nil; repair the combined set with `TaskTree.repaired`.
- [ ] **Step 4: Run** the filter, then the whole package — Expected: all pass.
- [ ] **Step 5: Commit** `feat(domain): backup format, decode checks and merge`.

### Task 2: Markdown and CSV export (domain)

**Files:**
- Create: `Packages/TrellisCore/Sources/TrellisDomain/Services/Exporters.swift`
- Test: `Packages/TrellisCore/Tests/TrellisDomainTests/ExporterTests.swift`

**Interfaces:**
- Produces: `public enum MarkdownExporter { static func render(tree: TaskTree, catalog: CategoryCatalog, now: Date, calendar: Calendar, locale: Locale) -> String }`, `public enum CSVExporter { static let header: String; static func render(tree: TaskTree, catalog: CategoryCatalog) -> String }`.

- [ ] **Step 1: Write failing tests**
  - `test_markdown_nestedChecklistWithAttributesAndNotes` — expected exact text for: root "Launch website" (urgent, Work, due moment) with child "Write copy" (completed) and grandchild "Pick photos" (`.day` due, notes "Ask Dana.\nSecond line"): heading `# Trellis — ‹date›`, `- [ ] Launch website · ‼ · Work · due …`, two-space indents, `- [x] Write copy`, notes as `> Ask Dana.` / `> Second line` indented under the task. Hidden tasks get "hidden", pinned "pinned". Fixed calendar/locale `en_GB`, time zone Europe/London.
  - `test_markdown_ignoresFiltersAndIncludesHiddenAndCompleted` — all tasks in custom order.
  - `test_csv_headerAndRowsInTreeOrder` — header exactly `Title,Path,Level,Completed,Completed at,Priority,Category,Due,Notes,Pinned,Hidden,Created,Updated`; Path `Work › Launch`; Level 1-based; priority names `none/low/medium/high/urgent`; Due `2026-12-05` or ISO 8601 instant.
  - `test_csv_quotesCommasQuotesAndNewlines` — title `Say "hi", then go`, notes with a newline → `"Say ""hi"", then go"` and a quoted multi-line field; lines end with `\r\n`.
- [ ] **Step 2: Run** `--filter ExporterTests` — Expected: build fails.
- [ ] **Step 3: Implement**; priority marks `↓ − ! ‼` (none → nothing); dates in Markdown absolute: day `d MMM yyyy`, moment `d MMM yyyy HH:mm`.
- [ ] **Step 4: Run** filter + package — Expected: pass.
- [ ] **Step 5: Commit** `feat(domain): Markdown and CSV export`.

### Task 3: One-transaction import in the store

**Files:**
- Modify: `Packages/TrellisCore/Sources/TrellisDomain/Repositories/Repositories.swift`, `Packages/TrellisCore/Sources/TrellisPersistence/SwiftDataStore.swift`, `Trellis/Presentation/ViewModels/TaskStore.swift`, `TrellisTests/Support/InMemoryRepository.swift`
- Test: `Packages/TrellisCore/Tests/TrellisPersistenceTests/SwiftDataStoreTests.swift`, `TrellisTests/TaskStoreImportTests.swift`

**Interfaces:**
- Consumes: `BackupContents`, `BackupMerge.adding` (Task 1).
- Produces:
  - `CategoryRepository.apply(categories: CategoryChangeSet, tasks: TaskChangeSet) async throws` — one transaction (categories first).
  - `TaskStore.replaceAll(tree: TaskTree, catalog: CategoryCatalog) -> Bool` and `TaskStore.addImported(_ doc: BackupDocument) -> Bool` — one undo step each, refused like other changes; `restore` (undo/redo) also uses the combined write.

- [ ] **Step 1: Failing tests**
  - `test_applyCategoriesAndTasks_isOneTransaction` (persistence): a change set whose task part fails validation (e.g. via a forced failure hook if present, else a deletion + upsert round trip) leaves both stores unchanged; a good one persists both. (If forcing failure isn't possible in SwiftData, test the success path plus that `fetchTasks`/`fetchCategories` both reflect it after one call.)
  - `test_replaceAll_persistsExactlyTheBackup_andUndoRestoresPrevious` (app): store with tasks X, categories C; replace with backup contents → repository holds exactly the backup; `undo()` → repository holds X and C again; one undo step.
  - `test_addImported_appendsAndIsOneUndoStep`.
  - `test_import_refusedWhileLoading` — on an unloaded store both return false and nothing is written.
- [ ] **Step 2: Run** the new tests — Expected: build fails.
- [ ] **Step 3: Implement**: repository method in protocol, `SwiftDataStore` (inside `transaction`), `InMemoryRepository`; `TaskStore` builds change sets between current and target, records one history snapshot, enqueues one combined write; `restore` switches to the combined write.
- [ ] **Step 4: Run** package tests and `xcodebuild … test` — Expected: all pass.
- [ ] **Step 5: Commit** `feat(store): replace or add imported data in one undoable transaction`.

### Task 4: Data transfer model (app)

**Files:**
- Create: `Trellis/Presentation/ViewModels/DataTransferModel.swift`
- Test: `TrellisTests/DataTransferModelTests.swift`, `TrellisTests/Support/FakeFileDialogs.swift`

**Interfaces:**
- Consumes: Tasks 1–3.
- Produces:
  - `enum ExportKind: CaseIterable { case backup, markdown, csv }` with `fileName(date:calendar:) -> String`.
  - `enum ImportChoice { case replace, add, cancel }`; `struct ImportSummary: Equatable { taskCount: Int; categoryCount: Int; exportedAt: Date; overlaps: Bool }`.
  - `@MainActor protocol FileDialogs { func saveURL(suggestedName: String) -> URL?; func openURL() -> URL?; func askImportChoice(_ summary: ImportSummary) -> ImportChoice; func showError(_ message: String); func showInfo(_ message: String) }` — app implementation `SystemFileDialogs` (NSSavePanel/NSOpenPanel/NSAlert, activates the app first).
  - `@MainActor @Observable final class DataTransferModel { init(store: TaskStore, dialogs: FileDialogs, backupsDirectory: URL, appVersion: String); func export(_ kind: ExportKind); func importBackup(); var backupsDirectory: URL { get } }`.

- [ ] **Step 1: Failing tests** (fake dialogs return fixed URLs/choices in a temp dir)
  - `test_exportBackup_writesDecodableFileWithAllTasks`; `test_exportMarkdownAndCSV_writeFiles`; `test_export_cancelledPanel_writesNothing`; `test_export_writeFailure_showsError` (read-only/nonexistent directory) → message starts "Couldn't save the export.".
  - `test_import_replace_writesAutomaticBackupFirst_thenReplaces` — automatic backup file exists in `backupsDirectory` with the *previous* data; store now equals the backup; info message names the backup file.
  - `test_import_add_appends_noAutomaticBackup`.
  - `test_import_cancel_changesNothing`.
  - `test_import_overlappingBackup_summaryWarns` — `overlaps == true`.
  - `test_import_unreadableOrNewer_showsMessage_changesNothing`.
  - `test_import_replace_backupWriteFails_aborts` — unwritable backups directory → error shown, store unchanged.
- [ ] **Step 2: Run** `-only-testing TrellisTests/DataTransferModelTests` — Expected: build fails.
- [ ] **Step 3: Implement**: exports encode from `store.tree`/`store.catalog`, write `.atomic`; import reads data → `BackupCodec.decode` → summary → choice → replace (`createDirectory`, write automatic backup, then `store.replaceAll`) or add (`store.addImported`); refused store change shows the store's own message (already in `lastError`) via `showError`.
- [ ] **Step 4: Run** the class, then the full app suite — Expected: pass.
- [ ] **Step 5: Commit** `feat(data): export and import model with automatic pre-import backup`.

### Task 5: UI — Data tab and gear menu

**Files:**
- Create: `Trellis/Presentation/Views/Settings/DataSettingsView.swift`, `Trellis/Presentation/Components/SystemFileDialogs.swift`
- Modify: `Trellis/Presentation/Views/Settings/SettingsView.swift`, `Trellis/App/MenuBar/MenuBarContent.swift`, `Trellis/App/TrellisApp.swift` (one `DataTransferModel` created with the store, passed to both)
- Test: `TrellisTests/WindowCaptureTests.swift` — `test_capture_dataSettings` (dark + light, viewed by eye)

- [ ] **Step 1:** Data tab (grouped form): section "Back up and restore" — "Back up…", "Import backup…"; section "Export" — "Export as Markdown…", "Export as CSV…"; footer: automatic backups location + "Show in Finder", and the plain-files note. Disabled unless the store is ready. Tab icon `externaldrive`.
- [ ] **Step 2:** Gear menu: "Export" submenu (Backup…, Markdown…, CSV…) and "Import backup…" before Settings…; each activates the app first.
- [ ] **Step 3:** Build, capture, view PNGs; full app suite — Expected: pass, zero warnings.
- [ ] **Step 4: Commit** `feat(ui): Data settings tab and export/import in the gear menu`.

### Task 6: Docs

- [ ] ADR `docs/decisions/0008-import-export.md` (scope change, JSON over store copy, replace/add choice). CLAUDE.md "Out of MVP scope": drop import/export, point to ADR 0008. BEHAVIOR_CONTRACTS new section "Import and export" (BC-DATA-1 Backup, BC-DATA-2 Markdown/CSV, BC-DATA-3 Import) with test names; DATA_MODEL backup format; ARCHITECTURE; SECURITY (files the user chooses, automatic backups folder, not encrypted); TESTING ML-37..ML-40 (backup on one Mac → import on another (or a fresh user account) with Replace; Add twice warns; Markdown opens in an editor; CSV opens in Numbers with notes intact); README feature row; CHANGELOG; ROADMAP (0.2).
- [ ] Commit `docs: import and export`.
