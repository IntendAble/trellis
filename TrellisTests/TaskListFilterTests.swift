import XCTest
import TrellisDomain
@testable import Trellis

/// Filters, sort and search through the list model (BC-FILTER-*, BC-SORT-1, BC-FIND-1, BC-HIER-4, BC-CREATE-2).
@MainActor
final class TaskListFilterTests: XCTestCase {
    private func category(_ name: String, in fixture: StoreFixture) throws -> TrellisDomain.Category {
        try XCTUnwrap(fixture.store.catalog.ordered.first { $0.name == name })
    }

    // MARK: Filters

    func test_categoryFilter_showsMatchesWithAncestorsAsContext() async throws {
        let fixture = await StoreFixture()
        let work = try category("Work", in: fixture)
        let parent = await fixture.add("Parent")
        let child = await fixture.add("Child", under: parent)
        await fixture.add("Other")
        fixture.store.mutateTasks { tree, now in try tree.setCategory(child, work.id, now: now) }
        let model = fixture.makeModel()
        model.setCategoryFilter(.category(work.id))
        XCTAssertEqual(model.rows.map(\.id), [parent, child])
        XCTAssertEqual(model.rows.map(\.isContextOnly), [true, false])
        XCTAssertTrue(model.hasActiveFilters)
    }

    func test_filters_rememberedBetweenLaunches() async throws {
        let fixture = await StoreFixture()
        let work = try category("Work", in: fixture)
        let model = fixture.makeModel()
        model.setCategoryFilter(.category(work.id))
        model.setMinimumPriority(.high)
        model.setCompletionFilter(.open)
        model.setDueOnly(true)
        let relaunched = fixture.makeModel()
        XCTAssertEqual(relaunched.filters.category, .category(work.id))
        XCTAssertEqual(relaunched.filters.minimumPriority, .high)
        XCTAssertEqual(relaunched.filters.completion, .open)
        XCTAssertTrue(relaunched.filters.dueOnly)
        relaunched.clearFilters()
        XCTAssertFalse(relaunched.hasActiveFilters)
        XCTAssertFalse(fixture.makeModel().hasActiveFilters)
    }

    func test_uncategorizedFilter_persists() async {
        let fixture = await StoreFixture()
        fixture.makeModel().setCategoryFilter(.uncategorized)
        XCTAssertEqual(fixture.makeModel().filters.category, .uncategorized)
    }

    func test_filterChange_dropsSelectionThatIsNoLongerSelectable() async throws {
        let fixture = await StoreFixture()
        let work = try category("Work", in: fixture)
        let parent = await fixture.add("Parent")
        let child = await fixture.add("Child", under: parent)
        fixture.store.mutateTasks { tree, now in try tree.setCategory(child, work.id, now: now) }
        let model = fixture.makeModel()
        model.select(parent)
        model.setCategoryFilter(.category(work.id))
        XCTAssertNil(model.selection, "the parent is only context now")
        model.select(child)
        model.setCategoryFilter(.all)
        XCTAssertEqual(model.selection, child)
    }

    func test_filterChange_endsSessionVisibilityAndKeepsTypedText() async throws {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        model.setMinimumPriority(.high)
        model.beginRootDraft()
        model.updateDraft("Fresh")
        model.commitDraft()
        model.updateDraft("Typed")
        XCTAssertEqual(model.rows.map(\.task.title), ["Fresh"], "a task created while filtering stays visible")
        model.setMinimumPriority(.urgent)
        XCTAssertNil(model.draft)
        XCTAssertTrue(model.rows.isEmpty)
        XCTAssertEqual(Set(fixture.store.tree.allTasks.map(\.title)), ["Fresh", "Typed"])
    }

    func test_newRootTask_getsSingleCategoryFilter() async throws {
        let fixture = await StoreFixture()
        let work = try category("Work", in: fixture)
        let parent = await fixture.add("Parent")
        let model = fixture.makeModel()
        model.setCategoryFilter(.category(work.id))
        model.beginRootDraft()
        model.updateDraft("Root")
        model.finishDraft()
        model.beginSubtaskDraft(under: parent)
        model.updateDraft("Sub")
        model.finishDraft()
        let tasks = fixture.store.tree.allTasks
        XCTAssertEqual(tasks.first { $0.title == "Root" }?.categoryID, work.id)
        XCTAssertNil(tasks.first { $0.title == "Sub" }?.categoryID, "a subtask takes its parent's category, not the filter's")
        model.setCategoryFilter(.uncategorized)
        model.beginRootDraft()
        model.updateDraft("Plain")
        model.finishDraft()
        XCTAssertNil(fixture.store.tree.allTasks.first { $0.title == "Plain" }?.categoryID)
    }

    func test_contextOnlyRow_refusesCompletionPriorityAndCategory() async throws {
        let fixture = await StoreFixture()
        let work = try category("Work", in: fixture)
        let parent = await fixture.add("Parent")
        let child = await fixture.add("Child", under: parent)
        fixture.store.mutateTasks { tree, now in try tree.setCategory(child, work.id, now: now) }
        let model = fixture.makeModel()
        model.setCategoryFilter(.category(work.id))
        model.select(parent)
        XCTAssertFalse(model.handle(.space, textFieldFocused: false))
        model.setPriority(parent, .high)
        model.setCategory(parent, work.id)
        let task = fixture.store.tree.task(parent)
        XCTAssertEqual(task?.isCompleted, false)
        XCTAssertEqual(task?.priority, TaskPriority.none)
        XCTAssertNil(task?.categoryID)
    }

    func test_dueOnly_usesModelClock() async throws {
        let fixture = await StoreFixture()
        let now = fixture.store.currentDate()
        let today = await fixture.add("Due soon")
        await fixture.add("No date")
        let model = fixture.makeModel()
        model.calendar = Calendar(identifier: .gregorian)
        fixture.store.mutateTasks { tree, t in try tree.setDue(today, .moment(now.addingTimeInterval(-60)), now: t) }
        model.setDueOnly(true)
        XCTAssertEqual(model.rows.map(\.id), [today])
        XCTAssertEqual(model.dueCount, 1)
    }

    // MARK: Sort and structural edits

    func test_sort_startsFromDefaultSetting_notRemembered() async {
        let fixture = await StoreFixture()
        fixture.defaults.set(TaskSort.alphabetical.rawValue, forKey: SettingsKeys.defaultSort)
        let model = fixture.makeModel()
        XCTAssertEqual(model.sort, .alphabetical)
        model.setSort(.priority)
        XCTAssertEqual(fixture.makeModel().sort, .alphabetical)
    }

    func test_sortedOrFiltered_blocksIndentWithHint() async {
        let fixture = await StoreFixture()
        await fixture.add("A")
        let b = await fixture.add("B")
        let model = fixture.makeModel()
        model.setSort(.alphabetical)
        model.select(b)
        _ = model.handle(.tab, textFieldFocused: false)
        XCTAssertNil(fixture.store.tree.task(b)?.parentID)
        XCTAssertEqual(model.notice, "Switch to Custom order to rearrange")
        model.setSort(.custom)
        XCTAssertNil(model.notice)
        model.indent(b)
        XCTAssertNotNil(fixture.store.tree.task(b)?.parentID)
    }

    func test_search_blocksStructuralEdits() async {
        let fixture = await StoreFixture()
        await fixture.add("A")
        let b = await fixture.add("B")
        let model = fixture.makeModel()
        model.updateSearch("b")
        XCTAssertFalse(model.canIndent(b))
    }

    // MARK: Search

    func test_search_resultsWithBreadcrumb_excludingHidden() async {
        let fixture = await StoreFixture()
        let parent = await fixture.add("Work")
        let invoice = await fixture.add("Send invoice", under: parent)
        let hidden = await fixture.add("Invoice template")
        let model = fixture.makeModel()
        model.hide(hidden)
        model.updateSearch("  INVOICE ")
        XCTAssertTrue(model.isSearching)
        XCTAssertEqual(model.searchResults.map(\.id), [invoice])
        XCTAssertEqual(model.searchResults.first?.breadcrumb, ["Work"])
        model.showHidden()
        XCTAssertFalse(model.isSearching, "switching areas starts a fresh search")
        model.updateSearch("invoice")
        XCTAssertEqual(model.searchResults.map(\.id), [hidden])
        XCTAssertTrue(model.handle(.escape, textFieldFocused: false))
        XCTAssertFalse(model.isSearching)
        XCTAssertTrue(model.isShowingHidden, "the first Escape only clears the search")
        model.updateSearch("invoice")
        model.showList()
        XCTAssertFalse(model.isSearching)
    }

    func test_clearSearch_restoresPreviousSelection() async {
        let fixture = await StoreFixture()
        let a = await fixture.add("Alpha")
        let b = await fixture.add("Beta")
        let model = fixture.makeModel()
        model.select(a)
        model.updateSearch("bet")
        model.select(b)
        model.clearSearch()
        XCTAssertFalse(model.isSearching)
        XCTAssertEqual(model.selection, a)
    }

    func test_openSearchResult_revealsTaskAndEndsSearch() async {
        let fixture = await StoreFixture()
        let parent = await fixture.add("Work")
        let child = await fixture.add("Send invoice", under: parent)
        let model = fixture.makeModel()
        model.updateSearch("invoice")
        model.openSearchResult(child)
        XCTAssertFalse(model.isSearching)
        XCTAssertEqual(model.selection, child)
        XCTAssertTrue(model.rows.contains { $0.id == child })
    }

    func test_searchHighlight_movesAndOpens() async {
        let fixture = await StoreFixture()
        await fixture.add("Task one")
        let two = await fixture.add("Task two")
        let model = fixture.makeModel()
        model.updateSearch("task")
        XCTAssertEqual(model.searchHighlight, 0)
        model.moveSearchHighlight(by: 1)
        model.moveSearchHighlight(by: 5)
        XCTAssertEqual(model.searchHighlight, 1)
        model.openHighlightedResult()
        XCTAssertEqual(model.selection, two)
        XCTAssertFalse(model.isSearching)
    }

    func test_escape_clearsSearchBeforeClosingPopover() async {
        let fixture = await StoreFixture()
        await fixture.add("A")
        let model = fixture.makeModel()
        model.updateSearch("a")
        XCTAssertTrue(model.handle(.escape, textFieldFocused: false))
        XCTAssertFalse(model.isSearching)
        XCTAssertFalse(model.handle(.escape, textFieldFocused: false))
    }

    func test_search_rowKeysDoNothing() async {
        let fixture = await StoreFixture()
        let a = await fixture.add("Alpha")
        let model = fixture.makeModel()
        model.select(a)
        model.updateSearch("alp")
        for command: TaskListModel.KeyCommand in [.space, .delete, .tab, .returnKey, .editDue, .toggleNotes, .moveDown] {
            XCTAssertFalse(model.handle(command, textFieldFocused: false), "\(command)")
        }
        XCTAssertEqual(fixture.store.tree.task(a)?.isCompleted, false)
        XCTAssertNotNil(fixture.store.tree.task(a))
    }

    // MARK: - Review fixes

    func test_tabInCustomOrder_withNothingToIndent_showsNoHint() async {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let model = fixture.makeModel()
        model.select(a)
        _ = model.handle(.tab, textFieldFocused: false)
        _ = model.handle(.shiftTab, textFieldFocused: false)
        XCTAssertNil(model.notice)
    }

    func test_toggleCompleted_fromSearchResult_ignoresListFilters() async throws {
        let fixture = await StoreFixture()
        let work = try category("Work", in: fixture)
        let parent = await fixture.add("Project")
        let child = await fixture.add("Child", under: parent)
        fixture.store.mutateTasks { tree, now in try tree.setCategory(child, work.id, now: now) }
        let model = fixture.makeModel()
        model.setCategoryFilter(.category(work.id))
        model.updateSearch("project")
        model.toggleCompleted(parent)
        XCTAssertEqual(fixture.store.tree.task(parent)?.isCompleted, true)
    }

    func test_openSearchResult_underFilters_keepsTaskVisibleAndSelectable() async throws {
        let fixture = await StoreFixture()
        let work = try category("Work", in: fixture)
        let other = await fixture.add("Groceries")
        let match = await fixture.add("Work item")
        fixture.store.mutateTasks { tree, now in try tree.setCategory(match, work.id, now: now) }
        let model = fixture.makeModel()
        model.setCategoryFilter(.category(work.id))
        model.updateSearch("groc")
        model.openSearchResult(other)
        XCTAssertEqual(model.selection, other)
        XCTAssertEqual(model.rows.first { $0.id == other }?.isContextOnly, false)
    }

    func test_filterOnDeletedCategory_actsAsAll_andNewTasksGetNoCategory() async throws {
        let fixture = await StoreFixture()
        let work = try category("Work", in: fixture)
        let task = await fixture.add("A")
        let model = fixture.makeModel()
        model.setCategoryFilter(.category(work.id))
        fixture.store.deleteCategory(work.id)
        XCTAssertEqual(model.activeFilters.category, .all)
        XCTAssertFalse(model.hasActiveFilters)
        XCTAssertEqual(model.rows.map(\.id), [task])
        model.beginRootDraft()
        model.updateDraft("New")
        model.finishDraft()
        XCTAssertNil(fixture.store.tree.allTasks.first { $0.title == "New" }?.categoryID)
    }

    func test_completingUnderOpenFilter_movesSelectionToNextVisibleRow() async {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let b = await fixture.add("B")
        let model = fixture.makeModel()
        model.setCompletionFilter(.open)
        model.select(a)
        _ = model.handle(.space, textFieldFocused: false)
        XCTAssertEqual(model.selection, b)
        model.select(b)
        _ = model.handle(.space, textFieldFocused: false)
        XCTAssertNil(model.selection)
        model.undo()
        XCTAssertNil(model.selection)
        XCTAssertFalse(model.handle(.returnKey, textFieldFocused: false))
    }

    func test_categoryChangeUnderFilter_closesNotesOfRowThatLeft() async throws {
        let fixture = await StoreFixture()
        let work = try category("Work", in: fixture)
        let task = await fixture.add("A")
        fixture.store.mutateTasks { tree, now in try tree.setCategory(task, work.id, now: now) }
        let model = fixture.makeModel()
        model.setCategoryFilter(.category(work.id))
        model.toggleNotesEditor(task)
        model.updateNotes("typed")
        model.setCategory(task, nil)
        XCTAssertNil(model.notesEditorID)
        XCTAssertEqual(fixture.store.tree.task(task)?.notes, "typed")
    }

    func test_left_doesNotSelectContextOnlyParent() async throws {
        let fixture = await StoreFixture()
        let work = try category("Work", in: fixture)
        let parent = await fixture.add("Parent")
        let child = await fixture.add("Child", under: parent)
        fixture.store.mutateTasks { tree, now in try tree.setCategory(child, work.id, now: now) }
        let model = fixture.makeModel()
        model.setCategoryFilter(.category(work.id))
        model.select(child)
        _ = model.handle(.left, textFieldFocused: false)
        XCTAssertEqual(model.selection, child)
    }

    func test_updateSearch_unchangedText_hasNoSideEffects() async {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        model.beginRootDraft()
        model.updateSearch("")
        XCTAssertNotNil(model.draft)
    }

    func test_startingSearch_cancelsPendingDeleteAndDueEditor() async {
        let fixture = await StoreFixture()
        let parent = await fixture.add("P")
        await fixture.add("C", under: parent)
        let model = fixture.makeModel()
        model.requestDelete(parent)
        model.dueEditorID = parent
        model.updateSearch("p")
        XCTAssertNil(model.pendingDelete)
        XCTAssertNil(model.dueEditorID)
    }

    func test_popoverClose_endsSearchAndNotice() async {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        model.showHidden()
        model.updateSearch("x")
        model.notice = "hint"
        model.popoverDidClose()
        XCTAssertFalse(model.isSearching)
        XCTAssertNil(model.notice)
        XCTAssertFalse(model.isShowingHidden)
    }

    func test_searchHighlight_clampedWhenResultsShrink() async {
        let fixture = await StoreFixture()
        await fixture.add("Task one")
        await fixture.add("Task two")
        let model = fixture.makeModel()
        model.updateSearch("task")
        model.moveSearchHighlight(by: 1)
        model.undo()
        XCTAssertEqual(model.searchHighlight, 0)
    }

    func test_searchFieldFocus_countsAsTyping() async {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        XCTAssertFalse(model.isEditingText)
        model.isSearchFieldFocused = true
        XCTAssertTrue(model.isEditingText, "⌘Z and ⌘⌫ belong to the search field while it has focus")
    }
}
