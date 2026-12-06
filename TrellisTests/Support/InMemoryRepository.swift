import Foundation
import TrellisDomain

/// Thread-safe in-memory repository with failure injection for store tests.
final class InMemoryRepository: TaskRepository, CategoryRepository, @unchecked Sendable {
    struct InjectedFailure: Error {}

    private let lock = NSLock()
    private var tasks: [UUID: TaskItem] = [:]
    private var categories: [UUID: TrellisDomain.Category] = [:]
    private var _failNextApply = false
    private var _failFetch = false
    private var _applyCount = 0
    private var _deleteCategoryCount = 0
    private var _onFetchTasks: (@Sendable () async -> Void)?
    private var _onApplyTasks: (@Sendable () async -> Void)?

    init(tasks: [TaskItem] = [], categories: [TrellisDomain.Category] = []) {
        self.tasks = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })
        self.categories = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }

    var failNextApply: Bool {
        get { locked { _failNextApply } }
        set { locked { _failNextApply = newValue } }
    }

    var failFetch: Bool {
        get { locked { _failFetch } }
        set { locked { _failFetch = newValue } }
    }

    /// Runs inside `fetchTasks` before it returns, to interleave work with a fetch.
    var onFetchTasks: (@Sendable () async -> Void)? {
        get { locked { _onFetchTasks } }
        set { locked { _onFetchTasks = newValue } }
    }

    /// Runs inside task `apply` before writing, to simulate a slow write.
    var onApplyTasks: (@Sendable () async -> Void)? {
        get { locked { _onApplyTasks } }
        set { locked { _onApplyTasks = newValue } }
    }

    var applyCount: Int { locked { _applyCount } }
    var deleteCategoryCount: Int { locked { _deleteCategoryCount } }
    var storedTasks: [TaskItem] { locked { Array(tasks.values) } }
    var storedCategories: [TrellisDomain.Category] { locked { Array(categories.values) } }

    func fetchTasks() async throws -> [TaskItem] {
        if let hook = onFetchTasks { await hook() }
        return try locked {
            if _failFetch { throw InjectedFailure() }
            return Array(tasks.values)
        }
    }

    func apply(_ changes: TaskChangeSet) async throws {
        if let hook = onApplyTasks { await hook() }
        try locked {
            try consumeFailure()
            _applyCount += 1
            for item in changes.upserts { tasks[item.id] = item }
            for id in changes.deletions { tasks[id] = nil }
        }
    }

    func fetchCategories() async throws -> [TrellisDomain.Category] {
        try locked {
            if _failFetch { throw InjectedFailure() }
            return Array(categories.values)
        }
    }

    func apply(_ changes: CategoryChangeSet) async throws {
        try locked {
            try consumeFailure()
            _applyCount += 1
            for category in changes.upserts { categories[category.id] = category }
            for id in changes.deletions { categories[id] = nil }
        }
    }

    func deleteCategory(_ id: UUID, updatingTasks updated: [TaskItem]) async throws {
        try locked {
            try consumeFailure()
            _deleteCategoryCount += 1
            categories[id] = nil
            for item in updated { tasks[item.id] = item }
        }
    }

    func apply(categories changesC: CategoryChangeSet, tasks changesT: TaskChangeSet) async throws {
        try locked {
            try consumeFailure()
            _applyCount += 1
            for category in changesC.upserts { categories[category.id] = category }
            for item in changesT.upserts { tasks[item.id] = item }
            for id in changesT.deletions { tasks[id] = nil }
            for id in changesC.deletions { categories[id] = nil }
        }
    }

    private func consumeFailure() throws {
        if _failNextApply {
            _failNextApply = false
            throw InjectedFailure()
        }
    }

    private func locked<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }
}
