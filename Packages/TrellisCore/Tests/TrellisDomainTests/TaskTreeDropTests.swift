import XCTest
@testable import TrellisDomain

final class TaskTreeDropTests: XCTestCase {
    private func rows(_ tree: TaskTree, expanded: Set<UUID> = []) -> [VisibleRow] {
        var query = TaskQuery()
        query.expanded = expanded
        return tree.visibleRows(query)
    }

    func test_drop_betweenRoots_reordersAtRoot() throws {
        var tree = TaskTree(tasks: [])
        try tree.add("A")
        try tree.add("B")
        let c = try tree.add("C")
        let target = tree.dropTarget(moving: c, rows: rows(tree), insertionIndex: 1, proposedDepth: 1)
        XCTAssertEqual(target, DropTarget(parentID: nil, index: 1))
    }

    func test_drop_belowRowAtDeeperDepth_becomesFirstChild() throws {
        var tree = TaskTree(tasks: [])
        try tree.add("A")
        let b = try tree.add("B")
        let c = try tree.add("C")
        let target = tree.dropTarget(moving: c, rows: rows(tree), insertionIndex: 2, proposedDepth: 2)
        XCTAssertEqual(target, DropTarget(parentID: b, index: 0))
    }

    func test_drop_depthClampedToAllowedRange() throws {
        var tree = TaskTree(tasks: [])
        try tree.add("A")
        let b = try tree.add("B")
        let c = try tree.add("C")
        XCTAssertEqual(tree.dropTarget(moving: c, rows: rows(tree), insertionIndex: 2, proposedDepth: 9),
                       DropTarget(parentID: b, index: 0))
        XCTAssertEqual(tree.dropTarget(moving: c, rows: rows(tree), insertionIndex: 2, proposedDepth: 0),
                       DropTarget(parentID: nil, index: 2))
    }

    func test_drop_afterNestedRow_shallowDepthTargetsAncestorLevel() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let p1 = try tree.add("P1", under: p)
        try tree.add("P1a", under: p1)
        let q = try tree.add("Q")
        let visible = rows(tree, expanded: [p, p1])
        XCTAssertEqual(tree.dropTarget(moving: q, rows: visible, insertionIndex: 3, proposedDepth: 1),
                       DropTarget(parentID: nil, index: 1))
        XCTAssertEqual(tree.dropTarget(moving: q, rows: visible, insertionIndex: 3, proposedDepth: 2),
                       DropTarget(parentID: p, index: 1))
        XCTAssertEqual(tree.dropTarget(moving: q, rows: visible, insertionIndex: 3, proposedDepth: 3),
                       DropTarget(parentID: p1, index: 1))
    }

    func test_drop_ontoOwnSubtree_neverTargetsOwnBranch() throws {
        var tree = TaskTree(tasks: [])
        let x = try tree.add("X")
        let p = try tree.add("P")
        let p1 = try tree.add("P1", under: p)
        let visible = rows(tree, expanded: [p])
        for gap in 0...visible.count {
            for depth in 1...4 {
                let target = tree.dropTarget(moving: p, rows: visible, insertionIndex: gap, proposedDepth: depth)
                XCTAssertNotEqual(target?.parentID, p, "gap \(gap) depth \(depth)")
                XCTAssertNotEqual(target?.parentID, p1, "gap \(gap) depth \(depth)")
            }
        }
        XCTAssertEqual(tree.dropTarget(moving: p, rows: visible, insertionIndex: 3, proposedDepth: 3),
                       DropTarget(parentID: x, index: 0))
    }

    func test_drop_exceedingDepth_returnsNil() throws {
        var tree = TaskTree(tasks: [])
        let l1 = try tree.add("L1")
        let l2 = try tree.add("L2", under: l1)
        try tree.add("L3", under: l2)
        let t = try tree.add("T")
        try tree.add("T1", under: t)
        let visible = rows(tree, expanded: [l1, l2])
        XCTAssertNil(tree.dropTarget(moving: t, rows: visible, insertionIndex: 3, proposedDepth: 4))
    }

    func test_drop_belowCollapsedParent_cannotNestInside() throws {
        var tree = TaskTree(tasks: [])
        let a = try tree.add("A")
        try tree.add("A1", under: a)
        let b = try tree.add("B")
        let target = tree.dropTarget(moving: b, rows: rows(tree), insertionIndex: 1, proposedDepth: 2)
        XCTAssertEqual(target, DropTarget(parentID: nil, index: 1))
    }

    func test_drop_resultAppliesWithMove() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        let p1 = try tree.add("P1", under: p)
        try tree.add("P1a", under: p1)
        let q = try tree.add("Q")
        let target = try XCTUnwrap(tree.dropTarget(moving: q, rows: rows(tree, expanded: [p, p1]), insertionIndex: 3, proposedDepth: 2))
        try tree.move(q, toParent: target.parentID, at: target.index, now: t1)
        XCTAssertEqual(tree.titles(under: p), ["P1", "Q"])
        XCTAssertEqual(tree.titles(under: nil), ["P"])
    }
}
