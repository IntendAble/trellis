import XCTest
@testable import TrellisDomain

final class TaskTreeHierarchyTests: XCTestCase {
    func test_move_betweenParents_preservesIdentityAndFields() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let q = try tree.add("Q")
        let a = try tree.add("A", under: p)
        try tree.setNotes(a, "note", now: t0)
        let before = try XCTUnwrap(tree.task(a))
        try tree.move(a, toParent: q, at: 0, now: t1)
        let after = try XCTUnwrap(tree.task(a))
        XCTAssertEqual(after.id, before.id)
        XCTAssertEqual(after.parentID, q)
        XCTAssertEqual(after.updatedAt, t1)
        var normalized = after
        normalized.parentID = before.parentID
        normalized.sortIndex = before.sortIndex
        normalized.updatedAt = before.updatedAt
        XCTAssertEqual(normalized, before)
    }

    func test_move_renumbersSourceAndDestinationContiguously() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let q = try tree.add("Q")
        let a = try tree.add("A", under: p)
        try tree.add("B", under: p)
        try tree.add("C", under: p)
        try tree.add("X", under: q)
        try tree.add("Y", under: q)
        try tree.move(a, toParent: q, at: 1, now: t1)
        XCTAssertEqual(tree.children(of: p).map(\.sortIndex), [0, 1])
        XCTAssertEqual(tree.children(of: q).map(\.sortIndex), [0, 1, 2])
        XCTAssertEqual(tree.titles(under: q), ["X", "A", "Y"])
    }

    func test_move_reorderWithinSameParent() throws {
        var tree = TaskTree(tasks: [])
        try tree.add("A")
        try tree.add("B")
        let c = try tree.add("C")
        try tree.move(c, toParent: nil, at: 0, now: t1)
        XCTAssertEqual(tree.titles(under: nil), ["C", "A", "B"])
        XCTAssertEqual(tree.children(of: nil).map(\.sortIndex), [0, 1, 2])
    }

    func test_move_intoOwnDescendant_throwsCycle() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        let b = try tree.add("B", under: a)
        let before = tree
        XCTAssertThrowsError(try tree.move(a, toParent: b, at: 0, now: t1)) {
            XCTAssertEqual($0 as? TaskTreeError, .cycle)
        }
        XCTAssertEqual(tree, before)
        XCTAssertFalse(tree.canMove(a, toParent: b))
    }

    func test_move_ontoSelf_throwsCycle() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        XCTAssertThrowsError(try tree.move(a, toParent: a, at: 0, now: t1)) {
            XCTAssertEqual($0 as? TaskTreeError, .cycle)
        }
    }

    func test_move_subtreeTooDeep_throwsMaxDepthExceeded() throws {
        var tree = TaskTree(tasks: [])
        let r = try tree.add("R")
        let target = try tree.add("Target", under: r)          // depth 2
        let a = try tree.add("A")                               // height 3
        let b = try tree.add("B", under: a)
        try tree.add("C", under: b)
        let before = tree
        XCTAssertThrowsError(try tree.move(a, toParent: target, at: 0, now: t1)) {
            XCTAssertEqual($0 as? TaskTreeError, .maxDepthExceeded)
        }
        XCTAssertEqual(tree, before)
        XCTAssertFalse(tree.canMove(a, toParent: target))
        XCTAssertTrue(tree.canMove(a, toParent: r))             // 1 + 3 = 4 fits
    }

    func test_move_invalidIndex_throws() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        try tree.add("B")
        XCTAssertThrowsError(try tree.move(a, toParent: nil, at: 2, now: t1)) {   // after removal only 1 sibling
            XCTAssertEqual($0 as? TaskTreeError, .invalidIndex)
        }
        XCTAssertThrowsError(try tree.move(a, toParent: nil, at: -1, now: t1)) {
            XCTAssertEqual($0 as? TaskTreeError, .invalidIndex)
        }
    }

    func test_indent_becomesLastChildOfPreviousSibling() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        try tree.add("A1", under: a)
        let b = try tree.add("B")
        XCTAssertTrue(tree.canIndent(b))
        try tree.indent(b, now: t1)
        XCTAssertEqual(tree.task(b)?.parentID, a)
        XCTAssertEqual(tree.titles(under: a), ["A1", "B"])
        XCTAssertEqual(tree.titles(under: nil), ["A"])
    }

    func test_indent_firstSibling_throwsNoPreviousSibling() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        XCTAssertFalse(tree.canIndent(a))
        XCTAssertThrowsError(try tree.indent(a, now: t1)) {
            XCTAssertEqual($0 as? TaskTreeError, .noPreviousSibling)
        }
    }

    func test_indent_wouldExceedDepth_throwsAndCanIndentFalse() throws {
        var tree = TaskTree(tasks: [])
        let l1 = try tree.add("L1")
        let l2 = try tree.add("L2", under: l1)
        try tree.add("L3a", under: l2)
        let l3b = try tree.add("L3b", under: l2)
        try tree.add("L4", under: l3b)                          // L3b has height 2
        XCTAssertFalse(tree.canIndent(l3b))
        XCTAssertThrowsError(try tree.indent(l3b, now: t1)) {
            XCTAssertEqual($0 as? TaskTreeError, .maxDepthExceeded)
        }
    }

    func test_outdent_becomesNextSiblingOfParent() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        try tree.add("A", under: p)
        let b = try tree.add("B", under: p)
        try tree.add("C", under: p)
        try tree.add("Q")
        XCTAssertTrue(tree.canOutdent(b))
        try tree.outdent(b, now: t1)
        XCTAssertEqual(tree.titles(under: nil), ["P", "B", "Q"])
        XCTAssertEqual(tree.titles(under: p), ["A", "C"])
        XCTAssertEqual(tree.children(of: nil).map(\.sortIndex), [0, 1, 2])
    }

    func test_outdent_root_throwsAlreadyRoot() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        XCTAssertFalse(tree.canOutdent(a))
        XCTAssertThrowsError(try tree.outdent(a, now: t1)) {
            XCTAssertEqual($0 as? TaskTreeError, .alreadyRoot)
        }
    }
}
