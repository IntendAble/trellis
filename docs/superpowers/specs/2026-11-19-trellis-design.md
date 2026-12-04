# Trellis — MVP Design

Date: 2026-11-19
Status: Approved 2026-11-19
Source requirements: `init.md` (project brief)

> "A little structure for everything on your mind."

## 1. Intent

Trellis is a native macOS menu bar task manager. It lives entirely in the menu bar: one click opens a compact popover holding a hierarchical task list. No main window, no Dock icon, no accounts, no network.

It is built as a real open-source product, not a prototype: documented behavior, tested domain rules, a clean layered architecture, and CI.

**Why it exists:** capture and organize tasks without leaving what you are doing. Speed of access and native feel matter more than feature count.

## 2. Goals, non-goals, anti-goals

### Goals (MVP)
- Menu bar–only app: status item icon → popover (~360 pt wide).
- Hierarchical tasks, maximum 4 levels.
- Independent completion per task; parent progress derived from descendants.
- User-managed categories (name, SF Symbol, color, order).
- Five priority levels (None default).
- Pinned view, hidden view, both as views over the same records.
- Search, filter, sort.
- Keyboard-first interaction.
- Compact settings.
- Local persistence (SwiftData), automated tests (XCTest), full docs, GitHub Actions CI.

### Non-goals (MVP — moved to roadmap, do not build)
- **Protected/private tasks** (LocalAuthentication, CryptoKit, Keychain). Dropped by product decision on 2026-11-19. Listed in `ROADMAP.md` as a future possibility only.
- iCloud/CloudKit, sync, multi-device.
- Accounts, backend, remote APIs.
- App Store, notarization, payments.
- Collaboration, AI features.
- Widgets, import/export. (Due dates and local reminders were brought into the MVP on 2026-12-04 — see ADR 0007 and the 2026-12-03 design.)

### Anti-goals (failure even if it works)
- Feels like a web/dashboard app: cards, heavy shadows, gradients, big headers, mobile navigation.
- Losing user data silently (deletes without confirmation, schema changes without migration, "repairs" that drop records).
- Business logic in SwiftUI views; untestable rules.
- README advertising features that are not implemented.
- Slow open: the popover must appear instantly.

## 3. Constraints

- Swift 6 language mode (strict concurrency), SwiftUI, AppKit only where needed.
- Deployment target: macOS 14 Sonoma.
- Dev environment verified: Xcode 27.0, Swift 6.4, macOS 27.
- Zero third-party runtime dependencies.
- **Dev tool:** XcodeGen (`project.yml`) generates the `.xcodeproj`, so project config is reviewable text instead of a hand-edited pbxproj. Installed via Homebrew, dev/CI only. Generated `.xcodeproj` is committed so contributors without XcodeGen can still open it. *(Builder's call recorded: chosen over a hand-written project file.)*
- Unsigned/ad-hoc signing must be sufficient to build, run, and test (no Apple team ID required). Dropping protected tasks removes the only feature that needed one.

## 4. Approaches considered (core architecture)

| # | Approach | Trade-off | Verdict |
|---|---|---|---|
| 1 | **Domain value types + SwiftData behind a repository.** Plain `struct` models; pure `TaskTree` service owns all rules; repository maps structs ↔ SwiftData records; `@Observable` store drives views. | ~150 lines of mapping; whole tree in memory (fine at personal scale). Rules testable without SwiftData/UI; macOS 14 SwiftData quirks isolated; storage swappable. | **Chosen** |
| 2 | SwiftData `@Model` used directly in views with `@Query`. | Least code, free live updates. Logic leaks into models/views; violates domain independence; tests need a store; full exposure to SwiftData bugs. | Rejected |
| 3 | No SwiftData; Codable JSON file. | Simplest storage. Contradicts chosen stack; hand-rolled atomic writes and versioning; whole-file rewrites. | Rejected |

Also ruled out: Core Data (older, heavier, no gain) and SQLite wrappers (third-party dependency).

## 5. Decisions made in conversation

1. Protected tasks are out of the MVP entirely.
2. Deleting a task with children: confirmation dialog showing the descendant count ("Delete 'Plan trip' and 6 subtasks?"), then the whole subtree is deleted. **Cmd+Z restores it** (see §8 Undo for scope and lifetime).
3. Architecture approach 1 (above).
4. Defaults accepted without objection:
   - Hiding: per-task flag; effective hidden = self or any ancestor hidden. Restoring a parent clears only its own flag; independently hidden descendants stay hidden.
   - Progress: completed descendants ÷ total descendants (all levels). Childless task has no progress indicator. A parent's own completion does not count toward its own progress.
   - Priority sort: Urgent > High > Medium > Low > None; ties by custom order.
   - Category deletion clears assignments; no category inheritance.

## 6. Architecture

### 6.1 Layers and modules

```
Trellis.xcodeproj  (generated from project.yml)
├── App target "Trellis"              — App + Presentation (SwiftUI/AppKit)
├── Local Swift package "TrellisCore" — Domain + Persistence
│   ├── TrellisDomain       (no SwiftUI, no SwiftData imports)
│   └── TrellisPersistence  (SwiftData; depends on TrellisDomain)
└── Test targets
    ├── TrellisDomainTests       (pure logic, runs via `swift test` and xcodebuild)
    ├── TrellisPersistenceTests  (in-memory + on-disk temp SwiftData stores)
    └── TrellisTests             (app target: view models/store, hosted)
```

Builder's call: a local package enforces the layer boundary at compile time (Domain physically cannot import SwiftData or SwiftUI) and gives fast CLI tests. The spec's suggested folder layout maps onto this: `Domain/{Models,Enums,Repositories,Services}` inside `TrellisDomain`; `Infrastructure/Persistence` inside `TrellisPersistence`; `App/` and `Presentation/{Views,Components,ViewModels,DesignSystem}` in the app target. The `UseCases/` layer is omitted for now — `TaskTree` operations plus the store cover it without an extra indirection (avoid premature abstraction).

### 6.2 Key types

- **Domain models** (`struct`, `Sendable`, `Equatable`): `TaskItem`, `Category`, enums `TaskPriority`, `CategoryColor`, `SortOrder`, `TaskFilter`.
- **`TaskTree`** (value type): an indexed snapshot of all tasks (by id, children by parent). All rules live here as pure functions that return a new tree or throw a typed `TaskTreeError`:
  `create`, `rename`, `setNotes`, `move(id, toParent:, index:)`, `indent`, `outdent`, `reorder`, `delete(subtreeOf:)` (returns removed subtree for undo), `restore(subtree:)`, `toggleComplete`, `setPriority`, `setCategory`, `pin/unpin`, `hide/unhide`, `progress(of:)`, `depth(of:)`, `ancestors(of:)`, `isEffectivelyHidden`, `visibleRows(filter:sort:expanded:)`, `search(query:categories:)`, `repair()`.
- **Repository protocols** (Domain): `TaskRepository`, `CategoryRepository` — async, throwing. APIs shaped for batch writes because moves and deletes touch many records:
  ```swift
  protocol TaskRepository: Sendable {
      func fetchAll() async throws -> [TaskItem]
      func upsert(_ tasks: [TaskItem]) async throws
      func delete(ids: Set<UUID>) async throws
  }
  protocol CategoryRepository: Sendable {
      func fetchAll() async throws -> [Category]
      func upsert(_ categories: [Category]) async throws
      func delete(id: UUID, clearingFrom tasks: [TaskItem]) async throws // single transaction
  }
  ```
- **Persistence**: `SwiftDataTaskRepository`, `SwiftDataCategoryRepository` using a `@ModelActor` for off-main writes. Each multi-record mutation is one `ModelContext.save()` (atomic).
- **`TaskStore`** (`@MainActor @Observable`, app target): holds current `TaskTree` + categories, UI state (selection, expansion, search text, filter, sort), and an undo stack. Every mutation: compute new tree via `TaskTree` → on success, update in-memory state optimistically → persist diff via repository → on persist failure, roll back to previous tree and surface an error banner.
- **`AppDependencies`**: composition root building the `ModelContainer`, repositories, and store; injected via SwiftUI environment. No singletons. Tests inject in-memory repositories.
- **`SettingsStore`**: `UserDefaults`-backed (`@AppStorage`) for appearance, default sort, launch at login (via `SMAppService.mainApp`).

### 6.3 Menu bar lifecycle

- `LSUIElement = YES` (no Dock icon, not in Cmd+Tab).
- Primary plan: `MenuBarExtra` with `.menuBarExtraStyle(.window)` hosting the root view at ~360 × up to ~560 pt.
- Settings: SwiftUI `Settings` scene opened via `SettingsLink` / `openSettings`, with explicit `NSApp.activate()` so the window comes to front from an accessory app.
- **Spike first (milestone M1)** — verify on macOS 14 and current macOS: popover opens/closes reliably, keyboard focus lands in the popover, Escape dismisses, Settings window comes to front, reopening after dismissal restores state, Cmd+N/Cmd+F/Cmd+Z reach the popover. **Fallback** if `MenuBarExtra` fails these: AppKit `NSStatusItem` + `NSPopover` hosting the same SwiftUI root via `NSHostingController`, managed by `AppDelegate`. Presentation code is identical either way; only the `MenuBar/` folder changes. The spike outcome is recorded as an ADR.

### 6.4 Error handling

- Domain errors are typed (`TaskTreeError.maxDepthExceeded`, `.cycle`, `.notFound`, ...). UI prevents most of them up front (disabled indent, drop target rejected); thrown errors that reach the store become a short inline message.
- Persistence errors: roll back in-memory state, show a non-blocking banner, log via `os.Logger` (subsystem `app.trellis`), **never logging task titles or notes**.
- Store failing to open at launch: show an error state in the popover with "Reveal data folder" and "Quit"; never delete or recreate the store automatically.

## 7. Data model

### 7.1 Domain

```swift
struct TaskItem: Identifiable, Sendable, Equatable {
    let id: UUID
    var parentID: UUID?          // nil = root
    var title: String            // trimmed, non-empty
    var notes: String            // "" when none
    var isCompleted: Bool
    var completedAt: Date?
    var priority: TaskPriority   // .none default
    var categoryID: UUID?
    var sortIndex: Int           // position among siblings, 0-based, contiguous
    var pinnedAt: Date?          // non-nil = pinned; also pinned-section order
    var hiddenAt: Date?          // non-nil = hidden by itself
    let createdAt: Date
    var updatedAt: Date
}

enum TaskPriority: Int, CaseIterable, Sendable { case none = 0, low, medium, high, urgent }

struct Category: Identifiable, Sendable, Equatable {
    let id: UUID
    var name: String             // trimmed, non-empty, unique case-insensitively
    var symbolName: String       // SF Symbol from a curated list
    var color: CategoryColor     // named palette token, not hex — adapts to dark mode
    var sortIndex: Int
    let createdAt: Date
    var updatedAt: Date
}
```

`isPinned`/`isHidden` from the brief become optional timestamps: same meaning, plus ordering and "hidden since" display for free.

### 7.2 SwiftData schema

- `TaskRecord` and `CategoryRecord` `@Model` classes mirroring the structs field for field; `@Attribute(.unique) var id: UUID`; enums stored as raw `Int`/`String`.
- **No SwiftData relationships.** Hierarchy and category links are plain UUID fields. This avoids relationship/cascade bugs on macOS 14 and keeps the domain authoritative for integrity.
- Schema declared as `TrellisSchemaV1: VersionedSchema` with a `SchemaMigrationPlan` from day one, so every future change is an explicit, tested migration stage.
- Store location: default app-support container (`~/Library/Application Support/Trellis/`), file `Trellis.store`.

### 7.3 Invariants (enforced by `TaskTree`)

1. `parentID` refers to an existing task or is nil.
2. No cycles; a task is never its own ancestor.
3. Depth ≤ 4 (root = 1).
4. Siblings' `sortIndex` is contiguous 0…n-1 (renormalized after every structural change).
5. `categoryID` refers to an existing category or is nil.

### 7.4 Load-time repair

On launch, `TaskTree.repair()` checks invariants on whatever the store returned. It never deletes a record:
- missing parent → task becomes root (appended at end);
- cycle → the task in the cycle with the earliest `createdAt` becomes root;
- depth > 4 → task re-parented to its level-3 ancestor (so it lands at level 4), preserving its subtree's relative structure as far as the limit allows (deeper descendants also flattened to level 4);
- dangling `categoryID` → nil;
- sortIndex gaps/duplicates → renumbered by (sortIndex, createdAt).
Repairs are persisted and counted in the log (counts only, no content).

## 8. Behavior (summary — full contracts go in `docs/BEHAVIOR_CONTRACTS.md`)

Each contract in the final document lists preconditions, expected behavior, edge cases, failure behavior, persistence, and tests. Draft rules:

**Create.** Title trimmed; empty title cancels creation (no record). New root task appends at the end of the root list in the current category filter (inherits the active category filter's category as a convenience at creation time only, never later). New subtask appends as last child; parent auto-expands. Creating a child under a level-4 task is unavailable.

**Edit.** Inline title edit; Enter commits, Escape reverts. Clearing the title and committing reverts to the previous title (no empty titles). Notes edited in a task detail editor; any change bumps `updatedAt`.

**Hierarchy.** Indent = become last child of previous sibling; unavailable if no previous sibling or result would exceed depth 4 (checked on the moved subtree's height). Outdent = become next sibling of current parent. Drag-and-drop moves rejected for cycles or depth overflow, with a forbidden drop indicator. Moves preserve id and all fields. Expansion state is UI state, persisted per task id in `UserDefaults`, not in the task record.

**Delete.** Leaf: deletes immediately, undoable via Cmd+Z. Has descendants: confirmation with count, then subtree deleted in one transaction; Cmd+Z restores all records with original ids, positions, and fields.

**Undo** *(builder's call)*. Every task and category mutation is undoable/redoable (create, edit, move, indent/outdent, reorder, complete, priority, category, pin, hide/restore, delete). Implementation: `TaskStore` keeps a bounded stack (50 entries) of previous `TaskTree` + categories snapshots — cheap because they are value types — and persists the diff between snapshots on undo/redo. History survives closing and reopening the popover and is cleared on quit. Text edits inside an active text field use the field's own undo first.

**Structural actions under filters/sort/search** *(builder's call)*. Indent, outdent, drag reorder and drag reparent are available only in Custom sort with no active filter (except category filter "All") and no search; otherwise they are disabled with a tooltip ("Switch to Custom order to rearrange"). Add Subtask stays available everywhere. A task created while filters are active is assigned the filter's category if one is selected, and stays visible in the current view even if it does not match other filters until the view changes (filter, search, or popover reopen).

**Completion.** Toggling never cascades up or down. `completedAt` set/cleared accordingly.

**Completed task display** *(user decision 2026-11-19: both modes, switchable in Settings)*. Setting `completedTasks`:
- **Show in place** (default): completed tasks stay at their position, struck through and dimmed.
- **Hide**: completed tasks are removed from the main list and pinned section. Exception: a completed task that still has open descendants stays visible (dimmed) as context, so open work is never hidden by its parent's completion. The footer shows "N completed" which reveals them temporarily until the popover closes.
In both modes completed descendants still count toward parent progress. The popover's completion filter (Any / Open / Completed) overrides the setting while active: Any = follow the setting, Open = hide completed, Completed = show only completed tasks (with ancestors as context).

**Progress.** `progress(p) = completed descendants / total descendants` over all levels below `p`; nil when childless. Shown as a small ring/fraction on parents only. Hidden descendants **are** counted (hiding is about view clutter, not task state). Recomputed from the tree on every change, never stored.

**Categories.** Defaults seeded on first launch only: Personal, Work, Projects, Learning, Ideas. CRUD + reorder in Settings. Name must be non-empty and unique (case-insensitive). Deleting a category: confirmation stating "N tasks will become uncategorized", then category deleted and assignments cleared in one transaction. Children never inherit category.

**Priority.** Five levels, None default. Indicator shown only for Low+ (subtle glyph/colored mark; Urgent most prominent). Sort order Urgent → None, ties by custom order.

**Pinning.** Pin sets `pinnedAt`. Pinned section at top lists pinned, not effectively hidden tasks, independent of category/priority/completion filters (it is quick access; *builder's call*). During search the pinned section is replaced by results like everything else. The brief's "filter by pinned state" is satisfied by the pinned section itself, so there is no separate Pinned-only filter. The section lists tasks in `pinnedAt` order, with an ancestor breadcrumb for nested tasks ("Work › Launch › …"). Same record as in the tree; edits anywhere reflect everywhere. Pinned tasks also still appear in their normal place in the tree. Deleting a pinned task removes it from the section.

**Hiding.** Hide sets `hiddenAt`. Effectively hidden tasks (self or ancestor hidden) are excluded from the main list, pinned section, and search. Hidden area lists only tasks with their own `hiddenAt` (subtree roots), each with breadcrumb, "Restore" and "Delete…" actions. Restore clears only that task's flag. Hidden tasks still count in parent progress.

**Search.** Case- and diacritic-insensitive substring match on title, notes, and category name. Results shown as a flat list with breadcrumbs, excluding effectively hidden tasks (a search inside the Hidden area searches hidden tasks). Clearing search returns to the previous view and selection.

**Filter.** Category (one or All/Uncategorized), priority (minimum level), completion (Any / Open / Completed — see Completed task display). Filters combine with AND and persist across launches. Filters show matching tasks together with their ancestors as context (ancestors dimmed if they do not match), so hierarchy stays readable.

**Sort.** Custom (default; manual order), Priority, Created, Updated, Alphabetical. Sorting applies among siblings only; hierarchy is never flattened by sorting. Reordering by drag is available only in Custom sort.

## 9. Keyboard

| Key | Context | Action |
|---|---|---|
| Cmd+N | popover | new root task (in current category filter) |
| Cmd+Shift+N | row selected | new subtask |
| Cmd+F | popover | focus search |
| Return | row selected, not editing | start editing title |
| Return | editing | commit; creating → commit and start a new sibling |
| Tab / Shift+Tab | row selected, **not** editing a text field | indent / outdent |
| Space | row selected, not editing | toggle completion |
| ↑ / ↓ | list focused | move selection |
| ← / → | row selected | collapse / expand |
| Cmd+Z / Cmd+Shift+Z | popover | undo / redo |
| Delete (⌫) or ⌘⌫ | row selected, not editing | delete (with confirmation rule above) |
| Escape | editing → cancel edit; search → clear; otherwise → dismiss popover | |
| Cmd+, | popover | settings |

Tab and Space only act when no text field has focus, so normal text editing is untouched.

## 10. UI

- Popover ~360 pt wide, height grows with content up to ~560 pt, then scrolls.
- Layout top to bottom: header (Trellis mark + wordmark, settings button), search field, category filter strip (compact horizontal chips with SF Symbols; "All" first), pinned section (collapsible), task list (flattened outline with indentation guides, disclosure triangles, checkbox, title, priority mark, category dot, progress ring on parents), footer (new task field/button, Hidden count button).
- Hidden area replaces the list in place (back button), not a new window.
- Task detail (notes, priority, category, pin/hide) opens as an inline expanding editor under the row, not a sheet.
- Context menu on every row: Add Subtask, Edit, Priority ▸, Category ▸, Pin/Unpin, Hide, Indent, Outdent, Delete…
- Visual language: system materials, system fonts (SF Pro, `.body`/`.callout`/`.caption` sizes), SF Symbols, accent color, 8-pt spacing grid, hairline separators only between sections, no cards, no shadows, no gradients. Full light/dark support with semantic colors. Subtle spring animations on expand/collapse and completion.
- Menu bar icon: custom template image (trellis lattice glyph), monochrome, adapts to menu bar appearance.
- Implementation note for the builder: list rendering uses a flattened array of visible rows (from `TaskTree.visibleRows`) in a `List`/`LazyVStack`, not `OutlineGroup`, to get custom reorder/indent/keyboard control. Final choice between `List` and `LazyVStack` is the builder's, decided by keyboard-focus and drag behavior in the M1/M4 spikes.
- Detailed tokens and components in `docs/UI_DESIGN_SYSTEM.md`, produced with the project-installed `frontend-design` skill (`.agents/skills/frontend-design`, pinned in `skills-lock.json`). Its process applies, translated to native macOS: a compact token plan (palette, type roles, layout wireframes, principles), a review of that plan against generic defaults before building, one memorable element with everything else quiet, plain sentence-case copy, and errors/empty states that direct the user. Where it conflicts with the native constraints above (e.g. custom typefaces vs. SF Pro, web hero sections), the native constraints win.

## 11. Settings (only for implemented features)

- General: Appearance (System/Light/Dark), Completed tasks (Show in place / Hide), Launch at Login, Default sort.
- Categories: list with add, rename, symbol picker, color picker, drag reorder, delete.
- Shortcuts: read-only reference table.
- About: version, license, repository link.

## 12. Testing

- **TrellisDomainTests** (bulk of tests): every rule in §7.3, §7.4, §8 — create, depth limit, cycles, indent/outdent, move, reorder renormalization, identity preservation, delete/restore subtree, completion independence, progress math incl. hidden descendants and post-move recalculation, category clear, pin/hide semantics, effective hidden, search, filters with ancestor context, sorting per siblings, repair of each corruption type.
- **TrellisPersistenceTests**: round-trip save/fetch/update/delete on in-memory and temp on-disk stores; hierarchy survives "relaunch" (new container on same file); transactional delete of subtree; category delete clears assignments atomically; schema V1 opens; migration test harness ready for V2.
- **TrellisTests (app)**: `TaskStore` with in-memory repositories: optimistic update + rollback on injected persistence failure, undo/redo, selection and keyboard command routing.
- Manual checklist (in `TESTING.md`) for menu bar lifecycle, focus, dark mode, Settings activation — these are not reliably automatable.
- TDD for domain and store code (superpowers:test-driven-development).

## 13. Docs, repo, CI

- Docs set per brief §13, minus protected-task material (SECURITY.md covers the local-only threat model, data-at-rest = plain SwiftData file protected by macOS user account/FileVault, logging policy, and vulnerability reporting).
- ADRs: 0001 native SwiftUI, 0002 local-first SwiftData, 0003 flat parentID hierarchy (max depth 4), 0004 repository pattern + domain value types, 0005 menu bar lifecycle (written after the M1 spike), 0006 protected tasks deferred.
- Open-source files: README, LICENSE, CONTRIBUTING, CODE_OF_CONDUCT (Contributor Covenant), SECURITY, CHANGELOG (Keep a Changelog), `.gitignore`, `.editorconfig`, CLAUDE.md, issue templates, PR template.
- **License: MIT** (confirmed 2026-11-19; permissive: anyone may reuse, including in closed-source products, with attribution; no patent grant — Apache-2.0 would add one).
- CI: GitHub Actions on the latest available macOS runner; installs XcodeGen, verifies the generated project is up to date, runs `swift test` for TrellisCore and `xcodebuild test` for the app scheme with signing disabled.
- Release: v0.1.0 is source-only (build from Xcode). A downloadable unsigned `.app` and its Gatekeeper install notes are a roadmap item *(builder's call — notarization is out of scope)*.
- Localization: English only, but all UI strings go through a String Catalog (`Localizable.xcstrings`) with plural variants from M4 onward, so translation later needs no view rewrites *(builder's call)*.
- Git: initialize repo, `main` kept buildable, feature branches per brief §16 (minus `feature/private-tasks`), small focused commits.

## 14. Milestones

| M | Content | Exit criteria |
|---|---|---|
| M0 | Docs: PRD, architecture, data model, behavior contracts, UI design system, security, testing, roadmap, ADRs 0001–0004 & 0006, CLAUDE.md, OSS files | Documents mutually consistent; reviewed and approved |
| M1 | Foundation: git, XcodeGen project, TrellisCore package, app shell, menu bar lifecycle spike (+ADR 0005), SwiftData container, DI, empty popover, CI green | Popover lifecycle checklist passes; `swift test` + `xcodebuild test` green locally and in CI |
| M2 | Domain `TaskTree` (all rules, repair) — TDD | All domain tests pass |
| M3 | Persistence repositories + schema V1 + store with rollback & undo | Persistence + store tests pass; relaunch keeps data |
| M4 | Core UI: list, create/edit, hierarchy, expand/collapse, completion, progress, delete+undo, drag/drop, keyboard | Manual checklist + store tests |
| M5 | Categories & priority (incl. Settings category management) | Tests + manual checks |
| M6 | Pinning & hiding | Tests + manual checks |
| M7 | Search, filter, sort | Tests + manual checks |
| M8 | Settings (appearance, launch at login, default sort, shortcuts, about) | Manual checks |
| M9 | UI polish, dark mode, animations, empty states, accessibility labels | Design review against UI_DESIGN_SYSTEM |
| M10 | Final QA: full suite, warnings, architecture/persistence review, docs validation, README/CHANGELOG, v0.1.0 tag | Definition of Done (brief §19) met |

## 15. Risks

1. **MenuBarExtra limitations** — no programmatic open/close, flaky keyboard focus, Escape handling, Settings activation from an accessory app. Mitigation: M1 spike with explicit checklist; prepared NSStatusItem/NSPopover fallback.
2. **SwiftData on macOS 14** — predicate, uniqueness, and relationship bugs in early releases. Mitigation: no relationships, fetch-all + in-memory domain, simple records, tests against on-disk stores, versioned schema from V1.
3. **Drag-and-drop in nested lists on macOS** — SwiftUI's built-in reorder does not handle reparenting. Mitigation: flattened row model with custom drop delegate computing target parent/index from horizontal offset; keyboard indent/outdent is the primary path, drag is secondary.
4. **Keyboard conflicts** — Tab/Space inside text fields. Mitigation: commands gated on "no text field focused"; tested in the store's command router.
5. **Launch at Login for unsigned builds** — `SMAppService` may require user approval in System Settings and behave differently for ad-hoc signed apps. Mitigation: show status (`.requiresApproval`) and a button to open Login Items settings.
6. **CI runner Xcode availability** — runner image may lag local Xcode 27 / Swift 6.4. Mitigation: code targets Swift 6.0 language features; CI pins the newest Xcode on the runner.

## 16. Left to the builder

- `List` vs `LazyVStack` for the row list (decide in M1/M4).
- Exact curated SF Symbol list and color palette for categories.
- Menu bar glyph artwork.
- Animation timings and exact spacing values (within the design system).
- Logger categories and wording of messages.
- Internal file organization within each module.
