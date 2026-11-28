import XCTest
import TrellisDomain
@testable import Trellis

final class LatticeLayoutTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func rows(_ build: (inout TaskTree) throws -> Set<UUID>) rethrows -> [VisibleRow] {
        var tree = TaskTree(tasks: [])
        var query = TaskQuery()
        query.expanded = try build(&tree)
        return tree.visibleRows(query)
    }

    func test_segments_onlyForExpandedParentsWithVisibleChildren() throws {
        let visible = try rows { tree in
            let a = try tree.create(title: "A", parentID: nil, now: t0).id
            try tree.create(title: "A1", parentID: a, now: t0)
            let b = try tree.create(title: "B", parentID: nil, now: t0).id   // collapsed parent
            try tree.create(title: "B1", parentID: b, now: t0)
            try tree.create(title: "C", parentID: nil, now: t0)              // leaf
            return [a]
        }
        let segments = LatticeLayout.segments(for: visible)
        XCTAssertEqual(segments.map(\.parentRow), [0])
    }

    func test_segment_spansToLastVisibleDescendant() throws {
        let visible = try rows { tree in
            let p = try tree.create(title: "P", parentID: nil, now: t0).id
            let a = try tree.create(title: "A", parentID: p, now: t0).id
            try tree.create(title: "A1", parentID: a, now: t0)
            try tree.create(title: "B", parentID: p, now: t0)
            try tree.create(title: "Q", parentID: nil, now: t0)
            return [p, a]
        }
        let segments = LatticeLayout.segments(for: visible)
        XCTAssertEqual(segments.map { [$0.parentRow, $0.lastRow, $0.depth] }, [[0, 3, 1], [1, 2, 2]])
    }

    func test_segment_fractionMatchesProgress() throws {
        let visible = try rows { tree in
            let p = try tree.create(title: "P", parentID: nil, now: t0).id
            let a = try tree.create(title: "A", parentID: p, now: t0).id
            try tree.create(title: "B", parentID: p, now: t0)
            try tree.setCompleted(a, true, now: t0)
            return [p]
        }
        let segment = try XCTUnwrap(LatticeLayout.segments(for: visible).first)
        XCTAssertEqual(segment.fraction, 0.5, accuracy: 0.0001)
        XCTAssertFalse(segment.isContext)
    }
}

extension LatticeLayoutTests {
    func test_segment_branchesMarkCompletedDirectChildren() throws {
        let visible = try rows { tree in
            let a = try tree.create(title: "A", parentID: nil, now: t0).id
            let b = try tree.create(title: "B", parentID: a, now: t0).id
            let b1 = try tree.create(title: "B1", parentID: b, now: t0).id
            try tree.create(title: "C", parentID: a, now: t0)
            try tree.setCompleted(b, true, now: t0)
            try tree.setCompleted(b1, true, now: t0)
            return [a, b]
        }
        // Rows: A(0) B(1) B1(2) C(3). A's branches go to its direct children only.
        let segment = try XCTUnwrap(LatticeLayout.segments(for: visible).first { $0.parentRow == 0 })
        XCTAssertEqual(segment.branches, [LatticeBranch(row: 1, isComplete: true), LatticeBranch(row: 3, isComplete: false)])
    }

    func test_titleX_stepsByIndentPerLevel() {
        XCTAssertEqual(Tokens.titleX(forDepth: 1), Tokens.rowLeading + Tokens.disclosureWidth + 2 * Tokens.rowGap + Tokens.checkboxWidth)
        XCTAssertEqual(Tokens.titleX(forDepth: 3) - Tokens.titleX(forDepth: 1), 2 * Tokens.indent)
    }
}
