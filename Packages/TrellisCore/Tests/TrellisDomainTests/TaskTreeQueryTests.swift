import XCTest
@testable import TrellisDomain

final class TaskTreeQueryTests: XCTestCase {
    private func ids(_ rows: [VisibleRow]) -> [UUID] { rows.map(\.id) }

    func test_visibleRows_collapsedParentHidesChildren() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        try tree.add("C", under: p)
        let rows = tree.visibleRows(TaskQuery())
        XCTAssertEqual(ids(rows), [p])
        XCTAssertEqual(rows[0].hasChildren, true)
        XCTAssertEqual(rows[0].isExpanded, false)
        XCTAssertEqual(rows[0].progress, TaskProgress(completed: 0, total: 1))
    }

    func test_visibleRows_expandedParentShowsChildrenWithDepth() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let c = try tree.add("C", under: p)
        let g = try tree.add("G", under: c)
        var query = TaskQuery()
        query.expanded = [p, c]
        let rows = tree.visibleRows(query)
        XCTAssertEqual(ids(rows), [p, c, g])
        XCTAssertEqual(rows.map(\.depth), [1, 2, 3])
        XCTAssertEqual(rows.map(\.isContextOnly), [false, false, false])
        XCTAssertNil(rows[2].progress)
    }

    func test_visibleRows_progress_matchesProgressOfEveryRow() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let c1 = try tree.add("C1", under: p)
        let c2 = try tree.add("C2", under: p)
        let g1 = try tree.add("G1", under: c1)
        try tree.add("G2", under: c1)
        let h = try tree.add("H", under: c2)
        try tree.setCompleted(g1, true, now: t1)
        try tree.setHidden(h, true, now: t1)
        var query = TaskQuery()
        query.expanded = [p, c1, c2]
        let rows = tree.visibleRows(query)
        XCTAssertEqual(rows.map(\.progress), rows.map { tree.progress(of: $0.id) })
        XCTAssertEqual(rows[0].progress, TaskProgress(completed: 1, total: 5))  // hidden subtasks still count
    }

    func test_visibleRows_excludesEffectivelyHidden() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        try tree.add("C", under: p)
        let q = try tree.add("Q")
        try tree.setHidden(p, true, now: t1)
        var query = TaskQuery()
        query.expanded = [p]
        XCTAssertEqual(ids(tree.visibleRows(query)), [q])
    }

    func test_categoryFilter_showsAncestorsAsContext() throws {
        var tree = TaskTree(tasks: [])
        let work = UUID()
        let p = try tree.add("P")
        let c = try tree.add("C", under: p, category: work)
        try tree.add("D", under: p)
        try tree.add("Q")
        var query = TaskQuery()
        query.category = .category(work)
        let rows = tree.visibleRows(query)
        XCTAssertEqual(ids(rows), [p, c])                       // force-expanded while filtering
        XCTAssertEqual(rows.map(\.isContextOnly), [true, false])
        XCTAssertTrue(rows[0].isExpanded)
    }

    func test_uncategorizedFilter_matchesNilCategory() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        try tree.add("B", category: UUID())
        var query = TaskQuery()
        query.category = .uncategorized
        XCTAssertEqual(ids(tree.visibleRows(query)), [a])
    }

    func test_minimumPriority_filtersBelowLevel() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        let b = try tree.add("B")
        let c = try tree.add("C")
        try tree.setPriority(a, .low, now: t0)
        try tree.setPriority(b, .high, now: t0)
        try tree.setPriority(c, .urgent, now: t0)
        var query = TaskQuery()
        query.minimumPriority = .high
        XCTAssertEqual(ids(tree.visibleRows(query)), [b, c])
    }

    func test_completionOpen_excludesCompleted() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        let b = try tree.add("B")
        try tree.setCompleted(a, true, now: t0)
        var query = TaskQuery()
        query.completion = .open
        XCTAssertEqual(ids(tree.visibleRows(query)), [b])
    }

    func test_completedHide_keepsCompletedSubtasksUntilTheTopLevelTaskIsDone() throws {
        var tree = TaskTree(tasks: [])
        let launch = try tree.add("Launch")
        let design = try tree.add("Design", under: launch)
        let hero = try tree.add("Pick hero", under: design)
        try tree.setCompleted(hero, true, now: t0)
        try tree.setCompleted(design, true, now: t0)
        var query = TaskQuery()
        query.completedDisplay = .hide
        query.expanded = [launch, design]
        XCTAssertEqual(ids(tree.visibleRows(query)), [launch, design, hero], "Launch is still open")
        XCTAssertEqual(tree.hiddenCompletedCount(query), 0)
        try tree.setCompleted(launch, true, now: t0)
        XCTAssertTrue(tree.visibleRows(query).isEmpty, "the whole task is done: its branch hides")
        XCTAssertEqual(tree.hiddenCompletedCount(query), 3)
    }

    func test_completedHide_lingeringTopLevelTaskKeepsItsBranch() throws {
        var tree = TaskTree(tasks: [])
        let launch = try tree.add("Launch")
        let copy = try tree.add("Copy", under: launch)
        try tree.setCompleted(copy, true, now: t0)
        try tree.setCompleted(launch, true, now: t0)
        var query = TaskQuery()
        query.completedDisplay = .hide
        query.expanded = [launch]
        query.lingering = [launch]
        XCTAssertEqual(ids(tree.visibleRows(query)), [launch, copy])
    }

    func test_completedDisplayHide_hidesCompletedLeaves() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        let b = try tree.add("B")
        try tree.setCompleted(a, true, now: t0)
        var query = TaskQuery()
        query.completedDisplay = .hide
        XCTAssertEqual(ids(tree.visibleRows(query)), [b])
        query.completedDisplay = .showInPlace
        XCTAssertEqual(ids(tree.visibleRows(query)), [a, b])
    }

    func test_completedDisplayHide_keepsCompletedParentWithOpenChildAsContext() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let c = try tree.add("C", under: p)
        try tree.setCompleted(p, true, now: t0)
        var query = TaskQuery()
        query.completedDisplay = .hide
        query.expanded = [p]
        let rows = tree.visibleRows(query)
        XCTAssertEqual(ids(rows), [p, c])
        XCTAssertEqual(rows.map(\.isContextOnly), [true, false])
    }

    func test_completedDisplayHide_revealShowsCompleted() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        try tree.setCompleted(a, true, now: t0)
        var query = TaskQuery()
        query.completedDisplay = .hide
        query.revealCompleted = true
        XCTAssertEqual(ids(tree.visibleRows(query)), [a])
    }

    func test_completionCompleted_showsOnlyCompletedWithContext() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let c = try tree.add("C", under: p)
        try tree.add("D", under: p)
        try tree.add("Q")
        try tree.setCompleted(c, true, now: t0)
        var query = TaskQuery()
        query.completion = .completed
        let rows = tree.visibleRows(query)
        XCTAssertEqual(ids(rows), [p, c])
        XCTAssertEqual(rows.map(\.isContextOnly), [true, false])
    }

    func test_hiddenCompletedCount_skipsCompletedShownAsContext() throws {
        var tree = TaskTree(tasks: [])
        let parent = try tree.add("Plan trip")
        try tree.add("Pack", under: parent)
        let done = try tree.add("Book flights")
        try tree.setCompleted(parent, true, now: t0)
        try tree.setCompleted(done, true, now: t0)
        var query = TaskQuery()
        query.completedDisplay = .hide
        XCTAssertEqual(tree.hiddenCompletedCount(query), 1, "the parent stays on screen for its open subtask")
    }

    func test_completedHide_appliesToTasksKeptVisibleThisSession() throws {
        var tree = TaskTree(tasks: [])
        let fresh = try tree.add("Buy milk")
        try tree.setCompleted(fresh, true, now: t0)
        var query = TaskQuery()
        query.completedDisplay = .hide
        query.alwaysVisible = [fresh]
        XCTAssertTrue(tree.visibleRows(query).isEmpty)
        XCTAssertEqual(tree.hiddenCompletedCount(query), 1)
    }

    func test_hiddenCompletedCount_matchesWhatIsOffScreen() throws {
        var tree = TaskTree(tasks: [])
        let grand = try tree.add("Grand")
        let parent = try tree.add("Parent", under: grand)
        try tree.add("Open grandchild", under: parent)
        let lonely = try tree.add("Lonely")
        let hiddenChild = try tree.add("Hidden open child", under: lonely)
        try tree.setCompleted(grand, true, now: t0)
        try tree.setCompleted(parent, true, now: t0)
        try tree.setCompleted(lonely, true, now: t0)
        try tree.setHidden(hiddenChild, true, now: t0)
        var query = TaskQuery()
        query.completedDisplay = .hide
        // grand and parent stay as context for the open grandchild; lonely's only open child is hidden.
        XCTAssertEqual(tree.hiddenCompletedCount(query), 1)
        query.completion = .open
        XCTAssertEqual(tree.hiddenCompletedCount(query), 0, "the completion filter overrides the setting")
    }

    func test_completedHide_lingeringTaskStaysUntilReleased() throws {
        var tree = TaskTree(tasks: [])
        let done = try tree.add("Just done")
        try tree.setCompleted(done, true, now: t0)
        var query = TaskQuery()
        query.completedDisplay = .hide
        query.lingering = [done]
        XCTAssertEqual(tree.visibleRows(query).map(\.id), [done])
        XCTAssertEqual(tree.hiddenCompletedCount(query), 0)
        query.lingering = []
        XCTAssertTrue(tree.visibleRows(query).isEmpty)
    }

    func test_hiddenCompletedCount_countsSuppressedCompleted() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let c = try tree.add("C", under: p)
        let d = try tree.add("D")
        let h = try tree.add("H")
        try tree.setCompleted(c, true, now: t0)
        try tree.setCompleted(d, true, now: t0)
        try tree.setCompleted(h, true, now: t0)
        try tree.setHidden(h, true, now: t0)                    // hidden tasks don't count
        var query = TaskQuery()
        query.completedDisplay = .hide
        XCTAssertEqual(tree.hiddenCompletedCount(query), 1, "C stays visible: its top-level task P is open")
        query.completedDisplay = .showInPlace
        XCTAssertEqual(tree.hiddenCompletedCount(query), 0)
    }

    func test_alwaysVisible_keepsNonMatchingNewTask() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        try tree.setPriority(a, .urgent, now: t0)
        let fresh = try tree.add("Fresh")
        var query = TaskQuery()
        query.minimumPriority = .high
        query.alwaysVisible = [fresh]
        XCTAssertEqual(ids(tree.visibleRows(query)), [a, fresh])
    }

    func test_sortPriority_ordersUrgentToNoneWithinSiblingsOnly() throws {
        var tree = TaskTree(tasks: [])
        let low = try tree.add("Low")
        let none = try tree.add("None")
        let urgent = try tree.add("Urgent")
        let c1 = try tree.add("c1", under: low)
        let c2 = try tree.add("c2", under: low)
        try tree.setPriority(low, .low, now: t0)
        try tree.setPriority(urgent, .urgent, now: t0)
        try tree.setPriority(c2, .high, now: t0)
        var query = TaskQuery()
        query.sort = .priority
        query.expanded = [low]
        let rows = tree.visibleRows(query)
        XCTAssertEqual(ids(rows), [urgent, low, c2, c1, none])
        XCTAssertEqual(rows.map(\.depth), [1, 1, 2, 2, 1])
    }

    func test_sortAlphabetical_usesLocalizedStandardCompare() throws {
        var tree = TaskTree(tasks: [])
        try tree.add("Task 10")
        try tree.add("task 2")
        try tree.add("Apple")
        var query = TaskQuery()
        query.sort = .alphabetical
        XCTAssertEqual(tree.visibleRows(query).map(\.task.title), ["Apple", "task 2", "Task 10"])
    }

    func test_sortCreated_newestFirst_tiesBySortIndex() throws {
        var tree = TaskTree(tasks: [])
        let old = try tree.add("Old", at: t0)
        let tieA = try tree.add("TieA", at: t1)
        let tieB = try tree.add("TieB", at: t1)
        let new = try tree.add("New", at: t2)
        var query = TaskQuery()
        query.sort = .created
        XCTAssertEqual(ids(tree.visibleRows(query)), [new, tieA, tieB, old])
        try tree.rename(old, to: "Old!", now: t2.addingTimeInterval(1))
        query.sort = .updated
        XCTAssertEqual(ids(tree.visibleRows(query)).first, old)
    }

    func test_allowsStructuralEdits_onlyCustomUnfiltered() {
        var query = TaskQuery()
        XCTAssertTrue(query.allowsStructuralEdits)
        query.sort = .priority
        XCTAssertFalse(query.allowsStructuralEdits)
        query.sort = .custom
        query.category = .uncategorized
        XCTAssertFalse(query.allowsStructuralEdits)
        query.category = .all
        query.completion = .open
        XCTAssertFalse(query.allowsStructuralEdits)
        query.completion = .any
        query.minimumPriority = .low
        XCTAssertFalse(query.allowsStructuralEdits)
        query.minimumPriority = nil
        query.completedDisplay = .hide                          // a display setting, not a filter
        XCTAssertTrue(query.allowsStructuralEdits)
    }

    func test_search_matchesTitleNotesAndCategoryName() throws {
        var tree = TaskTree(tasks: [])
        let work = Category(name: "Work", symbolName: "briefcase", color: .indigo, createdAt: t0, updatedAt: t0)
        let byTitle = try tree.add("Invoice client")
        let byNotes = try tree.add("Call")
        try tree.setNotes(byNotes, "about the invoice", now: t0)
        let byCategory = try tree.add("Standup", category: work.id)
        try tree.add("Unrelated")
        XCTAssertEqual(tree.search("invoice", categories: [work]).map(\.id), [byTitle, byNotes])
        XCTAssertEqual(tree.search("work", categories: [work]).map(\.id), [byCategory])
        XCTAssertTrue(tree.search("   ", categories: [work]).isEmpty)
    }

    func test_search_isCaseAndDiacriticInsensitive() throws {
        var tree = TaskTree(tasks: [])
        let cafe = try tree.add("Visit Café Noir")
        XCTAssertEqual(tree.search("CAFE", categories: []).map(\.id), [cafe])
    }

    func test_search_excludesHiddenOutsideHiddenArea() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("Plan P")
        try tree.add("Plan child", under: p)
        let visible = try tree.add("Plan visible")
        try tree.setHidden(p, true, now: t0)
        XCTAssertEqual(tree.search("plan", categories: []).map(\.id), [visible])
    }

    func test_search_inHiddenArea_returnsOnlyHidden() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("Plan P")
        let child = try tree.add("Plan child", under: p)
        try tree.add("Plan visible")
        try tree.setHidden(p, true, now: t0)
        XCTAssertEqual(tree.search("plan", categories: [], inHiddenArea: true).map(\.id), [p, child])
    }

    func test_search_resultsCarryBreadcrumb() throws {
        var tree = TaskTree(tasks: [])
        let work = try tree.add("Work")
        let clients = try tree.add("Clients", under: work)
        let invoice = try tree.add("Send invoice", under: clients)
        let result = try XCTUnwrap(tree.search("invoice", categories: []).first)
        XCTAssertEqual(result.id, invoice)
        XCTAssertEqual(result.breadcrumb, ["Work", "Clients"])
    }
}
