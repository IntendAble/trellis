import XCTest
@testable import TrellisDomain

final class TaskTreeAttributesTests: XCTestCase {
    func test_setPriority_changesOnlyThatTask() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        let b = try tree.add("B", under: a)
        try tree.setPriority(b, .urgent, now: t1)
        XCTAssertEqual(tree.task(b)?.priority, .urgent)
        XCTAssertEqual(tree.task(b)?.updatedAt, t1)
        XCTAssertEqual(tree.task(a)?.priority, TaskPriority.none)
        XCTAssertEqual(tree.task(a)?.updatedAt, t0)
    }

    func test_parentAndChild_canHaveDifferentCategories() throws {
        var tree = TaskTree(tasks: [])
        let work = UUID(), personal = UUID()
        let p = try tree.add("P", category: work)
        let c = try tree.add("C", under: p)
        XCTAssertNil(tree.task(c)?.categoryID)
        try tree.setCategory(c, personal, now: t1)
        XCTAssertEqual(tree.task(p)?.categoryID, work)
        XCTAssertEqual(tree.task(c)?.categoryID, personal)
    }

    func test_clearCategory_unassignsAllIncludingHiddenAndCompleted() throws {
        var tree = TaskTree(tasks: [])
        let work = UUID(), other = UUID()
        let a = try tree.add("A", category: work)
        let b = try tree.add("B", category: work)
        let c = try tree.add("C", under: a, category: work)
        let d = try tree.add("D", category: other)
        try tree.setHidden(b, true, now: t0)
        try tree.setCompleted(c, true, now: t0)
        let affected = tree.clearCategory(work, now: t1)
        XCTAssertEqual(Set(affected), [a, b, c])
        XCTAssertTrue([a, b, c].allSatisfy { tree.task($0)?.categoryID == nil })
        XCTAssertEqual(tree.task(d)?.categoryID, other)
        XCTAssertEqual(tree.task(a)?.updatedAt, t1)
    }

    func test_pin_nestedTask_keepsIdentityAndShowsBreadcrumb() throws {
        var tree = TaskTree(tasks: [])
        let work = try tree.add("Work")
        let launch = try tree.add("Launch", under: work)
        let l3 = try tree.add("Write copy", under: launch)
        try tree.setPinned(l3, true, now: t1)
        XCTAssertEqual(tree.pinnedTasks().map(\.id), [l3])
        XCTAssertEqual(tree.task(l3)?.parentID, launch)
        XCTAssertEqual(tree.breadcrumb(for: l3), ["Work", "Launch"])
        XCTAssertEqual(tree.allTasks.count, 3)
    }

    func test_pinTwice_keepsOriginalPinnedAt() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        let b = try tree.add("B")
        try tree.setPinned(a, true, now: t1)
        try tree.setPinned(b, true, now: t2)
        try tree.setPinned(a, true, now: t2)
        XCTAssertEqual(tree.task(a)?.pinnedAt, t1)
        XCTAssertEqual(tree.pinnedTasks().map(\.id), [a, b])
        try tree.setPinned(a, false, now: t2)
        XCTAssertNil(tree.task(a)?.pinnedAt)
    }

    func test_pinnedTasks_excludesEffectivelyHidden() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let c = try tree.add("C", under: p)
        try tree.setPinned(c, true, now: t1)
        try tree.setHidden(p, true, now: t1)
        XCTAssertTrue(tree.pinnedTasks().isEmpty)
    }

    func test_editPinnedTask_updatesSameRecord() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        try tree.setPinned(a, true, now: t1)
        try tree.rename(tree.pinnedTasks()[0].id, to: "Renamed", now: t2)
        XCTAssertEqual(tree.pinnedTasks().map(\.title), ["Renamed"])
        XCTAssertEqual(tree.task(a)?.title, "Renamed")
    }

    func test_hideParent_hidesWholeSubtree() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let c = try tree.add("C", under: p)
        let g = try tree.add("G", under: c)
        let other = try tree.add("Other")
        try tree.setHidden(p, true, now: t1)
        XCTAssertTrue([p, c, g].allSatisfy { tree.isEffectivelyHidden($0) })
        XCTAssertFalse(tree.isEffectivelyHidden(other))
        XCTAssertNil(tree.task(c)?.hiddenAt)
    }

    func test_unhideParent_keepsIndependentlyHiddenChildHidden() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let c = try tree.add("C", under: p)
        let d = try tree.add("D", under: p)
        try tree.setHidden(c, true, now: t1)
        try tree.setHidden(p, true, now: t2)
        try tree.setHidden(p, false, now: t2)
        XCTAssertFalse(tree.isEffectivelyHidden(p))
        XCTAssertTrue(tree.isEffectivelyHidden(c))
        XCTAssertFalse(tree.isEffectivelyHidden(d))
    }

    func test_hiddenRoots_listsOnlyOwnHidden_newestFirst() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        try tree.add("A1", under: a)
        let b = try tree.add("B")
        try tree.setHidden(a, true, now: t1)
        try tree.setHidden(b, true, now: t2)
        try tree.setHidden(a, true, now: t2)                    // keeps t1
        XCTAssertEqual(tree.hiddenRoots().map(\.id), [b, a])
    }
}
