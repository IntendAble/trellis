# Trellis M5 — Categories and Priority Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let the user give any task a priority and a Finder-style coloured category, see both on the row, and manage categories in Settings.

**Architecture:** Domain rules already exist and are tested (`TaskTree.setPriority`, `setCategory`, `clearCategory`, `CategoryCatalog`, `TaskStore.mutateCategories` / `deleteCategory`). M5 adds UI only: intents on `TaskListModel`, a `CategoriesSettingsModel` for the Settings tab, row indicators, menus, and the inline editor's detail row. Views stay thin; models call `TaskStore` only.

**Tech Stack:** SwiftUI (macOS 14: `Picker` `.palette` style in menus, `List` `.onMove`), XCTest, window-capture renders (`WindowCaptureTests`).

**Spec:** `docs/superpowers/specs/2026-11-19-trellis-design.md` §8 (Categories, Priority), §10 (UI), §11 (Settings). Binding: `docs/BEHAVIOR_CONTRACTS.md` BC-CAT-1…4, BC-PRI-1; `docs/UI_DESIGN_SYSTEM.md` §2 (category colours), §4 (Settings wireframe), §5 (priority and category indicators, context menu, inline editor), §6 (copy). User request 2026-12-03: categories "like the colour circle in Finder".

**Out of this plan:** category filter chips, priority filter and priority sort UI (M8 search/filter/sort), new tasks inheriting the active category filter (needs filters, M8), due dates (M6, planned after this lands against the M5 row), General settings tab (M9).

## Global Constraints

- All constraints of `docs/superpowers/plans/2026-11-19-trellis-foundation-core.md` and `…-m4-core-ui.md` § Global Constraints still apply (macOS 14, Swift 6 strict concurrency, zero warnings, no third-party deps, never log titles/notes/category names, Conventional Commits with the Co-Authored-By line, `xcodegen generate` after `project.yml` edits).
- Branch: `feature/categories-priority` from `main` after `feature/core-ui` is merged.
- Category colours map `CategoryColor` → SwiftUI system colour of the same name (`.gray` … `.brown`), never hex.
- Priority indicator: None → nothing; Low → `arrow.down` secondary; Medium → `minus` secondary; High → `exclamationmark` `.orange`; Urgent → `exclamationmark.2` `.red`. Accessibility label "Low priority" / "Medium priority" / "High priority" / "Urgent priority".
- Category dot: 7 pt circle in the category colour, directly after the title text (Finder-style tag position).
- Row trailing order: priority mark, notes icon, progress ring. (M6 inserts the date label before the notes icon.)
- Copy, exact: "Priority", "None", "Low", "Medium", "High", "Urgent", "Category", "No category", "Categories", "New category", "Delete category…", confirmation title `Delete "‹name›"?`, message `^[\(n) task](inflect: true) will become uncategorized.` only when n > 0 (plural via String Catalog variants, as the M4 delete bar does), buttons "Delete" (destructive) and "Cancel"; duplicate name error "A category with this name already exists."; empty name error "Category names can't be empty."
- Subtasks never inherit a category (BC-CAT-3); deleting a category never deletes tasks (BC-CAT-4).

## Review Focus

1. **Deleting a category used by hidden, completed or nested tasks** → all become uncategorized in one write; their rows lose the dot; ⌘Z in the popover restores both category and assignments. Test in Task 3.
2. **Renaming a category to an existing name differing only in case, or to whitespace** → rename refused, field reverts to the stored name, Settings shows the error text. Test in Task 3.
3. **A task whose `categoryID` points at a missing category** (e.g. after undo across a delete, or repaired data) → row shows no dot, menus show "No category" selected, no crash. Test in Task 1.
4. **Changing priority/category of a context-only row (shown for hierarchy under a filter)** → refused like completion is. Test in Task 1.
5. **Adding several categories in a row** → names "New category", "New category 2", "New category 3"; never a duplicate-name error. Test in Task 3.

---

## File Structure

```
Trellis/Presentation/ViewModels/TaskListModel+Attributes.swift     setPriority / setCategory / category(for:)
Trellis/Presentation/ViewModels/CategoriesSettingsModel.swift      Settings → Categories intents
Trellis/Presentation/Components/PriorityMark.swift                 glyph for a TaskPriority
Trellis/Presentation/Components/CategoryDot.swift                  7 pt colour dot + CategoryColor → Color
Trellis/Presentation/Components/TaskDetailsBar.swift               Priority / Category menus under the notes box
Trellis/Presentation/Components/AttributeMenus.swift               shared Priority ▸ and Category ▸ menu content
Trellis/Presentation/Views/Settings/CategoriesSettingsView.swift   list, reorder, rename, symbol, colour, add/remove
Trellis/Presentation/Views/Settings/SymbolPicker.swift             curated symbol grid popover
Trellis/Presentation/Views/SettingsView.swift                      (modify) tabs, receives the store
Trellis/Presentation/Components/TaskRowView.swift                  (modify) dot, priority mark, a11y value
Trellis/Presentation/Views/TaskListView.swift                      (modify) context menu, details bar
Trellis/App/TrellisApp.swift                                       (modify) pass store into Settings
TrellisTests/TaskListAttributeTests.swift
TrellisTests/CategoriesSettingsModelTests.swift
TrellisTests/RowPresentationTests.swift
```

---

### Task 1: Priority and category intents on `TaskListModel`

**Files:**
- Create: `Trellis/Presentation/ViewModels/TaskListModel+Attributes.swift`
- Test: `TrellisTests/TaskListAttributeTests.swift`

**Interfaces:**
- Consumes: `TaskStore.mutateTasks`, `TaskTree.setPriority(_:_:now:)`, `TaskTree.setCategory(_:_:now:)`, `TaskStore.catalog`.
- Produces:
  - `func setPriority(_ id: UUID, _ priority: TaskPriority)`
  - `func setCategory(_ id: UUID, _ categoryID: UUID?)`
  - `func category(for task: TaskItem) -> Category?` (nil when unassigned or missing)
  - `var categories: [Category]` (= `store.catalog.ordered`)

- [ ] **Step 1: Write failing tests**

```swift
func test_setPriority_changesOnlyThatTaskAndIsUndoable()      // parent High, child stays None; model.undo() → None
func test_setCategory_childKeepsOwnCategory()                 // parent Work, child nil (BC-CAT-3)
func test_setCategory_nilClearsAssignment()
func test_categoryFor_missingCategory_returnsNil()            // task.categoryID = UUID() not in catalog → nil
func test_setPriority_contextOnlyRow_isRefused()              // mirror the completion rule for context-only rows; tree unchanged
func test_setPriority_sameValue_recordsNoUndoStep()           // store.canUndo unchanged
```

- [ ] **Step 2: Run** `xcodebuild … test -only-testing:TrellisTests/TaskListAttributeTests` — expect FAIL (no such methods).
- [ ] **Step 3: Implement** the four members. A context-only check uses the same rule the checkbox uses (`row.isContextOnly` from `rows`); unchanged values return before calling the store.
- [ ] **Step 4: Run** the tests — expect PASS; run the full app suite — `** TEST SUCCEEDED **`.
- [ ] **Step 5: Commit** `feat(ui): priority and category intents`.

### Task 2: Row indicators (priority mark, Finder-style category dot)

**Files:**
- Create: `Trellis/Presentation/Components/PriorityMark.swift`, `Trellis/Presentation/Components/CategoryDot.swift`
- Modify: `Trellis/Presentation/Components/TaskRowView.swift`, `Trellis/Presentation/Views/TaskListView.swift` (pass `category`)
- Test: `TrellisTests/RowPresentationTests.swift`, add a capture to `TrellisTests/WindowCaptureTests.swift`

**Interfaces:**
- Consumes: Task 1 `category(for:)`.
- Produces:
  - `extension CategoryColor { var color: Color }`
  - `struct PriorityMark: View { let priority: TaskPriority }` with `static func symbol(for: TaskPriority) -> String?` and `static func label(for: TaskPriority) -> String?`
  - `struct CategoryDot: View { let color: CategoryColor }`
  - `TaskRowView` gains `var category: Category? = nil`
  - `static func TaskRowView.accessibilityValue(task:progress:category:) -> String`

- [ ] **Step 1: Write failing tests**

```swift
func test_prioritySymbol_matchesDesignSystem() {
    XCTAssertNil(PriorityMark.symbol(for: .none))
    XCTAssertEqual(PriorityMark.symbol(for: .low), "arrow.down")
    XCTAssertEqual(PriorityMark.symbol(for: .medium), "minus")
    XCTAssertEqual(PriorityMark.symbol(for: .high), "exclamationmark")
    XCTAssertEqual(PriorityMark.symbol(for: .urgent), "exclamationmark.2")
}
func test_categoryColor_mapsEveryCaseToSystemColor()   // all 12 cases, e.g. .indigo → Color.indigo
func test_accessibilityValue_includesPriorityAndCategory()
// "Not completed, High priority, Work" ; with progress: "…, subtasks done: 1 of 3, level 2" kept as today
```

- [ ] **Step 2: Run** — FAIL.
- [ ] **Step 3: Implement.** Dot sits in the title's `HStack` right after the title text (spacing `Tokens.space1 + 2`), hidden for nil category and for context-only rows it stays (dimmed with the row). Priority mark goes first in the trailing group, `.font(.system(size: 11, weight: .semibold))`, `allowsHitTesting(false)`. Use the `frontend-design` skill to check balance at depth 1–4 with a long title (title truncates; dot and mark never do).
- [ ] **Step 4: Add capture** `test_capture_rowIndicators` (dark and light): rows covering every priority, three categories, a long title, a completed task with a category. Run, copy `window-indicators-*.png` from `$TMPDIR/TrellisRenders/`, inspect: dot right after text, colours distinct in both schemes, nothing overlaps the ring.
- [ ] **Step 5: Run** full suite — PASS. **Commit** `feat(ui): priority mark and category dot on rows`.

### Task 3: Settings → Categories

**Files:**
- Create: `Trellis/Presentation/ViewModels/CategoriesSettingsModel.swift`, `Trellis/Presentation/Views/Settings/CategoriesSettingsView.swift`, `Trellis/Presentation/Views/Settings/SymbolPicker.swift`
- Modify: `Trellis/Presentation/Views/SettingsView.swift`, `Trellis/App/TrellisApp.swift`, `Trellis/Resources/Localizable.xcstrings`; move `SettingsView.swift` into `Views/Settings/`; `xcodegen generate`
- Test: `TrellisTests/CategoriesSettingsModelTests.swift`

**Interfaces:**
- Consumes: `TaskStore.mutateCategories`, `TaskStore.deleteCategory`, `TaskStore.tree.allTasks` (count assignments), `CategoryCatalog` methods.
- Produces (`@MainActor @Observable final class CategoriesSettingsModel`, `init(store: TaskStore)`):
  - `var categories: [Category]`
  - `private(set) var errorMessage: String?`
  - `@discardableResult func add() -> UUID?` — name from `nextNewName()`, symbol `"tag"`, colour cycling through `CategoryColor.allCases` by count
  - `func nextNewName() -> String` — "New category", then "New category 2", "New category 3", …
  - `func rename(_ id: UUID, to name: String) -> Bool` — false and `errorMessage` set on failure; catalog unchanged
  - `func setSymbol(_ id: UUID, _ symbol: String)`, `func setColor(_ id: UUID, _ color: CategoryColor)`
  - `func move(fromOffsets: IndexSet, toOffset: Int)` (SwiftUI `onMove` semantics → `CategoryCatalog.move(_:to:now:)`)
  - `func assignedTaskCount(_ id: UUID) -> Int` — all tasks incl. hidden and completed
  - `func delete(_ id: UUID)` — `store.deleteCategory`
  - `static let curatedSymbols: [String]` — 40 SF Symbols available on macOS 14 (include the 5 default symbols and `tag`)

- [ ] **Step 1: Write failing tests**

```swift
func test_add_twice_namesAreUnique()                    // "New category", "New category 2"
func test_rename_duplicateIgnoringCase_refusedWithMessage()  // "work" vs "Work" → false, "A category with this name already exists."
func test_rename_whitespace_refusedWithMessage()        // "  " → false, "Category names can't be empty."
func test_move_onMoveSemantics_renumbers()              // move offset 0 to 3 among 5 → order and sortIndex 0…4
func test_assignedTaskCount_includesHiddenAndCompleted()
func test_delete_uncategorizesTasks_andUndoRestores()   // delete Work; tasks' categoryID nil; store.undo() → back
func test_curatedSymbols_allExistOnThisSystem()         // NSImage(systemSymbolName:accessibilityDescription:) != nil
```

- [ ] **Step 2: Run** — FAIL.
- [ ] **Step 3: Implement the model.** Errors map `TaskTreeError.duplicateCategoryName` / `.emptyTitle` to the copy in Global Constraints (keep `TaskStore`'s own banner text unchanged; clear `store.lastError` the model caused so the popover doesn't show a Settings error).
- [ ] **Step 4: Implement the view** per `UI_DESIGN_SYSTEM.md` §4 "Settings window": `TabView` with a "Categories" tab (`Label("Categories", systemImage: "tag")`; keep the existing General placeholder tab first). `List` rows: colour `Menu` showing a 12 pt dot (items: the 12 colours, each a dot + capitalised name), symbol button opening `SymbolPicker` popover (6-column grid, selected symbol highlighted), `TextField` name committing on submit and focus loss (revert to stored name when `rename` returns false), `.onMove`. Footer `+` / `−` buttons (`−` disabled with no selection). `−` shows `.confirmationDialog` with the exact copy; n = 0 → no message. Error text below the list in `.red` `.callout`. `SettingsView(store:)`; `TrellisApp` passes the store when `.ready`, otherwise the tab shows "Categories are unavailable while your task data can't be opened." Window frame 460 × 360.
- [ ] **Step 5: Run** tests — PASS; build; open Settings by hand (⌘,) to check the List renders and reorders.
- [ ] **Step 6: Commit** `feat(settings): manage categories`.

### Task 4: Assigning from the context menu and the inline editor

**Files:**
- Create: `Trellis/Presentation/Components/AttributeMenus.swift`, `Trellis/Presentation/Components/TaskDetailsBar.swift`
- Modify: `Trellis/Presentation/Views/TaskListView.swift`
- Test: `TrellisTests/TaskListAttributeTests.swift` (menu model), window capture

**Interfaces:**
- Consumes: Task 1 intents, Task 2 `CategoryColor.color`, `CategoryDot`.
- Produces:
  - `struct PriorityMenuContent: View { let current: TaskPriority; let onPick: (TaskPriority) -> Void }` — a `Picker` (inline) over Urgent, High, Medium, Low, None with checkmark on `current`
  - `struct CategoryMenuContent: View { let categories: [Category]; let current: UUID?; let onPick: (UUID?) -> Void }` — "No category" first, then each category as coloured dot + name
  - `struct TaskDetailsBar: View` — "Priority" and "Category" `Menu`s (borderless, `.callout`) using the two contents above; shown under the notes box at `Tokens.titleX(forDepth:)`

- [ ] **Step 1: Spike (≤ 15 min, throwaway):** in the context menu, try a Finder-style row of colour circles: `Picker` with `.pickerStyle(.palette)` over categories, images `Image(systemName: "circle.fill").foregroundStyle(color)` with `.symbolRenderingMode(.palette)`. If the circles render in colour in both light and dark menus, keep the palette row (with "No category" as `circle.slash`) above a "Category ▸" submenu that names them; if menus draw them monochrome, use only the "Category ▸" submenu with names and a coloured dot made as a non-template `NSImage` (drawn once per colour). Record the outcome in `UI_DESIGN_SYSTEM.md` §5 Context menu.
- [ ] **Step 2: Write failing test** `test_categoryMenuItems_noneFirstThenCatalogOrder()` against a small pure helper `CategoryMenuContent.items(categories:) -> [(id: UUID?, title: String)]`.
- [ ] **Step 3: Implement.** Context menu order per `UI_DESIGN_SYSTEM.md` §5: Add subtask · Edit · Notes · Priority ▸ · Category ▸ · (Pin/Hide arrive in M7) · Indent · Outdent · Delete…. Notes editor area shows `TaskDetailsBar` beneath the `NotesEditor` for the open task. Menu picks call Task 1 intents and keep the notes editor open.
- [ ] **Step 4: Run** full suite — PASS; capture with the notes editor area is not possible offscreen (focus); verify by hand.
- [ ] **Step 5: Commit** `feat(ui): set priority and category from menus`.

### Task 5: Docs, contracts, manual checks

**Files:**
- Modify: `docs/BEHAVIOR_CONTRACTS.md` (BC-CAT-2/3/4 and BC-PRI-1 gain the new test names; BC-CAT-2 gains the Settings error copy), `docs/UI_DESIGN_SYSTEM.md` (dot position after the title, trailing order, spike outcome, Settings sizes), `docs/TESTING.md` (ML-13…ML-16 below), `README.md` feature table (Categories, Priority → available), `CHANGELOG.md` Unreleased, `docs/ROADMAP.md` (M5 done after merge).

Manual checks to add:

| # | How | Expected |
|---|---|---|
| ML-13 | Right-click a subtask → Category → Work; right-click its parent → Category → Ideas | Each row shows its own dot; the child keeps Work |
| ML-14 | Right-click → Priority → each level | Mark changes per design system; None shows nothing; VoiceOver reads "High priority" |
| ML-15 | ⌘, → Categories: add twice, rename one to "work" (case clash), reorder by drag, change colour and symbol | Second add is "New category 2"; clash shows the error and reverts; order and dot colours update in the popover at once |
| ML-16 | Delete a category used by 3 tasks (one hidden, one completed) → confirm; open popover; ⌘Z | Dialog says "3 tasks will become uncategorized."; dots disappear; ⌘Z restores category and dots |

- [ ] **Step 1:** Update docs as listed; contracts reference only tests that exist (`grep` each name).
- [ ] **Step 2:** Run package and app suites — both succeed.
- [ ] **Step 3: Commit** `docs: categories and priority`.
- [ ] **Step 4:** Hand the user ML-13…ML-16 to run by hand; fix, then finish the branch with `superpowers:finishing-a-development-branch`.
