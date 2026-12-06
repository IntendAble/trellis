import XCTest
@testable import TrellisDomain

final class RepairTests: XCTestCase {
    private func item(_ title: String, id: UUID = UUID(), parent: UUID? = nil, index: Int = 0, created: Date = t0, updated: Date = t0, category: UUID? = nil) -> TaskItem {
        TaskItem(id: id, parentID: parent, title: title, categoryID: category, sortIndex: index, createdAt: created, updatedAt: updated)
    }

    func test_repair_validInput_reportIsEmptyAndTreeEqual() throws {
        var tree = TaskTree(tasks: [])
        let p = try tree.add("P")
        try tree.add("C", under: p)
        try tree.add("Q")
        let (repaired, report) = TaskTree.repaired(tree.allTasks, validCategoryIDs: [])
        XCTAssertTrue(report.isEmpty)
        XCTAssertEqual(repaired, tree)
    }

    func test_repair_missingParent_becomesRoot() {
        let root = item("Root", index: 0)
        let orphan = item("Orphan", parent: UUID(), index: 0)
        let (tree, report) = TaskTree.repaired([root, orphan], validCategoryIDs: [])
        XCTAssertEqual(report.orphans, 1)
        XCTAssertNil(tree.task(orphan.id)?.parentID)
        XCTAssertEqual(tree.titles(under: nil), ["Root", "Orphan"])
    }

    func test_repair_cycle_earliestCreatedBecomesRoot() {
        let aID = UUID(), bID = UUID()
        let a = item("A", id: aID, parent: bID, created: t0)
        let b = item("B", id: bID, parent: aID, created: t1)
        let (tree, report) = TaskTree.repaired([a, b], validCategoryIDs: [])
        XCTAssertEqual(report.cycles, 1)
        XCTAssertNil(tree.task(aID)?.parentID)
        XCTAssertEqual(tree.task(bID)?.parentID, aID)
    }

    func test_repair_depthOverflow_reparentsToLevel4() {
        var chain: [TaskItem] = []
        var parent: UUID?
        for level in 1...6 {
            let task = item("L\(level)", parent: parent)
            chain.append(task)
            parent = task.id
        }
        let (tree, report) = TaskTree.repaired(chain, validCategoryIDs: [])
        XCTAssertEqual(report.depthViolations, 2)
        XCTAssertEqual(tree.allTasks.count, 6)
        XCTAssertEqual(tree.allTasks.map { tree.depth(of: $0.id) }.max(), 4)
        XCTAssertEqual(tree.task(chain[4].id)?.parentID, chain[2].id)   // L5 under L3
        XCTAssertEqual(tree.task(chain[5].id)?.parentID, chain[2].id)   // L6 under L3
    }

    func test_repair_danglingCategory_cleared() {
        let valid = UUID()
        let a = item("A", index: 0, category: valid)
        let b = item("B", index: 1, category: UUID())
        let (tree, report) = TaskTree.repaired([a, b], validCategoryIDs: [valid])
        XCTAssertEqual(report.danglingCategories, 1)
        XCTAssertEqual(tree.task(a.id)?.categoryID, valid)
        XCTAssertNil(tree.task(b.id)?.categoryID)
    }

    func test_repair_sortIndexGaps_renumbered() {
        let a = item("A", index: 0, created: t0)
        let b = item("B", index: 0, created: t1)
        let c = item("C", index: 5, created: t0)
        let (tree, report) = TaskTree.repaired([c, b, a], validCategoryIDs: [])
        XCTAssertEqual(report.reindexedGroups, 1)
        XCTAssertEqual(tree.titles(under: nil), ["A", "B", "C"])
        XCTAssertEqual(tree.children(of: nil).map(\.sortIndex), [0, 1, 2])
    }

    func test_repair_duplicateIDs_keepsLatestUpdated() {
        let id = UUID()
        let older = item("Older", id: id, updated: t0)
        let newer = item("Newer", id: id, updated: t1)
        let (tree, report) = TaskTree.repaired([newer, older], validCategoryIDs: [])
        XCTAssertEqual(report.duplicates, 1)
        XCTAssertEqual(tree.allTasks.count, 1)
        XCTAssertEqual(tree.task(id)?.title, "Newer")
    }

    func test_repair_neverDropsRecords() {
        var generator = SystemRandomNumberGenerator()
        var ids: [UUID] = (0..<50).map { _ in UUID() }
        ids.append(contentsOf: ids.prefix(5))                    // duplicates
        let tasks = ids.enumerated().map { offset, id in
            let parent: UUID? = Bool.random(using: &generator) ? (ids.randomElement(using: &generator) ?? nil) : UUID()
            return item("T\(offset)", id: id, parent: offset % 7 == 0 ? nil : parent,
                        index: Int.random(in: 0...3, using: &generator),
                        created: t0.addingTimeInterval(Double(offset)), updated: t0.addingTimeInterval(Double(offset)))
        }
        let (tree, _) = TaskTree.repaired(tasks, validCategoryIDs: [])
        XCTAssertEqual(tree.allTasks.count, Set(ids).count)
        XCTAssertTrue(tree.allTasks.allSatisfy { tree.depth(of: $0.id) <= TaskTree.maxDepth })
        let (again, secondReport) = TaskTree.repaired(tree.allTasks, validCategoryIDs: [])
        XCTAssertTrue(secondReport.isEmpty)
        XCTAssertEqual(again, tree)
    }

    /// Imported files are untrusted: a long chain (or a long cycle) must repair in about linear time.
    func test_repair_longChainsAndCycles_areFast() {
        let count = 1_500
        var ids = (0..<count).map { _ in UUID() }
        var tasks = ids.enumerated().map { index, id in
            TaskItem(id: id, parentID: index == 0 ? nil : ids[index - 1], title: "T\(index)",
                     createdAt: t0.addingTimeInterval(Double(index)), updatedAt: t0)
        }
        ids = (0..<count).map { _ in UUID() }
        tasks += ids.enumerated().map { index, id in      // one big cycle
            TaskItem(id: id, parentID: ids[(index + 1) % count], title: "C\(index)",
                     createdAt: t0.addingTimeInterval(Double(index)), updatedAt: t0)
        }
        let start = Date()
        let (tree, report) = TaskTree.repaired(tasks, validCategoryIDs: [])
        XCTAssertLessThan(Date().timeIntervalSince(start), 1.0)
        XCTAssertEqual(tree.allTasks.count, 2 * count)
        XCTAssertEqual(report.cycles, 1)
        XCTAssertTrue(tree.allTasks.allSatisfy { tree.depth(of: $0.id) <= 4 })
    }
}
