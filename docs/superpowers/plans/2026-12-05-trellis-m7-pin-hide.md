# M7 Pinning and Hiding Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Pin tasks into a "Pinned" section at the top of the popover and hide tasks into a "Hidden tasks" area with Restore and Delete.

**Architecture:** The domain rules already exist and are tested (`TaskTree.setPinned`, `setHidden`, `isEffectivelyHidden`, `pinnedTasks()`, `hiddenRoots()`, `breadcrumb(for:)`, `visibleRows` excluding hidden). M7 adds `TaskListModel` intents and view state (`TaskListModel+Visibility.swift`) and three views: `PinnedSection`, `HiddenTasksView` and footer/details-bar/context-menu entries. Reminders and the menu bar count already ignore effectively hidden tasks (M6).

**Tech Stack:** Swift 6, SwiftUI, XCTest.

**Spec:** `docs/superpowers/specs/2026-11-19-trellis-design.md` (§7 Pinning, Hiding; §10 layout), `docs/BEHAVIOR_CONTRACTS.md` BC-PIN-1, BC-HIDE-1/2, `docs/UI_DESIGN_SYSTEM.md` (Pinned section, Hidden area, Context menu, Task editor).

## Global Constraints

- No new dependencies; no schema change (fields `pinnedAt`, `hiddenAt` exist since V1).
- Every change goes through `TaskStore.mutateTasks` (one undo step); setting the current value records nothing.
- Copy: "Pin", "Unpin", "Hide", "Restore", "Delete…", "Pinned", "Hidden tasks", "Hidden (N)", "Back", empty: "No hidden tasks. Hide a task from its menu to tuck it away here."
- Never log titles.

## Review Focus

1. Hiding the selected task, or the parent of the selected task, or a task whose notes/title/due editor is open: selection moves to the next visible row, typed text is kept, no editor is left open on an invisible row.
2. Hidden area keyboard: Escape returns to the list; ⌘N leaves the hidden area and starts a draft; row-only keys (Space, ⌫, ⌘D, ⌘I) never act on invisible rows while the hidden area shows.
3. Undo/redo of hide/restore/pin while either view is showing.
4. Deleting from the hidden area uses the existing confirmation for parents.
5. Context-only rows: Pin and Hide disabled (like Due date).

---

### Task 1: Model intents and view state

**Files:** Create `Trellis/Presentation/ViewModels/TaskListModel+Visibility.swift`; modify `TaskListModel.swift` (selection-off-branch helper shared with delete; `isShowingHidden`), `TaskListModel+Keyboard.swift`; test `TrellisTests/TaskListVisibilityTests.swift`.

**Produces:**
- `struct BreadcrumbRow: Identifiable, Equatable { let task: TaskItem; let breadcrumb: [String]; var id: UUID }`
- `var pinnedRows: [BreadcrumbRow]`, `var hiddenRows: [BreadcrumbRow]`, `var hiddenCount: Int`
- `func setPinned(_ id: UUID, _ pinned: Bool)`, `func hide(_ id: UUID)`, `func restore(_ id: UUID)`
- `private(set) var isShowingHidden: Bool`, `func showHidden()`, `func showList()`

Tests (all RED first):
- `test_pin_addsToPinnedRowsWithBreadcrumb_andIsUndoable`
- `test_pin_sameValue_recordsNoUndo` (pin twice → one undo step returns to unpinned)
- `test_hide_removesBranchFromRowsAndPinned_listsInHidden`
- `test_hide_selectedTask_movesSelectionToNextVisible`
- `test_hide_parentOfSelected_movesSelectionOffBranch`
- `test_hide_commitsOpenNotesAndClosesDueEditor`
- `test_restore_returnsTaskToRows_keepsIndependentlyHiddenChild`
- `test_showHidden_escapeReturnsToList`
- `test_showHidden_newTaskLeavesHiddenArea`
- `test_showHidden_rowKeysIgnored`
- `test_hiddenCount_countsOwnHiddenOnly`

### Task 2: Views

**Files:** Create `Trellis/Presentation/Components/PinnedSection.swift`, `Trellis/Presentation/Views/HiddenTasksView.swift`; modify `MenuBarContent.swift` (pinned section above the list, hidden area in place of the list, "Hidden (N)" footer button), `TaskListView.swift` (context menu Pin/Unpin, Hide; disabled on context rows), `TaskDetailsBar.swift` (Pin/Unpin and Hide buttons), `SettingsKeys.swift` (`pinnedCollapsed`). Test: `WindowCaptureTests.test_capture_pinnedAndHidden` (renders both; viewed by eye).

### Task 3: Docs

BC-PIN-1 / BC-HIDE-1/2 test lists and UI notes, BC-KEY-1 (Escape leaves the Hidden area), UI_DESIGN_SYSTEM (Pinned section, Hidden area, details bar), TESTING (ML-23..ML-26), README feature status, CHANGELOG, ROADMAP M7 done.
