import XCTest
@testable import TrellisDomain

final class ChangeSetTests: XCTestCase {
    func test_changeSet_detectsInsertUpdateDelete() throws {
        var old = TaskTree(tasks: [])
        let keep = try old.add("Keep")
        let edit = try old.add("Edit")
        let gone = try old.add("Gone")
        var new = old
        try new.rename(edit, to: "Edited", now: t1)
        _ = try new.deleteSubtree(gone)
        let added = try new.add("Added", at: t1)
        let changes = TaskChangeSet.between(old, new)
        XCTAssertEqual(Set(changes.upserts.map(\.id)), [edit, added])
        XCTAssertEqual(changes.deletions, [gone])
        XCTAssertFalse(changes.upserts.contains { $0.id == keep })
        XCTAssertFalse(changes.isEmpty)
    }

    func test_changeSet_identicalTrees_isEmpty() throws {
        var tree = TaskTree(tasks: [])
        try tree.add("A")
        XCTAssertTrue(TaskChangeSet.between(tree, tree).isEmpty)
    }

    func test_categoryChangeSet_detectsRemoval() throws {
        var catalog = CategoryCatalog(categories: CategoryCatalog.defaults(now: t0))
        let old = catalog.ordered
        let removed = try catalog.remove(old[0].id)
        let changes = CategoryChangeSet.between(old, catalog.ordered)
        XCTAssertEqual(changes.deletions, [removed.id])
        XCTAssertEqual(changes.upserts.count, 4)                 // renumbered sortIndex
        XCTAssertFalse(changes.isEmpty)
    }
}
