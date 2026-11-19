import Foundation
import TrellisDomain
@testable import Trellis

/// A loaded `TaskStore` over an in-memory repository with isolated defaults.
@MainActor
final class StoreFixture {
    let repository: InMemoryRepository
    let defaults: UserDefaults
    let store: TaskStore
    private let suiteName: String

    init(repository: InMemoryRepository = InMemoryRepository()) async {
        suiteName = "StoreFixture.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        self.repository = repository
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        store = TaskStore(tasks: repository, categories: repository, defaults: defaults, now: { t0 })
        await store.load()
        await store.persistenceIdle()
    }

    func makeModel() -> TaskListModel {
        TaskListModel(store: store, expansion: ExpansionStore(defaults: defaults))
    }

    /// Adds a task directly through the store and returns its id.
    @discardableResult
    func add(_ title: String, under parent: UUID? = nil) async -> UUID {
        var id: UUID!
        await store.mutateTasks { tree, now in id = try tree.create(title: title, parentID: parent, now: now).id }
        return id
    }

    deinit {
        UserDefaults().removePersistentDomain(forName: suiteName)
    }
}
