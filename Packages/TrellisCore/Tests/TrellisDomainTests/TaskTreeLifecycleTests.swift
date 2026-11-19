import XCTest
@testable import TrellisDomain

final class TaskTreeLifecycleTests: XCTestCase {
    func test_deleteSubtree_removesAllDescendantsAndRenumbersSiblings() throws {
        var tree = TaskTree(tasks: [])
        try tree.add("A")
        let b = try tree.add("B")
        let b1 = try tree.add("B1", under: b)
        try tree.add("B1a", under: b1)
        try tree.add("C")
        let deleted = try tree.deleteSubtree(b)
        XCTAssertEqual(deleted.tasks.count, 3)
        XCTAssertEqual(deleted.rootID, b)
        XCTAssertNil(deleted.originalParentID)
        XCTAssertEqual(deleted.originalIndex, 1)
        XCTAssertEqual(tree.allTasks.count, 2)
        XCTAssertEqual(tree.titles(under: nil), ["A", "C"])
        XCTAssertEqual(tree.children(of: nil).map(\.sortIndex), [0, 1])
    }

    func test_deleteThenRestore_returnsIdenticalTree() throws {
        var tree = TaskTree(tasks: [])
        try tree.add("A")
        let b = try tree.add("B")
        let b1 = try tree.add("B1", under: b)
        try tree.add("B1a", under: b1)
        try tree.add("C")
        let original = tree
        let deleted = try tree.deleteSubtree(b)
        try tree.restore(deleted)
        XCTAssertEqual(tree, original)
    }

    func test_restore_afterSiblingsChanged_clampsIndex() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        let b = try tree.add("B")
        let c = try tree.add("C")
        let d = try tree.add("D")
        let deleted = try tree.deleteSubtree(d)                 // original index 3
        _ = try tree.deleteSubtree(b)
        _ = try tree.deleteSubtree(c)
        try tree.restore(deleted)
        XCTAssertEqual(tree.children(of: nil).map(\.id), [a, d])
        XCTAssertEqual(tree.task(d)?.sortIndex, 1)
    }

    func test_restore_whenParentGone_restoresAsRoot() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let child = try tree.add("Child", under: p)
        try tree.add("Grandchild", under: child)
        let deleted = try tree.deleteSubtree(child)
        _ = try tree.deleteSubtree(p)
        try tree.restore(deleted)
        XCTAssertNil(tree.task(child)?.parentID)
        XCTAssertEqual(tree.descendants(of: child).map(\.title), ["Grandchild"])
    }

    func test_restore_idCollision_throwsAndKeepsTree() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        let deleted = try tree.deleteSubtree(a)
        try tree.restore(deleted)
        let before = tree
        XCTAssertThrowsError(try tree.restore(deleted)) {
            XCTAssertEqual($0 as? TaskTreeError, .invalidIndex)
        }
        XCTAssertEqual(tree, before)
    }

    func test_restore_whenNoLongerFitsUnderParent_restoresAsRoot() throws {
        var tree = TaskTree(tasks: [])
        let l1 = try tree.add("L1")
        let l2 = try tree.add("L2", under: l1)
        let x = try tree.add("X", under: l2)                    // depth 3, height 2
        try tree.add("X1", under: x)
        let deleted = try tree.deleteSubtree(x)
        let r = try tree.add("R")
        let r2 = try tree.add("R2", under: r)
        try tree.move(l1, toParent: r2, at: 0, now: t1)          // L2 now at depth 4
        try tree.restore(deleted)
        XCTAssertNil(tree.task(x)?.parentID)
    }

    func test_descendantCount_countsAllLevels() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let a = try tree.add("A", under: p)
        try tree.add("A1", under: a)
        try tree.add("A2", under: a)
        try tree.add("B", under: p)
        XCTAssertEqual(tree.descendantCount(of: p), 4)
        XCTAssertEqual(tree.descendantCount(of: a), 2)
    }

    func test_completeParent_doesNotCompleteChildren() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let c = try tree.add("C", under: p)
        try tree.setCompleted(p, true, now: t1)
        XCTAssertEqual(tree.task(p)?.isCompleted, true)
        XCTAssertEqual(tree.task(c)?.isCompleted, false)
    }

    func test_reopenParent_doesNotReopenChildren() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let c = try tree.add("C", under: p)
        try tree.setCompleted(c, true, now: t1)
        try tree.setCompleted(p, true, now: t1)
        try tree.setCompleted(p, false, now: t2)
        XCTAssertEqual(tree.task(p)?.isCompleted, false)
        XCTAssertEqual(tree.task(c)?.isCompleted, true)
    }

    func test_setCompleted_setsAndClearsCompletedAt() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        try tree.setCompleted(a, true, now: t1)
        XCTAssertEqual(tree.task(a)?.completedAt, t1)
        XCTAssertEqual(tree.task(a)?.updatedAt, t1)
        try tree.setCompleted(a, false, now: t2)
        XCTAssertNil(tree.task(a)?.completedAt)
        XCTAssertEqual(tree.task(a)?.isCompleted, false)
    }

    func test_progress_countsAllDescendantLevels() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let a = try tree.add("A", under: p)
        let a1 = try tree.add("A1", under: a)
        try tree.add("A2", under: a)
        try tree.add("B", under: p)
        try tree.setCompleted(a, true, now: t1)
        try tree.setCompleted(a1, true, now: t1)
        XCTAssertEqual(tree.progress(of: p), TaskProgress(completed: 2, total: 4))
        XCTAssertEqual(tree.progress(of: a), TaskProgress(completed: 1, total: 2))
    }

    func test_progress_childless_isNil() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        XCTAssertNil(tree.progress(of: a))
    }

    func test_progress_ignoresParentsOwnCompletion() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        try tree.add("C", under: p)
        try tree.setCompleted(p, true, now: t1)
        XCTAssertEqual(tree.progress(of: p), TaskProgress(completed: 0, total: 1))
    }

    func test_progress_includesHiddenDescendants() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let c = try tree.add("C", under: p)
        try tree.add("D", under: p)
        try tree.setCompleted(c, true, now: t1)
        try tree.update(c, now: t1) { $0.hiddenAt = t1 }
        XCTAssertEqual(tree.progress(of: p), TaskProgress(completed: 1, total: 2))
    }

    func test_progress_recalculatesAfterMove() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let c = try tree.add("C", under: p)
        try tree.add("D", under: p)
        try tree.setCompleted(c, true, now: t1)
        try tree.move(c, toParent: nil, at: 0, now: t2)
        XCTAssertEqual(tree.progress(of: p), TaskProgress(completed: 0, total: 1))
    }
}
