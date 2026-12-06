import SwiftData
import XCTest
import TrellisDomain
@testable import TrellisPersistence

final class SwiftDataStoreTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private var directory: URL!
    private var storeURL: URL { directory.appendingPathComponent("Trellis.store") }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeStore() throws -> SwiftDataStore {
        SwiftDataStore(modelContainer: try PersistenceStack.makeContainer(storeURL: storeURL))
    }

    private func sampleTree() throws -> TaskTree {
        var tree = TaskTree(tasks: [])
        let l1 = try tree.create(title: "L1", parentID: nil, now: t0).id
        let l2 = try tree.create(title: "L2", parentID: l1, now: t0).id
        let l3 = try tree.create(title: "L3", parentID: l2, now: t0).id
        try tree.create(title: "L4", parentID: l3, now: t0)
        try tree.create(title: "Sibling", parentID: l1, now: t0)
        try tree.create(title: "Root 2", parentID: nil, now: t0)
        return tree
    }

    func test_applyThenFetch_returnsSameTasks() async throws {
        let store = try makeStore()
        let tree = try sampleTree()
        try await store.apply(TaskChangeSet.between(TaskTree(tasks: []), tree))
        let fetched = try await store.fetchTasks()
        XCTAssertEqual(TaskTree(tasks: fetched), tree)
    }

    func test_applyUpdate_changesExistingRecordNotDuplicate() async throws {
        let store = try makeStore()
        let old = try sampleTree()
        try await store.apply(TaskChangeSet.between(TaskTree(tasks: []), old))
        var new = old
        let id = old.children(of: nil)[0].id
        try new.rename(id, to: "Renamed", now: t0.addingTimeInterval(5))
        try await store.apply(TaskChangeSet.between(old, new))
        let fetched = try await store.fetchTasks()
        XCTAssertEqual(fetched.count, old.allTasks.count)
        XCTAssertEqual(fetched.first { $0.id == id }?.title, "Renamed")
    }

    func test_applyDeletions_removesRecords() async throws {
        let store = try makeStore()
        let tree = try sampleTree()
        try await store.apply(TaskChangeSet.between(TaskTree(tasks: []), tree))
        let doomed = tree.children(of: nil)[1].id
        try await store.apply(TaskChangeSet(deletions: [doomed]))
        let fetched = try await store.fetchTasks()
        XCTAssertFalse(fetched.contains { $0.id == doomed })
        XCTAssertEqual(fetched.count, tree.allTasks.count - 1)
    }

    func test_hierarchySurvivesRelaunch() async throws {
        let tree = try sampleTree()
        do {
            let store = try makeStore()
            try await store.apply(TaskChangeSet.between(TaskTree(tasks: []), tree))
        }
        let relaunched = try makeStore()
        let fetched = try await relaunched.fetchTasks()
        XCTAssertEqual(TaskTree(tasks: fetched), tree)
    }

    func test_deleteSubtree_singleTransaction() async throws {
        let store = try makeStore()
        let old = try sampleTree()
        try await store.apply(TaskChangeSet.between(TaskTree(tasks: []), old))
        var new = old
        let deleted = try new.deleteSubtree(old.children(of: nil)[0].id)
        let changes = TaskChangeSet.between(old, new)
        XCTAssertEqual(changes.deletions.count, deleted.tasks.count)
        try await store.apply(changes)
        let fetched = try await store.fetchTasks()
        XCTAssertEqual(fetched.count, old.allTasks.count - deleted.tasks.count)
        XCTAssertEqual(TaskTree(tasks: fetched), new)
    }

    func test_deleteCategory_clearsAssignmentsAtomically() async throws {
        let store = try makeStore()
        var catalog = CategoryCatalog(categories: CategoryCatalog.defaults(now: t0))
        try await store.apply(CategoryChangeSet.between([], catalog.ordered))
        let work = catalog.ordered[1]
        var tree = TaskTree(tasks: [])
        try tree.create(title: "A", parentID: nil, categoryID: work.id, now: t0)
        try tree.create(title: "B", parentID: nil, categoryID: work.id, now: t0)
        let before = tree
        try await store.apply(TaskChangeSet.between(TaskTree(tasks: []), tree))

        try catalog.remove(work.id)
        tree.clearCategory(work.id, now: t0.addingTimeInterval(1))
        try await store.deleteCategory(work.id, updatingTasks: TaskChangeSet.between(before, tree).upserts)

        let categories = try await store.fetchCategories()
        let tasks = try await store.fetchTasks()
        XCTAssertFalse(categories.contains { $0.id == work.id })
        XCTAssertTrue(tasks.allSatisfy { $0.categoryID == nil })
    }

    func test_categories_applyAndFetch_preserveOrder() async throws {
        let store = try makeStore()
        var catalog = CategoryCatalog(categories: CategoryCatalog.defaults(now: t0))
        try await store.apply(CategoryChangeSet.between([], catalog.ordered))
        let old = catalog.ordered
        try catalog.move(old[4].id, to: 0, now: t0.addingTimeInterval(1))
        try await store.apply(CategoryChangeSet.between(old, catalog.ordered))
        let fetched = try await store.fetchCategories()
        XCTAssertEqual(CategoryCatalog(categories: fetched), catalog)
        XCTAssertEqual(CategoryCatalog(categories: fetched).ordered.first?.name, "Ideas")
    }

    func test_fetch_invalidDueFields_areRepairedInStorage() async throws {
        let container = try PersistenceStack.makeContainer(storeURL: storeURL)
        let context = ModelContext(container)
        let bad = TaskRecord(TaskItem(title: "Bad day", createdAt: t0, updatedAt: t0))
        bad.dueDay = "2026-02-30"
        let both = TaskRecord(TaskItem(title: "Both", due: .moment(t0), createdAt: t0, updatedAt: t0))
        both.dueDay = "2026-12-05"
        context.insert(bad)
        context.insert(both)
        try context.save()

        let tasks = try await SwiftDataStore(modelContainer: container).fetchTasks()
        XCTAssertEqual(Set(tasks.map(\.title)), ["Bad day", "Both"])

        let fresh = ModelContext(try PersistenceStack.makeContainer(storeURL: storeURL))
        let records = try fresh.fetch(FetchDescriptor<TaskRecord>())
        XCTAssertEqual(records.count, 2, "repair never drops records")
        XCTAssertFalse(records.contains(where: \.hasInvalidDue))
        XCTAssertEqual(records.first { $0.title == "Both" }?.item.due, .moment(t0))
        XCTAssertNil(records.first { $0.title == "Bad day" }?.item.due)
    }

    func test_applyCategoriesAndTasks_persistsBothInOneCall() async throws {
        let store = try makeStore()
        let category = TrellisDomain.Category(name: "Garden", symbolName: "leaf", color: .green, createdAt: t0, updatedAt: t0)
        let task = TaskItem(title: "Plant bulbs", categoryID: category.id, createdAt: t0, updatedAt: t0)
        try await store.apply(categories: CategoryChangeSet(upserts: [category], deletions: []),
                              tasks: TaskChangeSet(upserts: [task], deletions: []))
        let relaunched = try makeStore()
        let tasks = try await relaunched.fetchTasks()
        let categories = try await relaunched.fetchCategories()
        XCTAssertEqual(tasks, [task])
        XCTAssertEqual(categories, [category])
    }
}
