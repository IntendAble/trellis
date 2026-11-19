import XCTest
@testable import TrellisDomain

final class TaskTreeCoreTests: XCTestCase {
    func test_create_root_appendsAtEndOfRoots() throws {
        var tree = TaskTree(tasks: [])
        try tree.add("A")
        try tree.add("B")
        let task = try tree.create(title: "C", parentID: nil, now: t1)
        XCTAssertEqual(task.sortIndex, 2)
        XCTAssertNil(task.parentID)
        XCTAssertEqual(task.createdAt, t1)
        XCTAssertEqual(task.updatedAt, t1)
        XCTAssertEqual(task.priority, .none)
        XCTAssertFalse(task.isCompleted)
        XCTAssertFalse(task.isPinned)
        XCTAssertFalse(task.isHidden)
        XCTAssertEqual(tree.titles(under: nil), ["A", "B", "C"])
    }

    func test_create_child_appendsAsLastChild() throws {
        var tree = TaskTree(tasks: [])
        let parent = try tree.add("P")
        try tree.add("A", under: parent)
        let child = try tree.create(title: "B", parentID: parent, now: t0)
        XCTAssertEqual(child.parentID, parent)
        XCTAssertEqual(child.sortIndex, 1)
        XCTAssertEqual(tree.titles(under: parent), ["A", "B"])
    }

    func test_create_emptyTitle_throwsEmptyTitle() {
        var tree = TaskTree(tasks: [])
        XCTAssertThrowsError(try tree.create(title: "   ", parentID: nil, now: t0)) {
            XCTAssertEqual($0 as? TaskTreeError, .emptyTitle)
        }
        XCTAssertTrue(tree.allTasks.isEmpty)
    }

    func test_create_underLevel4_throwsMaxDepthExceeded() throws {
        var tree = TaskTree(tasks: [])
        let l1 = try tree.add("L1")
        let l2 = try tree.add("L2", under: l1)
        let l3 = try tree.add("L3", under: l2)
        let l4 = try tree.add("L4", under: l3)
        XCTAssertTrue(tree.canAddChild(to: l3))
        XCTAssertFalse(tree.canAddChild(to: l4))
        XCTAssertThrowsError(try tree.create(title: "L5", parentID: l4, now: t0)) {
            XCTAssertEqual($0 as? TaskTreeError, .maxDepthExceeded)
        }
        XCTAssertEqual(tree.allTasks.count, 4)
    }

    func test_create_unknownParent_throwsNotFound() {
        var tree = TaskTree(tasks: [])
        let missing = UUID()
        XCTAssertThrowsError(try tree.create(title: "A", parentID: missing, now: t0)) {
            XCTAssertEqual($0 as? TaskTreeError, .notFound(missing))
        }
    }

    func test_depthAndAncestors_fourLevelChain() throws {
        var tree = TaskTree(tasks: [])
        let l1 = try tree.add("L1")
        let l2 = try tree.add("L2", under: l1)
        let l3 = try tree.add("L3", under: l2)
        let l4 = try tree.add("L4", under: l3)
        XCTAssertEqual([l1, l2, l3, l4].map { tree.depth(of: $0) }, [1, 2, 3, 4])
        XCTAssertEqual(tree.ancestors(of: l4).map(\.id), [l1, l2, l3])
        XCTAssertEqual(tree.subtreeHeight(of: l1), 4)
        XCTAssertEqual(tree.subtreeHeight(of: l4), 1)
        XCTAssertEqual(tree.descendants(of: l1).map(\.id), [l2, l3, l4])
    }

    func test_rename_updatesTitleAndTimestamp() throws {
        var tree = TaskTree(tasks: [])
        let id = try tree.add("Old", at: t0)
        try tree.rename(id, to: "  New\ntitle ", now: t1)
        let task = try XCTUnwrap(tree.task(id))
        XCTAssertEqual(task.title, "New title")
        XCTAssertEqual(task.updatedAt, t1)
        XCTAssertEqual(task.createdAt, t0)
    }

    func test_rename_toWhitespace_throwsAndKeepsTitle() throws {
        var tree = TaskTree(tasks: [])
        let id = try tree.add("Keep", at: t0)
        XCTAssertThrowsError(try tree.rename(id, to: " \n ", now: t1)) {
            XCTAssertEqual($0 as? TaskTreeError, .emptyTitle)
        }
        XCTAssertEqual(tree.task(id)?.title, "Keep")
        XCTAssertEqual(tree.task(id)?.updatedAt, t0)
    }

    func test_setNotes_storesNotesAndBumpsUpdatedAt() throws {
        var tree = TaskTree(tasks: [])
        let id = try tree.add("A", at: t0)
        try tree.setNotes(id, "Line 1\nLine 2", now: t1)
        XCTAssertEqual(tree.task(id)?.notes, "Line 1\nLine 2")
        XCTAssertEqual(tree.task(id)?.updatedAt, t1)
    }
}
