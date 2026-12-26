# Behavior contracts

**This document is the source of truth for how Trellis behaves.** Code, tests and other documents follow it. Changing a contract requires a note in the pull request explaining why.

Each contract lists preconditions, expected behavior, edge cases, failure behavior, persistence expectations, and the automated tests that pin it. Test names refer to XCTest methods in `TrellisDomainTests`, `TrellisPersistenceTests` or `TrellisTests`. "Manual: ML-n" refers to the checklist in [TESTING.md](TESTING.md).

Terms:

- **Depth**: root task = 1, its child = 2, and so on. Maximum 4.
- **Subtree height**: a task without children = 1; otherwise 1 + the tallest child's height.
- **Effectively hidden**: the task or any of its ancestors has its own hidden flag.
- **Context row**: a row shown only because a descendant matches the current filter; drawn dimmed.
- **Now**: the time of the user action (injected in tests).

---

## 1. Creation

### BC-CREATE-1 Title normalization

- **Preconditions:** a title string from the user (typed or pasted).
- **Behavior:** every run of whitespace (spaces, tabs, newlines) becomes a single space; leading and trailing whitespace is removed.
- **Edge cases:** whitespace-only input normalizes to nothing.
- **Failure:** nothing to create → `emptyTitle`; no record is created; in the UI, creation is silently cancelled.
- **Persistence:** only the normalized title is stored.
- **Tests:** `test_normalize_multilineAndPaddedTitle_collapsesWhitespace`, `test_create_emptyTitle_throwsEmptyTitle`.

### BC-CREATE-2 Create a root task

- **Preconditions:** none.
- **Behavior:** the task is appended after the existing roots (`sortIndex` = number of roots). Priority `none`, not completed, not pinned, not hidden, no notes, `createdAt` = `updatedAt` = now. If a single category filter is active in the UI, the task gets that category at creation time only. A new subtask gets its parent's category instead (BC-CAT-3).
- **Edge cases:** a task created while filters are active stays visible in the current view even if it does not match other filters, until the view changes (filter, search, or popover reopen) — see BC-FILTER-4.
- **Failure:** empty title → nothing created.
- **Persistence:** one record inserted in one transaction.
- **Tests:** `test_create_root_appendsAtEndOfRoots`, `test_rootDraft_commitCreatesTaskAndStartsNextDraft`, `test_draft_emptyCommit_cancelsWithoutCreatingOrError`, `test_draftRowIndex_followsParentsLastVisibleDescendant`, `test_newRootTask_getsSingleCategoryFilter` (root tasks only; a subtask takes its parent's category), `test_newSubtask_getsParentCategory`.

### BC-CREATE-3 Create a subtask

- **Preconditions:** the parent exists and has depth ≤ 3.
- **Behavior:** appended as the parent's last child; the parent expands in the UI.
- **Edge cases:** parent at depth 4 → "Add subtask" is unavailable (`canAddChild` is false).
- **Failure:** depth 4 parent → `maxDepthExceeded`; unknown parent → `notFound`; nothing created.
- **Persistence:** one record inserted.
- **Tests:** `test_subtaskDraft_underLevel4_isNotStarted`, `test_create_child_appendsAsLastChild`, `test_create_underLevel4_throwsMaxDepthExceeded`, `test_create_unknownParent_throwsNotFound`, `test_depthAndAncestors_fourLevelChain`.

## 2. Editing

### BC-EDIT-1 Rename

- **Preconditions:** task exists.
- **Behavior:** title replaced with the normalized new title; `updatedAt` = now; `createdAt` unchanged. In the UI, Return commits and Escape reverts.
- **Edge cases:** committing an empty or whitespace-only title keeps the previous title.
- **Failure:** `emptyTitle`; task unchanged.
- **Persistence:** one record updated.
- **Tests:** `test_rename_updatesTitleAndTimestamp`, `test_rename_toWhitespace_throwsAndKeepsTitle`, `test_commitTitle_whitespace_revertsSilently`, `test_commitTitle_renamesAndEndsEditing`.

### BC-EDIT-3 Typed text is kept
- **Behavior:** text being typed (a new task, a title, notes) is saved, not discarded, when another editor opens, when a row is clicked, when the draft's parent is collapsed, when the popover closes and before quitting. Escape on a new task keeps what was typed (an empty new task just closes); Escape while renaming restores the old title, which is the only way to throw typed text away. No editor stays open without keyboard focus. *(Changed 2026-11-28 after manual testing: Escape used to discard a typed new task, which surprised the user.)*
- **Tests:** `test_commitOpenEditors_savesDraftTitleAndNotes`, `test_startingAnotherEditor_keepsTypedWork`, `test_popoverDidClose_closesNotesAfterSaving`, `test_collapsingDraftParent_commitsDraft`, `test_terminate_savesOpenEditorsBeforeWaiting`, `test_focusTarget_followsWhatIsBeingEdited`, `test_commitDraft_nextDraftIsNewFocusTarget`, `test_escape_onDraftWithText_savesIt`; Manual: ML-9 (typing goes straight into a new task after ⌘N, also from an empty list).

### BC-EDIT-2 Notes

- **Preconditions:** task exists.
- **Behavior:** notes replaced (stored as entered; empty string means no notes); `updatedAt` = now.
- **Persistence:** one record updated.
- **UI:** rows with notes show a notes icon; rows without notes show nothing (add notes with ⌘I or the context menu). Clicking the icon, ⌘I or the context menu opens and closes the editor. Return in the editor starts a new line. The editor grows with its text (up to six lines) and saves when it closes: Escape, ⌘I, the icon, a click elsewhere, closing the popover or quitting. Empty notes remove the icon.
- **Tests:** `test_setNotes_storesNotesAndBumpsUpdatedAt`, `test_commitNotes_unchanged_isNoOp`.

## 3. Hierarchy

### BC-HIER-1 Move

- **Preconditions:** task exists; destination parent exists or is root; index within `0…count` of the destination siblings (counted after removing the task from its current place).
- **Behavior:** the task (with its whole subtree) gets the new parent and position. Every field other than `parentID`, `sortIndex` and the moved task's `updatedAt` is unchanged, including its id. Source and destination siblings are renumbered `0…n-1`.
- **Edge cases:** reordering within the same parent is a move with the same parent.
- **Failure (tree unchanged):** destination is the task itself or one of its descendants → `cycle`; `depth(destination) + subtreeHeight(task) > 4` → `maxDepthExceeded`; index out of range → `invalidIndex`; unknown ids → `notFound`.
- **Persistence:** moved task and renumbered siblings saved in one transaction.
- **Tests:** `test_move_betweenParents_preservesIdentityAndFields`, `test_move_renumbersSourceAndDestinationContiguously`, `test_move_reorderWithinSameParent`, `test_move_intoOwnDescendant_throwsCycle`, `test_move_ontoSelf_throwsCycle`, `test_move_subtreeTooDeep_throwsMaxDepthExceeded`, `test_move_invalidIndex_throws`.

### BC-HIER-2 Indent

- **Behavior:** the task becomes the last child of its previous sibling.
- **Failure:** first among its siblings → `noPreviousSibling`; would exceed depth 4 (checked with the task's subtree height) → `maxDepthExceeded`. `canIndent` reports both so the UI can disable the action.
- **Tests:** `test_indent_becomesLastChildOfPreviousSibling`, `test_indent_firstSibling_throwsNoPreviousSibling`, `test_indent_wouldExceedDepth_throwsAndCanIndentFalse`.

### BC-HIER-3 Outdent

- **Behavior:** the task becomes the next sibling of its current parent (inserted right after the parent).
- **Failure:** root task → `alreadyRoot`.
- **Tests:** `test_outdent_becomesNextSiblingOfParent`, `test_outdent_root_throwsAlreadyRoot`.

### BC-HIER-4 When structural edits are allowed

- **Behavior:** indent, outdent, drag reorder and drag reparent are available only in Custom sort with no active filter (category "All", no minimum priority, completion "Any") and no search. Otherwise they are disabled: Tab, Shift+Tab and Shift+↑/↓ show the hint "Switch to Custom order to rearrange" above the list (only when the sort, a filter or the search is the reason; in Custom order a move that isn't possible just does nothing) (it closes 6 s after the latest attempt, or when the sort or filters change), Indent/Outdent are disabled in the context menu, and drags show the not-allowed cursor. Add subtask stays available.
- **Tests:** `test_allowsStructuralEdits_onlyCustomUnfiltered`, `test_indentOutdent_forwardToTreeAndKeepSelection`, `test_key_tabIndents_shiftTabOutdents`; drag: `test_drop_betweenRoots_reordersAtRoot`, `test_drop_belowRowAtDeeperDepth_becomesFirstChild`, `test_drop_depthClampedToAllowedRange`, `test_drop_afterNestedRow_shallowDepthTargetsAncestorLevel`, `test_drop_ontoOwnSubtree_neverTargetsOwnBranch`, `test_drop_exceedingDepth_returnsNil`, `test_drop_belowCollapsedParent_cannotNestInside`, `test_drop_resultAppliesWithMove`, `test_move_toDropTarget`, `test_dropGap_usesNearestRealizedRow`, `test_sortedOrFiltered_blocksIndentWithHint`, `test_search_blocksStructuralEdits`, `test_tabInCustomOrder_withNothingToIndent_showsNoHint`, `test_rearrangeHint_eachPressRestartsItsTimer`; Manual: ML-12, ML-28.

### BC-HIER-5 Expand and collapse

- **Behavior:** children of a collapsed task are not shown. Expansion state is UI state, remembered per task id between launches, not stored in the task record. Creating a subtask expands its parent.
- **Tests:** `test_visibleRows_collapsedParentHidesChildren`, `test_visibleRows_expandedParentShowsChildrenWithDepth`, `test_rows_respectExpansion`, `test_expansion_persistsAcrossModels`, `test_expansion_referencingDeletedTasks_isPrunedOnSave`, `test_expansionStore_roundTripsAndIgnoresGarbage`, `test_subtaskDraft_expandsParentAndCreatesChild`.

## 4. Deletion and undo

### BC-DEL-1 Delete a task without subtasks

- **Behavior:** deleted immediately, no confirmation. Undo restores it.
- **Persistence:** one record deleted; siblings renumbered in the same transaction.
- **Tests:** `test_deleteSubtree_removesAllDescendantsAndRenumbersSiblings`.

### BC-DEL-2 Delete a task with subtasks

- **Preconditions:** the user confirms an inline bar (in place of the footer) reading "Delete "‹title›" and N subtasks?" where N counts descendants at all levels. Return confirms, Escape or Cancel cancels. (Inline rather than a system dialog: dialogs can dismiss the menu bar window.)
- **Behavior:** the task and all its descendants are deleted together; former siblings are renumbered.
- **Edge cases:** pinned or hidden tasks inside the branch are deleted too and disappear from the pinned section and Hidden area. Cancelling the dialog changes nothing.
- **Failure:** a write failure follows BC-STORE-3 (nothing is lost from storage).
- **Persistence:** all deletions in one transaction.
- **Tests:** `test_descendantCount_countsAllLevels`, `test_deleteSubtree_removesAllDescendantsAndRenumbersSiblings`, `test_deleteSubtree_singleTransaction`, `test_requestDelete_leaf_deletesImmediately`, `test_subtaskDraft_cancelsPendingDelete`, `test_requestDelete_parent_needsConfirmation`, `test_cancelDelete_keepsTree`, `test_key_return_confirmsPendingDelete`, `test_deleteSelected_movesSelectionToNextThenPrevious`, `test_undoAfterConfirmedDelete_restoresBranch`; Manual: ML-10.

### BC-DEL-3 Restore a deleted branch

- **Behavior:** re-inserts every deleted task with its original id and fields. The branch returns to its original parent at `min(original index, current sibling count)`; siblings are renumbered.
- **Edge cases:** original parent no longer exists, or the branch no longer fits under it within depth 4 → restored as a root.
- **Failure:** an id in the branch already exists → `invalidIndex`; tree unchanged.
- **Tests:** `test_deleteThenRestore_returnsIdenticalTree`, `test_restore_afterSiblingsChanged_clampsIndex`, `test_restore_whenParentGone_restoresAsRoot`, `test_restore_whenNoLongerFitsUnderParent_restoresAsRoot`, `test_restore_idCollision_throwsAndKeepsTree`.

### BC-UNDO-1 Undo and redo

- **Behavior:** every successful task or category change can be undone (Cmd+Z) and redone (Cmd+Shift+Z): create, rename, notes, move, indent, outdent, reorder, complete, priority, category, pin, hide, restore, delete, and category add/edit/reorder/delete. Up to 50 steps. History survives closing and reopening the popover and is cleared on quit. A new change clears the redo history. Inside an active text field, the field's own undo applies first.
- **Edge cases:** a change rejected by a domain rule records no history. A write failure clears all history (BC-STORE-3).
- **Persistence:** undo and redo write the difference between the current and target state: category changes first, then task changes, each as one transaction (usually only one of them is non-empty).
- **Tests:** `test_history_undoRedoRoundTrip`, `test_history_recordClearsRedo`, `test_history_dropsOldestBeyondLimit`, `test_store_undoDeleteSubtree_restoresIdsAndPositions`, `test_store_undoRedoRename_persists`, `test_store_failedDomainEdit_recordsNoHistory`, `test_store_persistFailure_clearsHistory`.

## 5. Completion and progress

### BC-DONE-1 Toggle completion

- **Behavior:** sets `isCompleted`; `completedAt` = now when completing, `nil` when reopening; `updatedAt` = now. No other task changes: completing a parent does not complete its children, reopening a parent does not reopen them, and completing all children does not complete the parent.
- **Tests:** `test_setCompleted_setsAndClearsCompletedAt`, `test_completeParent_doesNotCompleteChildren`, `test_reopenParent_doesNotReopenChildren`, `test_toggleCompleted_onlyThatTask`.

### BC-PROG-1 Progress

- **Behavior:** for a task with at least one descendant, progress = completed descendants ÷ all descendants, counting every level below it. The task's own completion is not counted. Hidden descendants are counted. A task without descendants has no progress (no indicator). Progress is derived on every change and never stored, so it is correct after moves, deletes and restores.
- **Example:** `P[A✓[A1✓, A2], B]` → P shows 2 of 4.
- **Tests:** `test_progress_countsAllDescendantLevels`, `test_progress_childless_isNil`, `test_progress_ignoresParentsOwnCompletion`, `test_progress_includesHiddenDescendants`, `test_progress_recalculatesAfterMove`, `test_segments_onlyForExpandedParentsWithVisibleChildren`, `test_segment_spansToLastVisibleDescendant`, `test_segment_fractionMatchesProgress`, `test_segment_branchesMarkCompletedDirectChildren`.

### BC-DONE-2 Completed task display

- **Preconditions:** Settings → General → Completed tasks: *Show in place* (default) or *Hide*.
- **Behavior:** *Show in place*: completed tasks stay at their position, struck through and dimmed. *Hide*: a completed task is left out of the main list and pinned section only once its whole top-level task is done (user request, 2026-12-06): completed subtasks of an open top-level task stay in place, struck through, so the work around them stays readable. A completed task that still has open descendants stays as a dimmed context row. The footer shows "N completed"; clicking it reveals them until the popover closes.
- **Edge cases:** completed tasks count toward progress in both modes. The popover's completion filter overrides the setting while it is not "Any" (BC-FILTER-3).
- **UI:** in Hide mode the footer shows "N completed" (N = completed tasks the list leaves out, computed with the same rules as the list) when N > 0 and Show is "All tasks"; clicking it shows them and the button becomes "Hide completed" until clicked again or the popover closes. Hide mode also leaves completed tasks out of the Pinned section unless revealed or Show isn't "All tasks" (the pinned list is flat, so the open-subtask exception doesn't apply there). A task created in this popover session stays visible despite filters, but Hide mode still applies once it is completed. Changing the setting ends a reveal. A top-level task completed in Hide mode stays on screen with its branch, struck through, for 0.6 s, then leaves (a completed subtask under an open top-level task doesn't leave, so there is no pause) (with Reduce Motion the pause stays and only the animation is dropped); the selection moves on when it leaves (or when the popover closes first). The Pinned section keeps it for the same moment. Completing it again during the pause starts a fresh pause. Completing the selected task in Hide mode moves the selection to the next row. The popover follows a change of the setting at once, and re-reads it each time it opens.
- **Tests:** `test_completedDisplayHide_hidesCompletedLeaves`, `test_completedDisplayHide_keepsCompletedParentWithOpenChildAsContext`, `test_completedDisplayHide_revealShowsCompleted`, `test_hiddenCompletedCount_countsSuppressedCompleted`, `test_hiddenCompletedCount_skipsCompletedShownAsContext`, `test_completedHide_keepsCompletedSubtasksUntilTheTopLevelTaskIsDone`, `test_completedHide_lingeringTopLevelTaskKeepsItsBranch`, `test_completedHide_subtaskStaysWhileTopLevelTaskIsOpen`, `test_hiddenCompletedCount_matchesWhatIsOffScreen`, `test_completedHide_appliesToTasksKeptVisibleThisSession`, `test_completedHide_lingeringTaskStaysUntilReleased`, `test_completedHide_leavesCompletedOut_footerCountRevealsUntilClose`, `test_completedShowInPlace_hasNoFooterCount`, `test_completedHide_completingSelectedTaskMovesSelection`, `test_completedHide_pinnedSectionLeavesOutCompleted`, `test_completedDisplay_loadsFromSettings`, `test_completedHide_newTaskCompletedLeavesListAndMovesSelection`, `test_completedHide_completionFilterOverridesForPinned`, `test_changingCompletedDisplay_endsReveal`, `test_syncSettings_picksUpChangeMadeInSettingsWindow`, `test_completedHide_rowLingersThenLeaves_selectionMovesAfter`, `test_completedHide_reopeningWhileLingering_keepsRow`, `test_popoverCloseDuringLinger_dropsSelectionOfLeavingRow`, `test_pinnedRow_lingersLikeTheList`, `test_rapidToggle_secondCompletionGetsItsFullLinger`; Manual: ML-32, ML-34.

## 6. Categories

### BC-CAT-1 Default categories

- **Behavior:** on first launch only, Trellis creates, in order: Personal (`person`, blue), Work (`briefcase`, indigo), Projects (`folder`, orange), Learning (`book`, green), Ideas (`lightbulb`, yellow), named in the app's language at that moment (BC-I18N-1). Existing users keep their stored names after an update or a language change. If the user later deletes all categories, they are not recreated. Loading twice at the same time (for example, opening the popover twice during the first launch) still seeds once.
- **Tests:** `test_catalog_defaults_matchSpec`, `test_defaults_useGivenNames`, `test_firstLaunchSeeding_usesAppLanguageNames`, `test_load_firstLaunch_seedsDefaultCategoriesOnce`, `test_load_concurrentCalls_seedCategoriesOnce`.

### BC-CAT-2 Create, rename, change icon or color, reorder

- **Behavior:** names are normalized like titles and must be unique ignoring case. New categories go last. Reordering renumbers `sortIndex` `0…n-1`. Every change bumps that category's `updatedAt`.
- **UI:** Settings → Categories. "+" adds "New category" (then "New category 2", "New category 3", …) at the end with the `tag` symbol and the next colour. Names are edited in place and saved on Return, when the field loses focus, or when Settings closes, or when Trellis quits while Settings is open (`test_terminate_savesCategoryNameBeingTypedInSettings`); the field then shows the stored (normalized) name. Colour and icon are chosen from popovers (12 Finder-style circles; 40 curated symbols). Rows reorder by drag.
- **Failure:** empty name → `emptyTitle`; duplicate name → `duplicateCategoryName`; unknown id → `categoryNotFound`. Nothing changes. In Settings the name field reverts and the tab shows "Category names can't be empty." or "A category with this name already exists."; the popover's error banner is not used.
- **Tests:** `test_catalog_addDuplicateNameCaseInsensitive_throws`, `test_catalog_renameAndReorder_renumbersSortIndex`, `test_categories_applyAndFetch_preserveOrder`, `test_add_twice_namesAreUnique`, `test_rename_duplicateIgnoringCase_refusedWithMessage`, `test_rename_whitespace_refusedWithMessage`, `test_move_onMoveSemantics_renumbers`, `test_setColorAndSymbol_update`, `test_commitPendingNames_savesTypedNamesWhenSettingsClose`, `test_commitName_refused_revertsField`, `test_commitName_normalizesToSame_showsStoredName`.

### BC-CAT-3 Assign a category

- **Behavior:** every task, nested or not, has an optional category. Setting a task's category (or "No category") sets the same on every subtask under it, hidden and completed ones included, as one undo step; choosing the category the task already has still applies it to subtasks that differ. A subtask can then be given its own category, which doesn't change its parent. A new subtask starts with its parent's category; moving or indenting a task keeps its category. Changed 2026-12-07 at the user's request (before, subtasks never inherited). Set from the row's context menu (Category ▸, "No category" first), the details bar under the notes box, or (added 2026-12-08 at the user's request) three quicker ways: **the dot** — the row's category column is a button opening the same menu; a task without a category shows an empty circle there while hovered or selected; in the Checkbox and Bar styles the button appears only while hovered or selected; not on context-only rows or while renaming; **⌥1…⌥9 / ⌥0** — with the list focused, the selected on-screen task gets the nth category in Settings order (a number past the last category does nothing) or no category; never while typing in any field, searching or in Hidden tasks, so ⌥ still types ¡™£; **#Name in a title** — when a task is created or renamed, `#` at the start or after a space, followed by a category's name (ignoring case) and then the end, a space or sentence punctuation (`. , ; : ! ? ) ] }` and closing quotes; `-`, `'`, `/`, `_`, `#`, `@` continue the word, so `#work-log` is text), sets that category and is removed with the space before it ("Call Sam #work." → "Call Sam."); the longest name wins, the last tag wins, text matching no category (`C#`, `#1`, `Issue #42`, `a#Work`) and a title that is only tags stay as typed; a tag beats the parent's category and the category filter; rename and category are one undo step; on rename, a tag already in the old title stays text (fixing a typo never recategorizes a task); tags are ignored on context-only rows. While a `#tag` is being typed at the end of the text, up to five matching categories show as chips under the row; a click or Tab completes the first as "#Name " (Tab otherwise keeps its usual job). Menus don't show the ⌥ keys (inline menu pickers can't); Settings → Shortcuts lists them. Rows show the category colour in the style chosen in Settings → General → "Category colour" (user request, 2026-12-04): Dot at the right (default; a 7-pt dot in a column reserved on every row, so dots line up), Checkbox colour (the checkbox ring and check take the colour), or Bar at the left (a 3-pt bar at the row's left edge). A task whose category no longer exists shows no colour and its menus check "No category". On context-only rows (dimmed ancestors shown under filters) the change is refused, like completion, and the menus are disabled (`test_contextOnlyRow_refusesCompletionPriorityAndCategory`).
- **Tests:** `test_parse_tagAtEnd_setsCategoryAndRemovesTag`, `test_parse_noMatch_keepsTextExactly`, `test_parse_severalTags_lastWinsAllRemoved`, `test_parse_onlyTag_leavesTextAlone`, `test_parse_tagFollowedByWordPunctuation_noMatch` (and the rest of `CategoryTagTests`), `test_rename_tagAlreadyInOldTitle_isLeftAlone`, `test_key_optionDigit_noCategories_doesNothing`, `test_categoryButton_hitAreaIsAtLeast16pt`, `test_draftWithTag_getsCategory_overParentAndFilter`, `test_renameWithTag_setsTaskAndSubtasks_oneUndoStep`, `test_renameSameTitlePlusTag_stillSetsCategory`, `test_tagForDeletedCategory_keepsTextAsTyped`, `test_tagSuggestions_followDraftText_andAcceptCompletes`, `test_tagSuggestions_followEditingTitle_tabAcceptsFirst`, `test_acceptFirstTagSuggestion_noSuggestions_returnsFalse`, `test_key_optionDigit_setsCategoryInSettingsOrder_andSubtasks`, `test_key_optionZero_clearsCategory`, `test_key_optionDigitBeyondCategories_doesNothing`, `test_key_optionDigit_ignoredWhileTextFieldFocused_andOnContextOnlyRow`, `test_categoryButtonState_coversStylesHoverAndContextOnly`, `test_setCategory_appliesToEverySubtask_includingHiddenAndCompleted`, `test_setCategory_onSubtask_leavesParentAndUnchangedTasksAlone`, `test_setCategory_subtasksGetSameCategory_inOneUndoStep`, `test_setCategory_parentAlreadyHasIt_stillAppliesToSubtasks`, `test_newSubtask_getsParentCategory`, `test_setCategory_nilClearsAssignment`, `test_categoryFor_missingCategory_returnsNil`, `test_categoryMenuItems_noneFirstThenCatalogOrder`, `test_categoryMenuSelection_missingCategory_isNoCategory`, `test_style_defaultsToTrailingDot`, `test_style_readsSavedAndIgnoresGarbage`, `test_style_order_matchesSettingsPicker`.

### BC-CAT-4 Delete a category

- **Preconditions:** the user confirms "Delete "‹name›"? N tasks will become uncategorized." (no dialog text about tasks when N = 0).
- **Behavior:** the category is removed; every task assigned to it — including hidden and completed tasks — becomes uncategorized. No task is deleted.
- **Persistence:** the category deletion and all task updates happen in one transaction.
- **UI:** Settings → Categories, "−" with a category selected; a confirmation dialog with "Delete" and "Cancel". Undo (⌘Z in the popover) restores the category and its assignments.
- **Tests:** `test_clearCategory_unassignsAllIncludingHiddenAndCompleted`, `test_deleteCategory_clearsAssignmentsAtomically`, `test_deleteCategory_clearsTasksInOneRepositoryCall`, `test_assignedTaskCount_includesHiddenAndCompleted`, `test_delete_uncategorizesTasks_andUndoRestores`.

## 7. Priority

### BC-PRI-1 Priority levels

- **Behavior:** None (default), Low, Medium, High, Urgent. Changing priority affects only that task. Indicators appear only for Low and above, Urgent most prominent.
- **UI:** set from the context menu (Priority ▸, Urgent first) or the details bar under the notes box. Setting the current value records no undo step. On context-only rows (dimmed ancestors shown under filters) the change is refused, like completion, and the menus are disabled (`test_contextOnlyRow_refusesCompletionPriorityAndCategory`).
- **Tests:** `test_setPriority_changesOnlyThatTask`, `test_setPriority_changesOnlyThatTaskAndIsUndoable`, `test_setPriority_sameValue_recordsNoUndoStep`, `test_priorityMenuOrder_urgentFirst`, `test_prioritySymbol_matchesDesignSystem`, `test_priorityLabel_namesLevel`, `test_accessibilityValue_includesPriorityAndCategory`.

### BC-PRI-2 Priority sort order

- **Behavior:** Urgent, High, Medium, Low, None; ties keep custom order. Applies within each group of siblings.
- **Tests:** `test_sortPriority_ordersUrgentToNoneWithinSiblingsOnly`.

## 7a. Due dates and reminders

### BC-DUE-1 Set and remove a due date

- **Behavior:** a task may have one due date: a calendar day (`.day`, always a Gregorian day, independent of time zone and of the user's calendar setting, which only affects display) or a day and time (`.moment`, an absolute instant). Setting, changing or removing it affects only that task (subtasks never inherit it) and is one undo step; setting the current value records nothing. Completing a task keeps its date. An impossible day (February 30th) is rejected with "That date doesn't exist. Pick another day." The popover applies its change when it closes (Done, a quick button, a click outside); Escape closes it without a change. For a task without a date it starts on today (next full hour when Add time is turned on; at 23:xx, 23:59 today).
- **UI:** the row shows the date as a label after the priority mark; without a date, a calendar button appears while the row is hovered or selected. Clicking either, ⌘D on the selected row, or the context menu's "Due date…" opens a popover with Today, Tomorrow, Next week (today + 7 days), a calendar, an "Add time" switch with a time picker, and "Remove date" (when a date is set). The popover starts at the task's date, or today at the next whole hour (time off) for a task without one. Its change applies once, when it closes (Done, a quick button, click outside); closing without touching anything changes nothing. Context-only rows can't open it.
- **Tests:** `test_setDue_setsAndClears_updatesTimestamp`, `test_setDue_doesNotTouchSubtasks`, `test_setDue_invalidDay_throws`, `test_completing_keepsDue`, `test_setDue_recordsOneUndoStep`, `test_setDue_sameValue_noUndo`, `test_finishDueEditor_appliesResult`, `test_editDueKey_opensEditorForSelection`, `test_editDueKey_noSelection_ignored`, `test_editDueKey_whileTyping_ignored`, `test_dueDraft_*`, `test_dueDraft_lateEvening_defaultsToToday`, `test_dueDraft_lateEvening_withTime_isNotAlreadyOverdue`; Manual: ML-17.

### BC-DUE-2 Due status and label

- **Behavior:** a `.moment` is overdue once its instant has passed and "today" when it falls on the current local day. A `.day` is "today" on that day and overdue only after the day ends. The label reads Today / Tomorrow / Yesterday, the weekday name within the next 6 days, else "12 Dec" ("12 Dec 2027" in another year); timed dates add the local short time ("Today 17:00"). Red when overdue and not completed; tertiary when completed; secondary otherwise. VoiceOver adds "due ‹full date›" and "overdue".
- **Tests:** `test_dueStatus_moment`, `test_dueStatus_day_notOverdueUntilDayEnds`, `test_dueStatus_day_independentOfTimeZone`, `test_label_*`, `test_accessibility_fullDateAndOverdue`, `test_accessibilityValue_includesDueAndOverdue`.

### BC-DUE-3 Menu bar count

- **Behavior:** a number next to the menu bar icon. Settings → General → "Menu bar count": Due today and overdue (default) counts active tasks (not completed, not effectively hidden) with status today or overdue; All open tasks counts active tasks; Off shows nothing. A count of 0 shows no number. It and the row labels update on every change, at midnight, after clock or time zone changes and after the Mac wakes.
- **Tests:** `test_menuBarCount_*`, `test_countText_*`, `test_dayClock_refreshesOnDayChange`; Manual: ML-18.

### BC-REM-1 Reminders follow the tasks

- **Behavior:** Settings → Notifications holds one set of rules for every dated task: Reminders on/off (on), up to three reminders (None, At due time, 5/15/30 minutes, 1 hour, 1 day, 2 days, 1 week before; default At due time), the time date-only tasks remind at (09:00 local), the sound (None, Default, Chime, Pluck, Bell; Default), and whether titles show (on; off shows "A task is due" and no breadcrumb). Each active dated task gets one local notification per distinct reminder whose time is still in the future, soonest first, at most 64 in total minus pending snoozes. The pending set is recomputed and diffed after every change to tasks or settings, on launch, at midnight, after wake and after clock or time zone changes, so undo, redo, completing, hiding (also via an ancestor) and deleting all take effect. A timed task's reminder is fixed to its instant (it fires at the right moment even if the time zone changes while Trellis isn't running); a date-only task's reminder follows the Mac's local time. Granting permission (in the prompt or later in System Settings) schedules anything that couldn't be scheduled before. Notifications already shown for tasks that are no longer active are removed from Notification Center. Reminder text: the title (or "A task is due"), then "Due today at 17:00"-style wording relative to when it fires, plus the parent breadcrumb for nested tasks when titles show. Nothing is logged but counts.
- **Tests:** `test_plan_*`, `test_rules_effectiveOffsets_dedupes`, `test_preferences_*`, `test_reconcile_*`, `test_sentence_relativeToFireDate`; Manual: ML-19, ML-20.

### BC-REM-2 Notification actions

- **Behavior:** each reminder offers **Mark done** (completes the task as an undoable change through the list, so the selection and an open editor follow a row that leaves the view; a completed task stays completed; if Trellis is reloading after a failed save, the action waits and is applied afterwards) and **Snooze 10 min** (one more notification 10 minutes later; changing or removing the date, completing, hiding or deleting the task drops it; turning reminders off drops it too). Clicking the notification ends any search, leaves the Hidden area, selects the task, expands its ancestors and opens the popover. Actions that arrive before the task data has loaded wait and then apply; actions for a task that no longer exists do nothing.
- **Tests:** `test_completeFromReminder_keepsListBookkeeping`, `test_reveal_leavesSearchAndHiddenArea`, `test_action_*`, `test_reveal_selectsAndExpandsAncestors`, `test_reconcile_dueChanged_dropsSnooze`, `test_reconcile_inactiveTask_removesDueAndSnooze`, `test_reconcile_disabled_removesAll`; Manual: ML-21.

### BC-REM-3 Permission

- **Behavior:** Trellis asks for notification permission the first time a due date is set, and only while macOS hasn't recorded an answer; never at launch. If it is refused, dates, labels and the count still work; only Settings → Notifications shows "Not allowed" with an "Open System Settings" button.
- **Tests:** `test_firstDueDate_requestsPermissionOnlyWhenNotDetermined`; Manual: ML-20.

## 8. Pinning

### BC-PIN-1 Pin and unpin

- **Behavior:** pinning sets `pinnedAt` = now; pinning an already pinned task keeps its original `pinnedAt`. Unpinning clears it. The pinned section lists pinned tasks that are not effectively hidden, oldest pin first, with a breadcrumb of ancestor titles for nested tasks. The section shows the same task records as the tree — edits anywhere show everywhere — and pinned tasks still appear in their normal place. Category, priority and completion filters do not apply to the section; during search it is replaced by results. There is no separate "pinned only" filter.
- **UI:** Pin / Unpin in the row's context menu and under the notes box (disabled on context-only rows). The section sits between the header and the list, titled "Pinned" with a collapse chevron (remembered), and scrolls on its own past about five tasks. Each row has a checkbox, the title, the breadcrumb, priority and due date; clicking it expands the task's ancestors, selects it in the list and scrolls to it (also when it was already selected). Pinning the current value records no undo step.
- **Tests:** `test_pin_nestedTask_keepsIdentityAndShowsBreadcrumb`, `test_pinTwice_keepsOriginalPinnedAt`, `test_pinnedTasks_excludesEffectivelyHidden`, `test_editPinnedTask_updatesSameRecord`, `test_pin_addsToPinnedRowsWithBreadcrumb_andIsUndoable`, `test_pin_sameValue_recordsNoUndo`, `test_reveal_requestsScrollEvenWhenAlreadySelected`; Manual: ML-23.

## 9. Hiding

### BC-HIDE-1 Hide and restore

- **Behavior:** hiding sets the task's own `hiddenAt` = now (kept if already hidden). An effectively hidden task is excluded from the main list, the pinned section and normal search. Restoring clears only that task's own flag: a descendant hidden on its own stays hidden.
- **UI:** Hide in the row's context menu and under the notes box (disabled on context-only rows). Hiding keeps any typed text, closes the due date popover, and moves the selection to the next visible row (else the previous; the nearest visible ancestor when the task sits under a collapsed parent) when the selected task is in the hidden branch. An undo or redo that hides the selected task (or one being edited) clears that selection or editor. It is one undo step; reminders and the menu bar count drop the branch (BC-REM-1, BC-DUE-3).
- **Tests:** `test_hideParent_hidesWholeSubtree`, `test_unhideParent_keepsIndependentlyHiddenChildHidden`, `test_visibleRows_excludesEffectivelyHidden`, `test_hide_removesBranchFromRowsAndPinned_listsInHidden`, `test_hide_selectedTask_movesSelectionToNextVisible`, `test_hide_parentOfSelected_movesSelectionOffBranch`, `test_hide_commitsOpenNotesAndClosesDueEditor`, `test_restore_returnsTaskToRows_keepsIndependentlyHiddenChild`, `test_redoHide_selectedTask_clearsSelectionAndEditors`, `test_undoRestore_selectedTask_clearsSelection`, `test_hide_underCollapsedParent_selectsNearestVisibleAncestor`, `test_hide_draftUnderHiddenBranch_keepsTypedTask`; Manual: ML-24.

### BC-HIDE-2 Hidden area

- **Behavior:** lists tasks with their own hidden flag (not their descendants), most recently hidden first, each with a breadcrumb and the actions Restore and Delete… (Delete follows BC-DEL-1/2). Hidden tasks still count toward their ancestors' progress.
- **UI:** the footer shows "Hidden (N)" (N = tasks with their own hidden flag) when N > 0; it opens "Hidden tasks" in place of the pinned section and list, with a Back button. Escape (or Back, or closing the popover) returns to the list; Escape cancels a pending delete first, and Back, ⌘N, undo and redo drop it. ⌘N leaves the area and starts a new task; ⌘Z/⌘⇧Z work; other row keys do nothing there. Empty: "No hidden tasks. Hide a task from its menu to tuck it away here."
- **Tests:** `test_hiddenRoots_listsOnlyOwnHidden_newestFirst`, `test_progress_includesHiddenDescendants`, `test_hiddenCount_countsOwnHiddenOnly`, `test_showHidden_escapeReturnsToList`, `test_showHidden_newTaskLeavesHiddenArea`, `test_showHidden_rowKeysIgnored`, `test_showHidden_commitsOpenEditors`, `test_popoverClose_returnsToList`, `test_showHidden_navigationKeysIgnored`, `test_pendingDelete_cancelledByBackAndNewTask`, `test_hiddenArea_escapeCancelsPendingDeleteFirst_returnConfirms`, `test_undo_cancelsPendingDelete`; Manual: ML-25.

## 10. Search

### BC-FIND-1 Search

- **Behavior:** the trimmed query matches, ignoring case and accents, any substring of the title, the notes, or the task's category name. Empty query → no results (normal view). Results are a flat list in tree order, each with its breadcrumb. Effectively hidden tasks are excluded, except when searching inside the Hidden area, where only effectively hidden tasks are searched. Clearing the search returns to the previous view and selection.
- **UI:** the search field sits under the header; ⌘F focuses it. Results replace the pinned section, filter bar and list (filters don't apply to them), with a count ("2 results"); none: `No tasks match "‹query›".` ↑/↓ in the field move the highlighted result and Return opens it: the search ends and the task is shown in the list, ancestors expanded and selected. Clicking a result does the same. Escape clears the query, then a second Escape returns focus to the list (or the Hidden area); while a delete confirmation is showing, Escape and Return answer it instead. Ending a search doesn't take focus out of the field. While the field has focus, ⌘Z/⌘⇧Z and ⌘⌫ edit the query, not the tasks. ⌘N ends the search and starts a new task; row keys do nothing on results. Starting a search cancels a pending delete and closes the due date popover; closing the popover ends the search. Checkboxes in results (and in the Pinned section) work on any task, since filters don't apply there; opening a result that the filters would leave out keeps it shown and selected until the view changes. In the Hidden tasks area the field searches hidden tasks ("Search hidden tasks"); a task hidden through an ancestor shows "In a hidden task" instead of Restore. Entering or leaving the Hidden area clears the search.
- **Tests:** `test_search_matchesTitleNotesAndCategoryName`, `test_search_isCaseAndDiacriticInsensitive`, `test_search_excludesHiddenOutsideHiddenArea`, `test_search_inHiddenArea_returnsOnlyHidden`, `test_search_resultsCarryBreadcrumb`, `test_search_resultsWithBreadcrumb_excludingHidden`, `test_clearSearch_restoresPreviousSelection`, `test_openSearchResult_revealsTaskAndEndsSearch`, `test_searchHighlight_movesAndOpens`, `test_escape_clearsSearchBeforeClosingPopover`, `test_search_rowKeysDoNothing`, `test_toggleCompleted_fromSearchResult_ignoresListFilters`, `test_openSearchResult_underFilters_keepsTaskVisibleAndSelectable`, `test_updateSearch_unchangedText_hasNoSideEffects`, `test_startingSearch_cancelsPendingDeleteAndDueEditor`, `test_popoverClose_endsSearchAndNotice`, `test_searchHighlight_clampedWhenResultsShrink`, `test_searchFieldFocus_countsAsTyping`; Manual: ML-27.

## 11. Filtering

### BC-FILTER-1 Category filter

- **Behavior:** All, Uncategorized (tasks with no category), or one category. Ancestors of matching tasks appear as context rows so the hierarchy stays readable.
- **UI:** chips under the search field: All, each category (its symbol in its colour, then its name), No category. Selected chip: accent text on a 15% accent capsule. The row scrolls sideways with a faded trailing edge.
- **Tests:** `test_categoryFilter_showsAncestorsAsContext`, `test_uncategorizedFilter_matchesNilCategory`, `test_categoryFilter_showsMatchesWithAncestorsAsContext`.

### BC-FILTER-2 Minimum priority

- **Behavior:** shows tasks at or above the chosen level (plus context rows).
- **UI:** filter and sort menu → Priority: Any priority, Low and above, Medium and above, High and above, Urgent only.
- **Tests:** `test_minimumPriority_filtersBelowLevel`.

### BC-FILTER-3 Completion filter

- **Behavior:** Any (follows the Completed tasks setting), Open (no completed tasks), Completed (only completed tasks, with ancestors as context).
- **UI:** filter and sort menu → Show: All tasks, Open tasks, Completed tasks.
- **Tests:** `test_completionOpen_excludesCompleted`, `test_completionCompleted_showsOnlyCompletedWithContext`.

### BC-FILTER-4 Combining and remembering filters

- **Behavior:** all active filters must match. While any filter is active, branches containing matches are shown expanded. Filters are remembered between launches. A task created during filtering stays visible until the view changes. Changing a filter, the sort or the search keeps typed text (open editors are saved and closed) and keeps the selection if the new view shows it as a selectable row (expanding its collapsed ancestors when no filter is active), else clears it. The filter menu's icon fills while a priority, completion or due filter is on, and "Clear filters" appears while any filter is on. No matches: "No tasks match these filters." with a Clear filters button. A remembered category filter whose category was deleted counts as "All". When a change (completing, priority, category, due date, undo, redo) makes the selected row leave the filtered list, the selection moves to the next selectable row (else the previous, else none), and an editor open on a row that left is saved and closed. ← never selects a context-only parent.
- **Tests:** `test_alwaysVisible_keepsNonMatchingNewTask`, `test_filters_rememberedBetweenLaunches`, `test_uncategorizedFilter_persists`, `test_filterChange_dropsSelectionThatIsNoLongerSelectable`, `test_filterChange_endsSessionVisibilityAndKeepsTypedText`, `test_filterOnDeletedCategory_actsAsAll_andNewTasksGetNoCategory`, `test_completingUnderOpenFilter_movesSelectionToNextVisibleRow`, `test_categoryChangeUnderFilter_closesNotesOfRowThatLeft`, `test_left_doesNotSelectContextOnlyParent`; Manual: ML-29.

### BC-FILTER-5 Due filter

- **Behavior:** "Due today and overdue" (filter and sort menu) shows open tasks whose due status is today or overdue (BC-DUE-2), with ancestors as context. The header shows a red "N due" chip when N (BC-DUE-3's "Due today and overdue" count, whatever the menu bar setting) is above 0; clicking it ends any search, leaves the Hidden area and toggles this filter (the chip fills while it is on, and stays while the filter is on even at 0).
- **Tests:** `test_dueFilter_showsOpenTodayAndOverdue_withAncestorsAsContext`, `test_dueFilter_countsAsFiltering`, `test_dueOnly_usesModelClock`; Manual: ML-30.

## 12. Sorting

### BC-SORT-1 Sort options

- **Behavior:** Custom (default; manual order), Priority (BC-PRI-2), Created (newest first), Updated (newest first), Alphabetical (natural order, so "Task 2" comes before "Task 10"). Due date (dated tasks first, soonest first, a date-only task at the start of its day; undated after). Ties keep custom order. Sorting applies within each group of siblings; the hierarchy is never flattened. Each launch starts from the default sort (Settings → General → Default sort; Custom order by default); choosing another sort in the filter and sort menu ("Sort by": Custom order, Priority, Due date, Date created, Date updated, Title) lasts until quit.
- **Tests:** `test_sortPriority_ordersUrgentToNoneWithinSiblingsOnly`, `test_sortAlphabetical_usesLocalizedStandardCompare`, `test_sortCreated_newestFirst_tiesBySortIndex`, `test_sortDueDate_datedSoonestFirst_undatedAfterInCustomOrder`, `test_sortDueDate_dayTaskSortsAtStartOfItsDay`, `test_sortDueDate_withinSiblingsOnly`, `test_sort_startsFromDefaultSetting_notRemembered`.

## 13. Persistence and repair

### BC-STORE-1 Saving and loading

- **Behavior:** every field of tasks and categories survives a save and a relaunch exactly, including hierarchy and order. Updates change existing records, never duplicate them.
- **Tests:** `test_taskRecord_roundTripsEveryField`, `test_categoryRecord_roundTripsEveryField`, `test_unknownRawValues_mapToDefaults`, `test_applyThenFetch_returnsSameTasks`, `test_applyUpdate_changesExistingRecordNotDuplicate`, `test_applyDeletions_removesRecords`, `test_hierarchySurvivesRelaunch`, `test_makeContainer_inMemory_succeeds`, `test_makeContainer_onDiskTempURL_createsStore`, `test_defaultStoreURL_isApplicationSupportTrellis`.

### BC-STORE-2 Immediate updates, ordered writes

- **Behavior:** a change appears in the UI immediately and is then saved. Writes happen one at a time in the order the changes were made.
- **Tests:** `test_mutate_appliesImmediatelyAndPersists`, `test_rapidMutations_persistInOrder`, `test_changeSet_detectsInsertUpdateDelete`, `test_changeSet_identicalTrees_isEmpty`, `test_categoryChangeSet_detectsRemoval`.

### BC-STORE-3 Change rejected or write failed

- **Behavior:** a change that breaks a rule is rejected with a short message and nothing changes. If saving fails, Trellis reloads everything from storage (which is the source of truth), shows "Couldn't save your last change. Trellis reloaded your saved tasks.", and clears undo history. While that reload is in progress, new changes (including undo and redo) are refused with "Trellis is reloading your tasks. Try again in a moment." *(Refines the design spec's "roll back to the previous tree": once later changes exist, only a reload is correct.)*
- **Before loading and after a failed read:** changes are refused until the data has loaded ("Trellis is still loading your tasks. Try again in a moment."), and after a reload that failed ("Trellis couldn't read your task data, so changes are turned off. Quit and reopen Trellis."); undo history starts empty once loading finishes, so nothing can be undone into the empty pre-load state. The Hidden area, its footer button and Settings → Categories wait for loaded data. Quitting finishes queued writes (and any recovery) before saving typed text.
- **Tests:** `test_changesBeforeLoad_areRefused_andUndoAfterLoadNeverEmptiesTheStore`, `test_failedReload_refusesFurtherChanges`, `test_mutate_domainError_setsLastErrorAndKeepsState`, `test_mutate_persistFailure_reloadsFromRepository`, `test_store_persistFailure_clearsHistory`, `test_editDuringRecovery_isRejectedAndStorageMatchesMemory`.

### BC-STORE-4 Repair at launch

- **Behavior:** before showing data, Trellis checks the stored tasks and fixes problems without dropping any record: duplicate ids keep the most recently updated record; tasks with a missing parent become roots; in a cycle the oldest task becomes a root; tasks deeper than level 4 move up to level 4; links to deleted categories are cleared; gaps or duplicates in order are renumbered; due fields that can't both be right (a day and a time) or can't be read (an impossible day) are stored as what they read as. Fixes are saved. The log records only counts.
- **Tests:** `test_fetch_invalidDueFields_areRepairedInStorage`, `test_repair_validInput_reportIsEmptyAndTreeEqual`, `test_repair_missingParent_becomesRoot`, `test_repair_cycle_earliestCreatedBecomesRoot`, `test_repair_depthOverflow_reparentsToLevel4`, `test_repair_danglingCategory_cleared`, `test_repair_sortIndexGaps_renumbered`, `test_repair_duplicateIDs_keepsLatestUpdated`, `test_repair_neverDropsRecords`, `test_load_repairsAndPersistsCorruptData`.

## 14. Launch failure

### BC-LAUNCH-1 Store cannot be opened

- **Behavior:** the popover shows "Trellis couldn't open your task data.", the file path, and the buttons "Show in Finder" and "Quit Trellis". The store file is never modified, deleted or recreated automatically. If tasks cannot be read after the store opens, the same failure state is shown.
- **Tests:** `test_bootstrap_validTempURL_isReady`, `test_bootstrap_corruptStoreFile_failsAndLeavesFileUntouched`, `test_load_fetchFailure_setsFailedState`.

## 14a. Import and export

### BC-DATA-1 Backup

- **Behavior:** Settings → Data → "Back up…" (or gear menu → Export → Backup…) saves every task and category, including hidden and completed ones, to a file the user names (default "Trellis ‹yyyy-MM-dd›.trellis-backup.json"): UTF-8 JSON with `"format": "app.trellis.backup"`, `"formatVersion": 1`, the app version, the export time and every field (dates ISO 8601 to the millisecond), plus a `settings` object with the settings in effect (defaults included): Appearance, Completed tasks, Default sort, Category colour, Menu bar count, Accent colour, Row density (added 2026-12-12), and Notifications (on/off, the three reminder offsets, date-only time, sound, show titles). Not included: Open at login (macOS keeps it per Mac), the global shortcut (BC-KEY-2; key codes depend on the Mac's keyboard), notification permission, and UI state (filters, expanded rows, Pinned collapse, the walkthrough). Settings added 2026-12-06 at the user's request; the format version stays 1 because the object is optional. Export never changes task data. A write error shows "Couldn't save the export. ‹reason›".
- **Tests:** `test_roundTrip_keepsEveryField`, `test_encode_writesFormatAndVersion`, `test_exportBackup_writesDecodableFileWithAllTasks`, `test_export_cancelledPanel_writesNothing`, `test_export_writeFailure_showsError`, `test_settings_roundTrip`, `test_settings_absent_decodesNil_andIsNotWritten`, `test_exportBackup_includesEffectiveSettings_notUIState`; Manual: ML-37.

### BC-DATA-2 Markdown and CSV export

- **Behavior:** "Export as Markdown…" writes `# Trellis — ‹date›` then every task in custom order (filters, search and sort don't apply) as `- [ ]`/`- [x]` bullets indented two spaces per level, with " · "-separated priority mark (↓ − ! ‼), category, "due ‹date›" (the locale's day–month–year order with abbreviated month, plus " HH:mm" for a time), "pinned", "hidden" — the heading and these words follow the app's language (BC-I18N-1); the CSV header and its values stay English for spreadsheets and re-imports — and notes as `> ` lines under the task (any line end, including CRLF, starts a new line). Markdown characters in titles and category names (`\ ` * _ [ ] < >`) are escaped so they show literally. "Export as CSV…" writes RFC 4180 CSV with CRLF line ends and the header `Title,Path,Level,Completed,Completed at,Priority,Category,Due,Notes,Pinned,Hidden,Created,Updated`, one row per task in the same order (Path joined with " › "; dates ISO 8601; Due `yyyy-MM-dd` for a day). The file starts with a UTF-8 byte order mark so Excel reads accents and emoji; a text field starting with `=`, `+`, `-`, `@`, tab or return gets a leading `'` so spreadsheets don't run it as a formula. File names use Gregorian `yyyy-MM-dd` whatever the Mac's calendar.
- **Tests:** `test_markdown_nestedChecklistWithAttributesAndNotes`, `test_markdown_usesGivenLabels_andLocaleDateTemplate`, `test_markdown_emptyTree_hasHeadingOnly`, `test_csv_headerAndRowsInTreeOrder`, `test_csv_quotesCommasQuotesAndNewlines`, `test_csv_neutralizesSpreadsheetFormulas`, `test_markdown_windowsLineEndsAndInlineMarkup`, `test_exportMarkdownAndCSV_writeFiles`, `test_fileNames_useGregorianDatesWhateverTheUserCalendar`; Manual: ML-39, ML-40.

### BC-DATA-3 Import a backup

- **Behavior:** "Import backup…" opens a file. A file over 200 MB is refused ("This file is too large to be a Trellis backup."); reading, checking and building the result run off the main thread. Titles and category names are normalized like typed ones (an empty title becomes "Untitled task", an empty category name "Category", in the app's language; nothing is dropped) and categories whose names clash inside the backup are merged. A file that isn't a readable Trellis backup (wrong format, damaged, duplicate ids, unknown values) shows "This file isn't a Trellis backup Trellis can read."; a newer format version shows "This backup was made by a newer Trellis. Update Trellis to import it."; nothing changes. Otherwise a dialog shows "‹n› tasks and ‹m› categories, exported ‹date›" and offers **Add to my tasks** (default), **Replace my tasks** and **Cancel**; when some of the backup's tasks are already in Trellis it adds "Some of these tasks are already in Trellis. Adding makes copies." When the backup has settings, the dialog has an "Also restore settings from this backup" checkbox, off by default, which applies with either button. Settings are applied only after the tasks are saved; each must be a known key with a value this version accepts (others, and settings of an unknown shape, are skipped and keep the current value); Appearance applies at once and an open Settings → Notifications tab re-reads them when shown. ⌘Z doesn't undo settings (the message says so); the automatic backup before Replace includes the settings in effect. *Replace*: Trellis first saves the current data to `~/Library/Application Support/Trellis/Backups/Before import ‹yyyy-MM-dd HH.mm.ss›.trellis-backup.json` (never removed automatically; if that fails, nothing is imported: "Couldn't save a backup of your current tasks, so nothing was imported. ‹reason›"), then the backup (after the BC-STORE-4 repairs, no record dropped) becomes everything in Trellis. *Add*: the backup's tasks follow the current root tasks with new ids, keeping hierarchy, completion, priority, notes, dates, pin and hide state, in the backup's order (tasks whose parent isn't in the backup come last); a category whose name matches a current one (normalized, ignoring case, as the catalog compares) is merged into it, others are added last. Either is one write transaction and one undo step; reminders and counts follow. Trellis waits until the change is saved, then confirms (naming the automatic backup after Replace, and "To undo the import, press ⌘Z in the Trellis popover."); if saving fails it says "Couldn't save the imported tasks. Trellis reloaded your saved tasks; nothing was imported." Refused while data is loading, recovering or unreadable (BC-STORE-3).
- **Tests:** `test_decode_wrongFormat_isUnreadable`, `test_decode_notJSON_isUnreadable`, `test_decode_duplicateTaskIDs_isUnreadable`, `test_decode_newerVersion_isRefused`, `test_contents_repairsBrokenStructureWithoutDroppingRecords`, `test_adding_givesNewIDs_appendsAfterRoots_keepsHierarchyAndState`, `test_adding_mergesCategoryByNameIgnoringCase_andAddsNewOnesLast`, `test_overlaps_trueWhenBackupTaskIDsAlreadyPresent`, `test_replaceAll_persistsExactlyTheBackup_andUndoRestoresPrevious`, `test_addImported_appendsAndIsOneUndoStep`, `test_import_refusedWhileLoading`, `test_applyCategoriesAndTasks_persistsBothInOneCall`, `test_import_replace_writesAutomaticBackupFirst_thenReplaces`, `test_import_add_appends_noAutomaticBackup`, `test_import_cancel_changesNothing`, `test_import_overlappingBackup_summaryWarns`, `test_import_unreadableOrNewer_showsMessage_changesNothing`, `test_import_replace_backupWriteFails_aborts`, `test_import_writeFails_reportsFailureNotSuccess`, `test_import_successMessage_saysWhereToUndo`, `test_import_tooLargeFile_isRefusedWithoutReading`, `test_adding_extremeOrNegativeSortIndexes_rootsFollowCurrentInBackupOrder`, `test_adding_taskWhoseParentIsNotInBackup_goesAfterImportedRoots`, `test_decode_normalizesNames_mergesClashingCategories_namesUntitledTasks`, `test_decode_usesGivenFallbacks`, `test_adding_matchesCategoryNamesLikeTheCatalog`, `test_repair_longChainsAndCycles_areFast`, `test_settings_unknownShapes_areIgnored`, `test_import_summaryReportsWhetherBackupHasSettings`, `test_import_restoreSettingsTicked_appliesValidSettings_skipsInvalidAndUnknown`, `test_import_restoreSettingsUnticked_keepsCurrentSettings`, `test_import_replace_automaticBackupIncludesCurrentSettings`, `test_import_saveFails_doesNotRestoreSettings`, `test_notificationSettings_reload_picksUpRestoredSettings`; Manual: ML-37, ML-38.

## 15. App lifecycle

### BC-APP-1 Menu bar behavior

- **Behavior:** icon in the menu bar; no Dock icon; not in Cmd+Tab; click toggles the popover; clicking outside or pressing Escape (when nothing is being edited) closes it; keyboard focus lands in the popover; Settings opens in front of other apps; state is kept between openings.
- **Behavior (quit):** "Quit Trellis" (header menu or ⌘Q) waits for any pending save before the app exits.
- **Behavior (memory):** closing Settings releases its views; reopening shows it as it was (typed category names are saved on close). NFR-10.
- **Tests:** `test_terminate_waitsForPendingWrites`, `test_releasedWhenClosed_closingRemovesContent_reopeningRebuildsIt`, `test_infoPlist_asksForSpaceEfficientMalloc`; Manual: ML-1 to ML-8, ML-11, ML-42.

### BC-HELP-1 First-start walkthrough

- **Behavior:** until it is finished or skipped, a card at the top of the popover's list area walks through five steps: Welcome (tasks stay on this Mac), Add tasks (⌘N, Return, ⇧⌘N, Tab), Organise (right-click: priority, category, due date ⌘D, pin, hide; for a category also the dot, ⌥1–⌥9 or #Work in the title), Find things (⌘F, filter bar, "N due"), Keep a copy (Settings → Data; Escape closes). Each card has step dots, Skip (not on the last), Back (not on the first) and Next / Done. Skip and Done hide it for good (`walkthroughSeen`); closing the popover or quitting keeps the current step until next launch, which starts again at Welcome. It appears only once tasks have loaded, creates no tasks, and the list area shrinks by its height so the popover keeps its maximum height. Gear menu → "Show walkthrough" starts it again. Existing users see it once too. Added 2026-12-06 at the user's request.
- **Tests:** `test_walkthrough_firstLaunch_showsWelcome`, `test_walkthrough_nextAndBack_moveThroughSteps_stopAtTheEnds`, `test_walkthrough_doneOnLastStep_marksSeen_nextLaunchShowsNothing`, `test_walkthrough_skip_marksSeen`, `test_walkthrough_notDismissed_showsAgainNextLaunch`, `test_walkthrough_restart_showsFromWelcome`; Manual: ML-41.

### BC-A11Y-1 Motion, contrast and VoiceOver

- **Behavior:** list changes (branches expanding or collapsing, tasks added, deleted, hidden, restored or filtered, a completed row leaving in Hide mode) happen without animation. Changed 2026-12-27: the list moved to an AppKit table to fix stalled scrolling ([ADR 0011](decisions/0011-appkit-task-list.md)); the 0.2 s fade-and-slide (dropped with Reduce Motion) is to come back in a follow-up. With Increase Contrast the hierarchy guides use the label colour at 50% and the growth line is 2 pt. Every row offers its context-menu commands as VoiceOver actions — Edit, Notes, Due date, Pin/Unpin, Hide, Add subtask, Indent, Outdent, Delete — listing only those enabled in its menu (context-only rows: no Due date, Pin or Hide). Priority and Category stay in the menu and the details bar under the notes box (open with Notes).
- **Tests:** Manual: ML-34, ML-35, ML-36.

### BC-SET-1 General settings

- **Behavior:** Settings → General holds Appearance (System, Light, Dark; default System), Accent colour, Row density, Open at login, the global shortcut (BC-KEY-2), Completed tasks (BC-DONE-2), Default sort (BC-SORT-1), Category colour (BC-CAT-3) and Menu bar count (BC-DUE-3). Appearance applies at once to the popover and the Settings window and at every launch. "Open at login" registers Trellis as a login item through `SMAppService`; the switch shows what macOS reports (re-read when the tab appears and when Trellis becomes active), not a stored preference. When macOS needs approval, "Allow Trellis in Login Items to finish." appears with an "Open Login Items" button. If registering fails: "Couldn't turn on Open at login. Add Trellis in System Settings → General → Login Items instead." (turning off: the matching "Couldn't turn off…" text).
- **Accent colour and Row density** (added 2026-12-12 at the user's request): Accent colour is a row of swatches — System (default, a multicolour swatch), Green, Blue, Purple, Pink, Orange, Graphite. System keeps the Mac's accent colour for selection, checked checkboxes, active filter chips, open-editor icons and the search field's focus border, and Trellis green for progress rings, the lattice's growth and the header icon. Any other choice uses that one colour (a light and a dark shade) for all of these in the popover; Settings controls keep the Mac's accent. Row density is Compact, Standard (default) or Roomy: rows at least 24, 28 or 34 pt high; text size, indent and columns don't change. Both apply at once to an open popover, are saved per Mac and travel in backups (BC-DATA-1). An unknown saved value reads as the default.
- **Tests:** `test_appearance_mapsToNSAppearance_defaultSystem`, `test_launchAtLogin_registersAndReflectsStatus`, `test_launchAtLogin_requiresApproval_showsHint`, `test_launchAtLogin_failure_showsErrorAndKeepsRealStatus`, `test_accentTheme_defaultsToSystem_readsSaved_ignoresGarbage`, `test_accentTheme_order_matchesSettingsSwatches`, `test_accentTheme_system_keepsMacAccentAndTrellisGreen`, `test_accentTheme_eachHasDistinctTitle`, `test_rowDensity_defaultsToStandard_heights`, `test_theme_loadsBothSettings`, `test_backup_carriesAccentAndDensity_rejectsUnknownValues`; Manual: ML-31, ML-45.

### BC-SET-2 Shortcuts and About

- **Behavior:** Settings → Shortcuts lists the popover's keys (BC-KEY-1) in three groups (Tasks, Moving around, Search and app; the last also names the global shortcut as "Your choice", set in General, BC-KEY-2), noting that task keys need list focus and that indenting and moving need Custom order with no filters; it is a reference, not editable. Appearance's "applies at once" is checked by hand (ML-31); tests cover the mapping only. Settings → About shows the app icon, "Trellis", the tagline, "Version ‹version› (‹build›)" (selectable), "Open source under the MIT License.", "Your tasks are stored only on this Mac." and a "Help translate Trellis" link that opens the contributor guide `https://github.com/IntendAble/trellis/blob/main/docs/TRANSLATING.md` in the default browser (no network code in Trellis). The repository must be public before a build with this link is shared.
- **Tests:** `test_aboutVersionText_showsVersionAndBuild`, `test_about_translationGuideURL_pointsAtGuide`; Manual: ML-33, ML-44.

### BC-KEY-1 Keyboard

- **Behavior:** shortcuts per the design spec §9, plus ⌘⌫ as an alternative to ⌫ for deleting the selected task (user request, 2026-11-24) and ⌘I to open or close the selected task's notes, ⌘D to open the selected task's due date popover, Escape to leave the Hidden tasks area (BC-HIDE-2), ⌘F to search and Escape to clear it (BC-FIND-1), and Shift+↑/↓ to move the selected task one place among its siblings (Custom order, no filters; nothing happens at either end), and ⌥1…⌥9 / ⌥0 to set the selected task's category (BC-CAT-3). Row keys act only when the list itself has keyboard focus — inside a text field, Return, arrows, Space and Tab do their normal text jobs. Shift+Tab is recognized as macOS delivers it (the back-tab character). Right-clicking a row selects it before its context menu opens. Return, ⌫, Tab, Shift+Tab and Shift+↑/↓ act only when the selected task is a row on screen (`test_rowKeys_ignoreSelectionThatIsNotOnScreen`). Tab, Shift+Tab, Space, ⌫ and ⌘⌫ act on the selected row only when no text field has focus, so text editing is never affected.
- **Tests:** `test_key_tabAndSpace_ignoredWhileTextFieldFocused`, `test_key_tabIndents_shiftTabOutdents`, `test_key_leftOnChild_selectsParent_rightExpands`, `test_key_escape_cancelsInOrder_thenReturnsFalse`, `test_key_return_confirmsPendingDelete`, `test_key_newTaskAndSubtask`, `test_key_toggleNotes_opensAndClosesForSelection`, `test_key_moveUpDown_reordersAmongSiblings`, `test_editDueKey_opensEditorForSelection`, `test_keyMapping_shiftArrowsMoveTask`, `test_keyMapping_shiftTabArrivesAsBacktabCharacter`, `test_keyMapping_macBackspaceCharacterDeletes`, `test_keyMapping_unrelatedKeysIgnored`, `test_moveSelection_downUpAndClamps`, `test_key_optionDigit_setsCategoryInSettingsOrder_andSubtasks`; Manual: ML-7, ML-9, ML-43.

## 16. Languages


### BC-KEY-2 Global shortcut

- **Behavior:** (added 2026-12-12 at the user's request) Settings → General → "Open Trellis" records one key combination that opens the popover from any app, or closes it when it's open; opening activates Trellis so the list has keyboard focus. None is set by default. Click the button ("Record shortcut", or the current shortcut such as ⌃⌥T), then press the combination: it must include ⌘, ⌥ or ⌃ (⇧ may be added) — otherwise "Include ⌘, ⌥ or ⌃." shows and recording continues; Escape cancels and keeps the old shortcut; Delete or the ⓧ button removes it. While recording, the current shortcut is released so it can be recorded again. It uses `RegisterEventHotKey`, which needs no Accessibility or Input Monitoring permission and sees only that combination, never other typing. If macOS refuses the combination (another app registered it), "‹shortcut› is used by another app. Choose another shortcut." shows under it and the previous shortcut stays in effect; a saved shortcut refused at launch stays saved with the same message. The shortcut is saved per Mac and is not part of backups. Combinations macOS itself reserves (for example ⌘Space) may be accepted but never reach Trellis; choose another. The menu bar item is an AppKit status item (ADR 0010) so the shortcut can open the popover; clicking the icon while the popover is open closes it.
- **Tests:** `test_shortcut_needsCommandOptionOrControl`, `test_shortcut_modifierKeyAloneIsRejected`, `test_shortcut_displayString_usesMacOrder`, `test_shortcut_carbonModifiers`, `test_shortcut_savesAndLoads_ignoresGarbage`, `test_model_startRegistersSavedShortcut_pressTogglesPopover`, `test_model_startWithNothingSaved_registersNothing`, `test_model_set_savesAndRegisters`, `test_model_setRefused_keepsPreviousAndExplains`, `test_model_startRefused_keepsShortcutSaved_explains`, `test_model_clear_unregistersAndForgets`, `test_model_recording_releasesShortcut_cancelRestoresIt`, `test_backup_leavesOutGlobalShortcut`, `test_toggle_opensThenCloses`, `test_iconClick_opensThenCloses`, `test_iconClick_thatClosedPopoverByFocusLoss_doesNotReopen`, `test_iconClick_afterFocusLossElsewhere_opens`, `test_open_whenAlreadyOpen_staysOpen`; Manual: ML-46.
### BC-I18N-1 Interface language

- **Behavior:** Trellis shows its interface in English and 18 more languages — German, French, Spanish, Italian, Portuguese (Brazil), Japanese, Korean, Chinese (Simplified and Traditional), Dutch, Russian, Polish, Turkish, Swedish, Ukrainian, Hindi, Sinhala and Tamil — following the Mac's language order or a per-app language set in System Settings → General → Language & Region → Applications. Every user-visible string comes from `Trellis/Resources/Localizable.xcstrings`; every string has all 18 languages, with the same placeholders as English and the plural forms each language needs. Drafted translations are stored as "needs review" until a native speaker approves them (state "translated"); both are shown. The app's language also names the default categories at first launch (BC-CAT-1), the Markdown export's heading and marks (BC-DATA-2) and import fallbacks (BC-DATA-3). Stays English: log messages, the backup format and its keys, the CSV header and values. Dates, times and relative dates use the system formatters in the user's locale. User data (titles, notes, category names) is never translated or rewritten; `#tag` matching uses names as stored.
- **Tests:** `test_catalog_everyKeyHasAllLanguages`, `test_catalog_placeholdersMatchEnglish`, `test_catalog_pluralsHaveRequiredCategories`, `test_catalog_knownLanguagesShip`, `test_placeholders_numberUnpositionedAndNormaliseIntegers`, `test_catalog_singleTaskStateHasOwnKeys`, `test_appLanguage_englishValues`, `test_locale_keepsRegionOfTheMac`, `test_importSummary_isOneTranslatableSentence`; `scripts/test_catalog_tool.py` (a draft never overwrites a reviewed string or plural form); CI check that `scripts/sync-strings.sh` leaves the catalog unchanged; `LocalizedRenderTests` (German, Japanese); Manual: ML-44.
