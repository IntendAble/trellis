import XCTest
import TrellisDomain
@testable import Trellis

final class UndoHistoryTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func snapshot(_ titles: [String]) throws -> StoreSnapshot {
        var tree = TaskTree(tasks: [])
        for title in titles { try tree.create(title: title, parentID: nil, now: t0) }
        return StoreSnapshot(tree: tree, catalog: CategoryCatalog(categories: []))
    }

    func test_history_undoRedoRoundTrip() throws {
        var history = UndoHistory()
        let a = try snapshot(["A"])
        let ab = try snapshot(["A", "B"])
        history.record(a)                                       // state before the change to `ab`
        XCTAssertTrue(history.canUndo)
        XCTAssertFalse(history.canRedo)
        XCTAssertEqual(history.undo(current: ab), a)
        XCTAssertTrue(history.canRedo)
        XCTAssertEqual(history.redo(current: a), ab)
        XCTAssertFalse(history.canRedo)
        XCTAssertNil(history.redo(current: ab))
    }

    func test_history_recordClearsRedo() throws {
        var history = UndoHistory()
        let a = try snapshot(["A"])
        let b = try snapshot(["B"])
        history.record(a)
        _ = history.undo(current: b)
        XCTAssertTrue(history.canRedo)
        history.record(a)
        XCTAssertFalse(history.canRedo)
    }

    func test_history_dropsOldestBeyondLimit() throws {
        var history = UndoHistory()
        let s = try snapshot(["A"])
        for _ in 0..<(UndoHistory.limit + 1) { history.record(s) }
        var undos = 0
        while history.undo(current: s) != nil { undos += 1 }
        XCTAssertEqual(undos, 50)
        XCTAssertEqual(UndoHistory.limit, 50)
    }
}
