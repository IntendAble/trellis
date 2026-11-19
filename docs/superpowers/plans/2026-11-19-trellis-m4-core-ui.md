# Trellis M4 — Core UI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the placeholder popover with the real task list: create, edit, nest, expand/collapse, complete, see progress, delete with confirmation and undo, reorder by keyboard and drag, quit safely.

**Architecture:** Views stay thin. A `@MainActor @Observable TaskListModel` (app target) owns UI state — selection, expansion, drafts, editing, pending delete — and turns intents and key commands into `TaskStore` calls. Pure logic that views need (drop target resolution, lattice geometry) lives in testable value types. Rendering follows `docs/UI_DESIGN_SYSTEM.md`.

**Tech Stack:** SwiftUI (macOS 14 APIs: `onKeyPress`, `focusable`, `draggable`/`dropDestination`, `ImageRenderer`), AppKit for termination, XCTest.

**Spec:** `docs/superpowers/specs/2026-11-19-trellis-design.md` (§8 behavior, §9 keyboard, §10 UI). Also binding: `docs/BEHAVIOR_CONTRACTS.md`, `docs/UI_DESIGN_SYSTEM.md`, ADR 0005 (MenuBarExtra `.window` accepted).

**Out of this plan (later milestones):** priority/category UI and indicators (M5), pin/hide UI and Hidden area (M6), search/filter/sort UI (M7), Settings content incl. Completed-tasks setting (M8), polish pass (M9). The M3 placeholder search field and shortcut probes are removed here; search returns in M7.

## Global Constraints

- All constraints of `docs/superpowers/plans/2026-11-19-trellis-foundation-core.md` § Global Constraints still apply (macOS 14, Swift 6 strict concurrency, zero warnings, no third-party deps, never log user content, Conventional Commits with the Co-Authored-By line, build/test commands).
- Business logic never in views: views call `TaskListModel` intents only; `TaskListModel` calls `TaskStore` only.
- Popover width 360 pt; list height grows to 560 pt total popover height, then scrolls.
- Tokens from `docs/UI_DESIGN_SYSTEM.md` §2 exactly: spacing 4/8/12/16, `indent` 18, `rowHeight` 28 min, growth `#3F7D58` light / `#6FBF8E` dark, selection radius 6, system accent for selection/controls.
- Copy (sentence case, exact strings): "New task", "Add subtask", "Edit", "Indent", "Outdent", "Delete…", "Delete", "Cancel", "Done", "Notes", "Quit Trellis", "Settings…", empty state "Nothing on your mind yet." + "Press ⌘N or click New task to add your first one.", delete prompt `Delete "‹title›" and N subtasks?` (plural via `^[\(n) subtask](inflect: true)`) with secondary "You can undo this with ⌘Z.".
- Shortcuts per spec §9; Tab/Shift+Tab/Space/Delete/Return act on rows only when no text field is focused.
- Use the project `frontend-design` skill for Tasks 6–7.

## Review Focus

1. **Drop onto own subtree or past depth 4** → no drop indicator, move rejected, tree unchanged. Test in Task 1.
2. **Deleting the selected task** → selection moves to the next visible row, else previous, else none; never points at a deleted id. Test in Task 4.
3. **Committing an empty draft or whitespace rename** → draft disappears with nothing created; rename reverts to old title; no error banner. Test in Task 3.
4. **Expansion state referencing deleted tasks after relaunch** → ignored, no crash, pruned on next save. Test in Task 2.
5. **Quit while a write is in flight** → app waits for the write before terminating. Test in Task 7.

---

## File Structure

```
Packages/TrellisCore/Sources/TrellisDomain/Services/TaskTree+Drop.swift      drop target resolution
Packages/TrellisCore/Tests/TrellisDomainTests/TaskTreeDropTests.swift
Trellis/Presentation/ViewModels/ExpansionStore.swift                          persisted expanded ids
Trellis/Presentation/ViewModels/TaskListModel.swift                           UI state + intents
Trellis/Presentation/ViewModels/TaskListModel+Keyboard.swift                  KeyCommand routing
Trellis/Presentation/ViewModels/LatticeLayout.swift                           guide geometry model
Trellis/Presentation/DesignSystem/Tokens.swift                                spacing, sizes, colors
Trellis/Resources/Assets.xcassets/Growth.colorset                             growth color light/dark
Trellis/Presentation/Components/TaskRowView.swift
Trellis/Presentation/Components/DraftRowView.swift
Trellis/Presentation/Components/ProgressRing.swift
Trellis/Presentation/Components/LatticeOverlay.swift
Trellis/Presentation/Components/NotesEditor.swift
Trellis/Presentation/Components/DeleteConfirmationBar.swift
Trellis/Presentation/Components/ErrorBanner.swift
Trellis/Presentation/Components/EmptyStateView.swift
Trellis/Presentation/Views/TaskListView.swift                                 list + keyboard + drag
Trellis/App/MenuBar/MenuBarContent.swift                                      header menu, list, footer
Trellis/App/AppDelegate.swift                                                 terminate after writes
TrellisTests/ExpansionStoreTests.swift  TrellisTests/TaskListModelTests.swift
TrellisTests/TaskListKeyboardTests.swift  TrellisTests/LatticeLayoutTests.swift
TrellisTests/RenderSnapshotTests.swift  TrellisTests/TerminationTests.swift
```

---

### Task 1: Drop target resolution (domain)

**Files:**
- Create: `Packages/TrellisCore/Sources/TrellisDomain/Services/TaskTree+Drop.swift`
- Test: `Packages/TrellisCore/Tests/TrellisDomainTests/TaskTreeDropTests.swift`

**Interfaces:**
- Consumes: `VisibleRow`, `TaskTree.canMove`, `ancestors(of:)`, `children(of:)`.
- Produces:
  ```swift
  public struct DropTarget: Equatable, Sendable { public let parentID: UUID?; public let index: Int }
  extension TaskTree {
      /// `insertionIndex` is a gap in `rows` (0...rows.count); `proposedDepth` comes from the pointer's x offset.
      public func dropTarget(moving id: UUID, rows: [VisibleRow], insertionIndex: Int, proposedDepth: Int) -> DropTarget?
  }
  ```
  Algorithm (standard outliner rule):
  1. Remove the moving task and its descendants from `rows`, adjusting `insertionIndex` for removed rows before it.
  2. `prev` = row before the gap (may be nil), `next` = row after the gap (may be nil).
  3. Allowed depth range: `minDepth = next?.depth ?? 1` (but at least 1), `maxDepth = (prev?.depth ?? 0) + 1`; if `prev` is collapsed with children, `maxDepth = prev.depth` (can't drop inside a collapsed branch). Clamp `proposedDepth` into the range; if range is empty return nil.
  4. Depth `d`: if `d == prev.depth + 1` → parent = `prev`, index = 0. Otherwise `s` = the ancestor-or-self of `prev` at depth `d`; parent = `s.parentID`; index = (position of `s` among parent's children with the moving id removed) + 1. With no `prev`: parent nil, index 0.
  5. Return nil if `!canMove(id, toParent: parent)`.
  The returned index uses `move(_:toParent:at:now:)` semantics (after removal).

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_drop_betweenRoots_reordersAtRoot()            // rows [A,B,C], move C to gap 1 depth 1 → (nil, 1)
  func test_drop_belowRowAtDeeperDepth_becomesFirstChild() // rows [A,B,C], move C to gap 2 at depth 2 → (B, 0)
  func test_drop_depthClampedToAllowedRange()              // proposedDepth 9 → clamps to prev.depth+1; proposedDepth 0 → next.depth
  func test_drop_afterNestedRow_shallowDepthTargetsAncestorLevel() // [P,[P1,[P1a]],Q] gap before Q, depth 1 → (nil, index after P)
  func test_drop_ontoOwnSubtree_returnsNil()               // [P,[P1]] expanded: moving P to the gap after P1 at depth 3 → nil (would nest under own child)
  func test_drop_exceedingDepth_returnsNil()               // moving a height-2 task under a depth-3 row → nil
  func test_drop_belowCollapsedParent_cannotNestInside()   // prev collapsed with children → max depth = prev.depth
  func test_drop_resultAppliesWithMove()                   // result fed to move(...) succeeds and yields expected order
  ```
- [ ] **Step 2: Run** `swift test --package-path Packages/TrellisCore --filter TaskTreeDropTests` → fails (missing API).
- [ ] **Step 3: Implement** `dropTarget` per the algorithm.
- [ ] **Step 4: Run** full package suite → pass.
- [ ] **Step 5: Commit** — `feat(domain): resolve drag-and-drop targets in the outline`

### Task 2: Expansion persistence and TaskListModel core

**Files:**
- Create: `Trellis/Presentation/ViewModels/ExpansionStore.swift`, `Trellis/Presentation/ViewModels/TaskListModel.swift`
- Modify: `Trellis/Presentation/ViewModels/SettingsKeys.swift` (add `expandedTaskIDs = "expandedTaskIDs"`)
- Test: `TrellisTests/ExpansionStoreTests.swift`, `TrellisTests/TaskListModelTests.swift`

**Interfaces:**
- Consumes: `TaskStore` (tree, mutateTasks, undo/redo, canUndo/canRedo, lastError), `TaskQuery`, `VisibleRow`.
- Produces:
  ```swift
  struct ExpansionStore {
      init(defaults: UserDefaults)
      func load() -> Set<UUID>                    // invalid strings ignored
      func save(_ ids: Set<UUID>)
  }
  @MainActor @Observable final class TaskListModel {
      init(store: TaskStore, expansion: ExpansionStore)
      private(set) var selection: UUID?
      private(set) var expanded: Set<UUID>
      var rows: [VisibleRow] { get }              // store.tree.visibleRows(query) with drafts not included
      var query: TaskQuery { get }                // expanded + alwaysVisible; other fields default until M7
      func select(_ id: UUID?)
      func toggleExpanded(_ id: UUID)
      func setExpanded(_ id: UUID, _ expanded: Bool)
      func moveSelection(by offset: Int)          // skips context rows; clamps at ends; selects first row if none
  }
  ```
  Expansion is saved on every change, pruned to ids present in `store.tree` at save time.

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_expansionStore_roundTripsAndIgnoresGarbage()      // save {a,b}; write ["x"] raw → load ignores "x"
  func test_expansion_referencingDeletedTasks_isPrunedOnSave() // load {deleted, live}; toggle live child → saved set == {live, ...} without deleted
  func test_rows_respectExpansion()                            // collapsed parent hides child; toggleExpanded shows it
  func test_expansion_persistsAcrossModels()                   // model A expands p; new model B on same defaults has p expanded
  func test_moveSelection_downUpAndClamps()                    // nil → first; down past end stays last; up past start stays first
  ```
- [ ] **Step 2: Run** `xcodebuild … test -only-testing:TrellisTests/ExpansionStoreTests -only-testing:TrellisTests/TaskListModelTests` → fail.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → pass.
- [ ] **Step 5: Commit** — `feat(ui): add task list model with selection and persisted expansion`

### Task 3: Drafts, renaming and notes

**Files:**
- Modify: `TaskListModel.swift`
- Test: `TrellisTests/TaskListModelTests.swift`

**Interfaces:**
- Produces:
  ```swift
  struct Draft: Equatable { let parentID: UUID?; var text: String }   // inside TaskListModel
  private(set) var draft: Draft?
  private(set) var editingTitleID: UUID?
  private(set) var notesEditorID: UUID?
  func beginRootDraft()                       // ⌘N / "New task": draft at root, appended after last root row
  func beginSubtaskDraft(under id: UUID)      // ⌘⇧N / "Add subtask": expands parent; no-op if !tree.canAddChild(to:)
  func updateDraft(_ text: String)
  func commitDraft()                          // creates task (TitleNormalizer); on success keeps a new empty draft with same parent and selects created task; empty → cancels
  func cancelDraft()
  func beginEditingTitle(_ id: UUID)
  func commitTitle(_ id: UUID, _ text: String) // empty/whitespace → revert silently (no lastError); else rename
  func cancelEditingTitle()
  func toggleNotesEditor(_ id: UUID)
  func commitNotes(_ id: UUID, _ text: String) // no-op when unchanged
  var draftRowIndex: Int? { get }             // where the view inserts the draft row: after parent's last visible descendant, or rows.count for root
  ```
  Created tasks are added to `query.alwaysVisible` (BC-CREATE-2); `alwaysVisible` clears when the popover closes (`popoverDidClose()` — add it here, called by the view in Task 7).

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_rootDraft_commitCreatesTaskAndStartsNextDraft()
  func test_subtaskDraft_expandsParentAndCreatesChild()
  func test_subtaskDraft_underLevel4_isNotStarted()
  func test_draft_emptyCommit_cancelsWithoutCreatingOrError()
  func test_draftRowIndex_followsParentsLastVisibleDescendant()
  func test_commitTitle_whitespace_revertsSilently()
  func test_commitTitle_renamesAndEndsEditing()
  func test_commitNotes_unchanged_isNoOp()                    // store.canUndo unchanged
  ```
- [ ] **Step 2: Run** → fail. **Step 3: Implement.** **Step 4: Run** → pass.
- [ ] **Step 5: Commit** — `feat(ui): add task drafts, inline renaming and notes`

### Task 4: Structure, completion, delete and key commands

**Files:**
- Modify: `TaskListModel.swift`
- Create: `Trellis/Presentation/ViewModels/TaskListModel+Keyboard.swift`
- Test: `TrellisTests/TaskListModelTests.swift`, `TrellisTests/TaskListKeyboardTests.swift`

**Interfaces:**
- Produces:
  ```swift
  struct PendingDelete: Equatable { let id: UUID; let title: String; let descendantCount: Int }
  private(set) var pendingDelete: PendingDelete?
  func toggleCompleted(_ id: UUID)
  func indent(_ id: UUID); func outdent(_ id: UUID)
  func canIndent(_ id: UUID) -> Bool; func canOutdent(_ id: UUID) -> Bool   // also false unless query.allowsStructuralEdits
  func requestDelete(_ id: UUID)       // leaf → deletes now; parent → sets pendingDelete
  func confirmDelete(); func cancelDelete()
  func undo(); func redo()             // forward to store
  func move(_ id: UUID, to target: DropTarget)
  enum KeyCommand: Equatable { case up, down, left, right, space, tab, shiftTab, returnKey, delete, escape, newTask, newSubtask, undo, redo }
  /// Returns true when handled. `textFieldFocused` gates tab/shiftTab/space/delete/returnKey/left/right.
  func handle(_ command: KeyCommand, textFieldFocused: Bool) -> Bool
  ```
  Rules: after a delete, selection → next visible row, else previous, else nil. `left` on an expanded row collapses; on a collapsed/leaf child selects its parent. `right` expands. `escape` cancels pending delete → cancels draft → cancels title edit; otherwise returns false (lets the popover close, ML-4). `returnKey` on a selected row begins title editing; while `pendingDelete` is set, `returnKey` confirms and `escape` cancels.

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_toggleCompleted_onlyThatTask()
  func test_indentOutdent_forwardToTreeAndKeepSelection()
  func test_requestDelete_leaf_deletesImmediately()
  func test_requestDelete_parent_needsConfirmation()          // pendingDelete.descendantCount == 3; tree unchanged until confirm
  func test_cancelDelete_keepsTree()
  func test_deleteSelected_movesSelectionToNextThenPrevious()
  func test_undoAfterConfirmedDelete_restoresBranch()
  func test_key_tabAndSpace_ignoredWhileTextFieldFocused()    // handle(.tab, true) == false, tree unchanged
  func test_key_tabIndents_shiftTabOutdents()
  func test_key_leftOnChild_selectsParent_rightExpands()
  func test_key_escape_cancelsInOrder_thenReturnsFalse()
  func test_key_return_confirmsPendingDelete()
  ```
- [ ] **Step 2: Run** → fail. **Step 3: Implement.** **Step 4: Run** → pass.
- [ ] **Step 5: Commit** — `feat(ui): add structure, completion, delete confirmation and key commands`

### Task 5: Lattice geometry

**Files:**
- Create: `Trellis/Presentation/ViewModels/LatticeLayout.swift`
- Test: `TrellisTests/LatticeLayoutTests.swift`

**Interfaces:**
- Produces:
  ```swift
  struct LatticeSegment: Equatable { let parentRow: Int; let lastRow: Int; let depth: Int; let fraction: Double; let isContext: Bool }
  enum LatticeLayout { static func segments(for rows: [VisibleRow]) -> [LatticeSegment] }
  ```
  One segment per expanded parent row with visible descendants: from its row to the index of its last visible descendant; `fraction = progress?.fraction ?? 0`; `isContext = row.isContextOnly` (drawn without growth, UI_DESIGN_SYSTEM §3).

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_segments_onlyForExpandedParentsWithVisibleChildren()
  func test_segment_spansToLastVisibleDescendant()   // P[A[A1], B] all expanded → P: 0..3, A: 1..2
  func test_segment_fractionMatchesProgress()
  ```
- [ ] **Step 2: Run** → fail. **Step 3: Implement.** **Step 4: Run** → pass.
- [ ] **Step 5: Commit** — `feat(ui): compute lattice guide segments`

### Task 6: Design tokens and components

**Files:**
- Create: `Trellis/Presentation/DesignSystem/Tokens.swift`, `Trellis/Resources/Assets.xcassets/Growth.colorset/Contents.json`, all files under `Trellis/Presentation/Components/` listed in File Structure
- Test: `TrellisTests/RenderSnapshotTests.swift`

**Interfaces:**
- Produces:
  ```swift
  enum Tokens { static let space1: CGFloat = 4, space2 = 8, space3 = 12, space4 = 16; static let indent: CGFloat = 18; static let rowHeight: CGFloat = 28; static let selectionRadius: CGFloat = 6; static let popoverWidth: CGFloat = 360; static let popoverMaxHeight: CGFloat = 560 }
  extension Color { static let growth: Color }          // Asset "Growth"
  struct TaskRowView: View { init(row: VisibleRow, isSelected: Bool, isEditing: Bool, onToggle: () -> Void, onCommitTitle: (String) -> Void, onCancelEdit: () -> Void, onDisclosure: () -> Void) }
  struct DraftRowView: View { init(depth: Int, text: Binding<String>, onCommit: () -> Void, onCancel: () -> Void) }
  struct ProgressRing: View { init(progress: TaskProgress) }   // 12 pt, lattice track, growth arc
  struct LatticeOverlay: View { init(segments: [LatticeSegment], rowFrames: [Int: CGRect]) }  // draws in a Canvas
  struct NotesEditor: View { init(notes: String, onCommit: (String) -> Void, onDone: () -> Void) }
  struct DeleteConfirmationBar: View { init(pending: TaskListModel.PendingDelete, onConfirm: () -> Void, onCancel: () -> Void) }
  struct ErrorBanner: View { init(message: String, onDismiss: () -> Void) }  // auto-dismiss after 6 s unless hovered
  struct EmptyStateView: View
  ```
  Row anatomy and states per UI_DESIGN_SYSTEM §5 (disclosure triangle or spacer, checkbox, title, progress ring when collapsed parent; completed = strikethrough + secondary; selected = accent highlight radius 6; leading inset `(depth − 1) × indent`). Accessibility label = title; value = completion + "N of M subtasks done" for parents. Animations respect Reduce Motion.
  **Ruling built into this plan:** delete confirmation is an inline bar replacing the footer, not a system alert — alerts/dialogs inside a `MenuBarExtra` window risk dismissing the popover. Update UI_DESIGN_SYSTEM §4 "Delete confirmation" accordingly in Task 9.

- [ ] **Step 1: Invoke the `frontend-design` skill**; re-read UI_DESIGN_SYSTEM §2–§5.
- [ ] **Step 2: Write render test** — `test_render_componentsInLightAndDark` uses `ImageRenderer` (scale 2) to render a fixed sample list (4 rows: expanded parent with completed child, collapsed parent with ring, selected row, draft row), the empty state, the delete bar and the error banner, each in light and dark (`.environment(\.colorScheme, …)`), writes PNGs to `FileManager.default.temporaryDirectory/TrellisRenders/`, and asserts each image is non-nil with width ≥ 360 pt. Run → fails (types missing).
- [ ] **Step 3: Implement** tokens, color asset, components.
- [ ] **Step 4: Run** render test → pass. **Open the PNGs and critique** against UI_DESIGN_SYSTEM (spacing, hierarchy, contrast in both modes, one memorable element); fix what reads generic; re-render.
- [ ] **Step 5: Commit** — `feat(ui): add design tokens and task list components`

### Task 7: Task list screen, popover integration, safe quit

**Files:**
- Create: `Trellis/Presentation/Views/TaskListView.swift`
- Modify: `Trellis/App/MenuBar/MenuBarContent.swift`, `Trellis/App/AppDelegate.swift`, `Trellis/App/TrellisApp.swift`
- Test: `TrellisTests/TerminationTests.swift`, render test addition

**Interfaces:**
- Consumes: Tasks 2–6.
- Produces:
  - `TaskListView(model: TaskListModel)`: `ScrollView` + `LazyVStack(spacing: 0)` of rows with the draft row inserted at `model.draftRowIndex`, row frames collected via anchor preferences for `LatticeOverlay`, `focusable()` list container with `.onKeyPress` mapping keys → `model.handle(_:textFieldFocused:)` (return `.ignored` when it returns false), context menu per row (Add subtask · Edit · Indent · Outdent · Delete…; unavailable items disabled), click selects, double-click edits title, inline `NotesEditor` under the row when `notesEditorID == row.id`.
  - `MenuBarContent`: header (glyph + "Trellis" + `Menu` with "Settings…" `SettingsLink` (⌘,) and "Quit Trellis" (⌘Q)), `ErrorBanner` bound to `store.lastError`, `TaskListView` or `EmptyStateView`, footer ("＋ New task" button) replaced by `DeleteConfirmationBar` while `pendingDelete != nil`. Max height 560 pt. Calls `model.popoverDidClose()` on `.onDisappear`.
  - Hidden `Button`s with `.keyboardShortcut` for ⌘N (`newTask`), ⌘⇧N (`newSubtask`), ⌘Z (`undo`), ⌘⇧Z (`redo`) routed through `model.handle`; ⌘Z/⌘⇧Z disabled while a text field is focused so the field's own undo applies.
  - `AppDelegate`: holds `weak var store: TaskStore?` (set from `TrellisApp` on `.ready`); `applicationShouldTerminate` returns `.terminateLater` when a store exists, awaits `store.persistenceIdle()`, then `NSApp.reply(toApplicationShouldTerminate: true)`.
  - `TrellisApp` creates one `TaskListModel` for the ready store (owned by the app, so state survives popover close — ML-6).

- [ ] **Step 1: Write failing test** `test_terminate_waitsForPendingWrites` — `AppDelegate` with a store whose `InMemoryRepository` apply is delayed via a new `applyDelay` hook; call the termination helper `AppDelegate.finishPendingWrites(then:)`; assert the completion runs only after the repository contains the write.
- [ ] **Step 2: Run** → fail. **Step 3: Implement** `TaskListView`, `MenuBarContent`, `AppDelegate`, `TrellisApp` changes; add the full-popover renders (empty and populated, light and dark) to the render test.
- [ ] **Step 4: Run** full app suite → pass; open the popover renders and critique.
- [ ] **Step 5: Manual check** — build, launch, run ML-1…ML-8 again (ML-6 now with a selected row and scrolled list) plus new **ML-9** (keyboard only: ⌘N type "A" Return type "B" Return Escape; select B, Tab → B under A; Space completes B; A's ring/guide shows 1 of 1; ⌘Z undoes), **ML-10** (delete a parent → bar appears with count; Cancel keeps; Delete removes; ⌘Z restores), **ML-11** (Quit Trellis from the header menu exits; relaunch shows the same tasks). Ask the human partner to run any check automation can't perform, and record results in `docs/TESTING.md`.
- [ ] **Step 6: Commit** — `feat(ui): ship the task list popover with keyboard control and safe quit`

### Task 8: Drag and drop

**Files:**
- Modify: `Trellis/Presentation/Views/TaskListView.swift`, `Trellis/Presentation/Components/TaskRowView.swift`

**Interfaces:**
- Consumes: Task 1 `dropTarget`, Task 4 `move(_:to:)`.
- Produces: rows `.draggable(row.id.uuidString)` only when `query.allowsStructuralEdits`; list-level `.dropDestination(for: String.self)` with `isTargeted` + location tracking: gap index from the pointer's y against row frames, `proposedDepth = 1 + Int((x − leadingInset) / Tokens.indent)`; an accent insertion line drawn at the resolved depth while `dropTarget` is non-nil, nothing when nil; on drop calls `model.move`.

- [ ] **Step 1: Implement** (logic is covered by Task 1 tests; this task is wiring).
- [ ] **Step 2: Run** full suite → pass.
- [ ] **Step 3: Manual check ML-12** — drag a root between two others (reorders); drag right under a row (nests); drag a parent onto its own child (no line, nothing happens); drag a 3-level branch under a level-2 row (no line). Record in `docs/TESTING.md`.
- [ ] **Step 4: Commit** — `feat(ui): reorder and nest tasks by drag and drop`

### Task 9: Docs for M4

**Files:**
- Modify: `README.md`, `CHANGELOG.md`, `docs/BEHAVIOR_CONTRACTS.md`, `docs/UI_DESIGN_SYSTEM.md`, `docs/TESTING.md`, `docs/ROADMAP.md`

- [ ] **Step 1: Update**
  - README Features table: mark Implemented — "Menu bar popover, no Dock icon", "Tasks with nested subtasks (up to 4 levels)", "Independent completion with parent progress", "Undo and redo", "Keyboard shortcuts" (note: search shortcut arrives with search). Everything else stays Planned. Status line unchanged (pre-alpha).
  - CHANGELOG Unreleased: user-visible list features, safe quit.
  - BEHAVIOR_CONTRACTS: replace "UI plan" markers that M4 covers with the test names from Tasks 2–4/7 or "Manual: ML-9…ML-12"; add BC-DEL-2 inline confirmation wording; BC-APP-1 quit waits for pending writes (`test_terminate_waitsForPendingWrites`).
  - UI_DESIGN_SYSTEM §4: delete confirmation is an inline bar (reason: dialogs in a menu bar window can dismiss it).
  - TESTING: add ML-9…ML-12 and the render test note (PNG output location).
  - ROADMAP: M4 done.
- [ ] **Step 2: Verify** contract test names exist: `for t in $(grep -o "test_[a-zA-Z0-9_]*" docs/BEHAVIOR_CONTRACTS.md | sort -u); do grep -rq "func $t" Packages TrellisTests || echo "missing $t"; done` → no output.
- [ ] **Step 3: Full verification** — `xcodegen generate && git diff --exit-code Trellis.xcodeproj && swift test --package-path Packages/TrellisCore && xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' test` → all green, zero warnings.
- [ ] **Step 4: Commit** — `docs: update docs for the core UI milestone`
