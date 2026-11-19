import XCTest
import TrellisDomain
@testable import Trellis

@MainActor
final class TaskStoreTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() async throws {
        suiteName = "TaskStoreTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeStore(_ repository: InMemoryRepository) -> TaskStore {
        let t0 = self.t0
        return TaskStore(tasks: repository, categories: repository, defaults: defaults, now: { t0 })
    }

    private func loadedStore(_ repository: InMemoryRepository = InMemoryRepository()) async -> TaskStore {
        let store = makeStore(repository)
        await store.load()
        await store.persistenceIdle()
        return store
    }

    func test_load_firstLaunch_seedsDefaultCategoriesOnce() async throws {
        let repository = InMemoryRepository()
        let first = await loadedStore(repository)
        XCTAssertEqual(first.catalog.ordered.map(\.name), ["Personal", "Work", "Projects", "Learning", "Ideas"])
        XCTAssertEqual(repository.storedCategories.count, 5)
        for category in first.catalog.ordered {
            await first.deleteCategory(category.id)
        }
        await first.persistenceIdle()
        XCTAssertTrue(repository.storedCategories.isEmpty)

        let second = await loadedStore(repository)
        XCTAssertTrue(second.catalog.ordered.isEmpty)
    }

    func test_load_repairsAndPersistsCorruptData() async throws {
        let orphan = TaskItem(parentID: UUID(), title: "Orphan", createdAt: t0, updatedAt: t0)
        let repository = InMemoryRepository(tasks: [orphan])
        let store = await loadedStore(repository)
        XCTAssertEqual(store.loadState, .ready)
        XCTAssertNil(store.tree.task(orphan.id)?.parentID)
        XCTAssertNil(repository.storedTasks.first?.parentID)
    }

    func test_load_fetchFailure_setsFailedState() async throws {
        let repository = InMemoryRepository()
        repository.failFetch = true
        let store = makeStore(repository)
        await store.load()
        guard case .failed = store.loadState else {
            return XCTFail("Expected failed state, got \(store.loadState)")
        }
    }

    func test_mutate_appliesImmediatelyAndPersists() async throws {
        let repository = InMemoryRepository()
        let store = await loadedStore(repository)
        await store.mutateTasks { tree, now in try tree.create(title: "A", parentID: nil, now: now) }
        XCTAssertEqual(store.tree.allTasks.map(\.title), ["A"])
        await store.persistenceIdle()
        XCTAssertEqual(repository.storedTasks.map(\.title), ["A"])
    }

    func test_mutate_domainError_setsLastErrorAndKeepsState() async throws {
        let repository = InMemoryRepository()
        let store = await loadedStore(repository)
        let applies = repository.applyCount
        await store.mutateTasks { tree, now in try tree.create(title: "   ", parentID: nil, now: now) }
        XCTAssertNotNil(store.lastError)
        XCTAssertTrue(store.tree.allTasks.isEmpty)
        await store.persistenceIdle()
        XCTAssertEqual(repository.applyCount, applies)
    }

    func test_mutate_persistFailure_reloadsFromRepository() async throws {
        let repository = InMemoryRepository()
        let store = await loadedStore(repository)
        await store.mutateTasks { tree, now in try tree.create(title: "A", parentID: nil, now: now) }
        await store.persistenceIdle()
        repository.failNextApply = true
        await store.mutateTasks { tree, now in try tree.create(title: "B", parentID: nil, now: now) }
        await store.mutateTasks { tree, now in try tree.create(title: "C", parentID: nil, now: now) }
        await store.persistenceIdle()
        XCTAssertEqual(store.tree, TaskTree(tasks: repository.storedTasks))
        XCTAssertEqual(store.tree.allTasks.map(\.title), ["A"])
        XCTAssertNotNil(store.lastError)
    }

    func test_rapidMutations_persistInOrder() async throws {
        let repository = InMemoryRepository()
        let store = await loadedStore(repository)
        for index in 0..<20 {
            await store.mutateTasks { tree, now in try tree.create(title: "T\(index)", parentID: nil, now: now) }
        }
        await store.persistenceIdle()
        let stored = TaskTree(tasks: repository.storedTasks)
        XCTAssertEqual(stored.children(of: nil).map(\.sortIndex), Array(0..<20))
        XCTAssertEqual(stored.children(of: nil).map(\.title), (0..<20).map { "T\($0)" })
    }

    func test_deleteCategory_clearsTasksInOneRepositoryCall() async throws {
        let repository = InMemoryRepository()
        let store = await loadedStore(repository)
        let work = try XCTUnwrap(store.catalog.ordered.first { $0.name == "Work" })
        await store.mutateTasks { tree, now in
            try tree.create(title: "A", parentID: nil, categoryID: work.id, now: now)
            try tree.create(title: "B", parentID: nil, categoryID: work.id, now: now)
        }
        await store.persistenceIdle()
        let applies = repository.applyCount
        await store.deleteCategory(work.id)
        await store.persistenceIdle()
        XCTAssertEqual(repository.deleteCategoryCount, 1)
        XCTAssertEqual(repository.applyCount, applies)
        XCTAssertTrue(repository.storedTasks.allSatisfy { $0.categoryID == nil })
        XCTAssertNil(store.catalog.category(work.id))
    }
}

@MainActor
final class TaskStoreUndoTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() async throws {
        suiteName = "TaskStoreUndoTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func loadedStore(_ repository: InMemoryRepository) async -> TaskStore {
        let t0 = self.t0
        let store = TaskStore(tasks: repository, categories: repository, defaults: defaults, now: { t0 })
        await store.load()
        await store.persistenceIdle()
        return store
    }

    func test_store_undoDeleteSubtree_restoresIdsAndPositions() async throws {
        let repository = InMemoryRepository()
        let store = await loadedStore(repository)
        var parentID: UUID!
        await store.mutateTasks { tree, now in
            try tree.create(title: "First", parentID: nil, now: now)
            parentID = try tree.create(title: "Parent", parentID: nil, now: now).id
            let child = try tree.create(title: "Child", parentID: parentID, now: now)
            try tree.create(title: "Grandchild", parentID: child.id, now: now)
            try tree.create(title: "Last", parentID: nil, now: now)
        }
        await store.persistenceIdle()
        let beforeDelete = store.tree
        await store.mutateTasks { tree, _ in try tree.deleteSubtree(parentID) }
        XCTAssertEqual(store.tree.allTasks.count, 2)
        XCTAssertTrue(store.canUndo)
        await store.undo()
        await store.persistenceIdle()
        XCTAssertEqual(store.tree, beforeDelete)
        XCTAssertEqual(TaskTree(tasks: repository.storedTasks), beforeDelete)
        XCTAssertTrue(store.canRedo)
    }

    func test_store_undoRedoRename_persists() async throws {
        let repository = InMemoryRepository()
        let store = await loadedStore(repository)
        var id: UUID!
        await store.mutateTasks { tree, now in id = try tree.create(title: "Old", parentID: nil, now: now).id }
        await store.mutateTasks { tree, now in try tree.rename(id, to: "New", now: now) }
        await store.undo()
        await store.persistenceIdle()
        XCTAssertEqual(store.tree.task(id)?.title, "Old")
        XCTAssertEqual(repository.storedTasks.first?.title, "Old")
        await store.redo()
        await store.persistenceIdle()
        XCTAssertEqual(store.tree.task(id)?.title, "New")
        XCTAssertEqual(repository.storedTasks.first?.title, "New")
    }

    func test_store_failedDomainEdit_recordsNoHistory() async throws {
        let store = await loadedStore(InMemoryRepository())
        XCTAssertFalse(store.canUndo)
        await store.mutateTasks { tree, now in try tree.create(title: " ", parentID: nil, now: now) }
        XCTAssertFalse(store.canUndo)
    }

    func test_store_persistFailure_clearsHistory() async throws {
        let repository = InMemoryRepository()
        let store = await loadedStore(repository)
        await store.mutateTasks { tree, now in try tree.create(title: "A", parentID: nil, now: now) }
        await store.persistenceIdle()
        XCTAssertTrue(store.canUndo)
        repository.failNextApply = true
        await store.mutateTasks { tree, now in try tree.create(title: "B", parentID: nil, now: now) }
        await store.persistenceIdle()
        XCTAssertFalse(store.canUndo)
        XCTAssertFalse(store.canRedo)
    }
}

@MainActor
final class TaskStoreConcurrencyTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() async throws {
        suiteName = "TaskStoreConcurrencyTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeStore(_ repository: InMemoryRepository) -> TaskStore {
        let t0 = self.t0
        return TaskStore(tasks: repository, categories: repository, defaults: defaults, now: { t0 })
    }

    func test_load_concurrentCalls_seedCategoriesOnce() async throws {
        let repository = InMemoryRepository()
        let store = makeStore(repository)
        async let first: Void = store.load()
        async let second: Void = store.load()
        _ = await (first, second)
        await store.persistenceIdle()
        XCTAssertEqual(repository.storedCategories.count, 5)
        XCTAssertEqual(store.catalog.ordered.count, 5)
        XCTAssertEqual(store.loadState, .ready)
    }

    func test_editDuringRecovery_isRejectedAndStorageMatchesMemory() async throws {
        let repository = InMemoryRepository()
        let store = makeStore(repository)
        await store.load()
        var id: UUID!
        await store.mutateTasks { tree, now in id = try tree.create(title: "T", parentID: nil, now: now).id }
        await store.persistenceIdle()
        let taskID: UUID = id

        // The rename's save fails; while recovery is reloading, the user ticks the task complete.
        repository.failNextApply = true
        repository.onFetchTasks = { [weak store] in
            repository.onFetchTasks = nil
            await store?.mutateTasks { tree, now in try tree.setCompleted(taskID, true, now: now) }
        }
        await store.mutateTasks { tree, now in try tree.rename(taskID, to: "Renamed", now: now) }
        await store.persistenceIdle()

        XCTAssertEqual(store.tree, TaskTree(tasks: repository.storedTasks))
        XCTAssertEqual(repository.storedTasks.first?.title, "T")
        XCTAssertEqual(repository.storedTasks.first?.isCompleted, false)
        XCTAssertFalse(store.canUndo)
        XCTAssertNotNil(store.lastError)
    }
}
