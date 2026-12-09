import Foundation
import Observation
import OSLog
import TrellisDomain

private let logger = Logger(subsystem: "app.trellis", category: "TaskStore")

/// Current tasks and categories, and the single path for changing them.
///
/// Every change is computed by the domain on a copy, published immediately, then written through the
/// repositories one at a time. If a write fails, state is reloaded from storage (the source of truth).
@MainActor
@Observable
final class TaskStore {
    enum LoadState: Equatable {
        case loading
        case ready
        case failed(String)
    }

    private(set) var tree = TaskTree(tasks: [])
    private(set) var catalog = CategoryCatalog(categories: [])
    private(set) var loadState: LoadState = .loading
    /// A short, user-facing message about the last rejected or failed change.
    var lastError: String?

    @ObservationIgnored private let taskRepository: any TaskRepository
    @ObservationIgnored private let categoryRepository: any CategoryRepository
    /// Preferences store shared with UI state that belongs to this data (expansion).
    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored private let now: @Sendable () -> Date
    /// Names for the categories seeded on first launch, in the app's language.
    @ObservationIgnored private let categoryNames: DefaultCategoryNames
    @ObservationIgnored private var pendingWrite: Task<Void, Never>?
    /// Bumped on write failure so writes queued behind the failed one are skipped.
    @ObservationIgnored private var writeGeneration = 0
    private var history = UndoHistory()
    /// The first `load()`; later calls share it so defaults are seeded once.
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    /// True while state is being reloaded after a failed write; changes are refused meanwhile.
    @ObservationIgnored private var isRecovering = false
    /// Counts failed writes, so a caller that awaited `persistenceIdle()` can tell whether its change was saved.
    @ObservationIgnored private(set) var writeFailures = 0

    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }

    init(
        tasks: any TaskRepository,
        categories: any CategoryRepository,
        defaults: UserDefaults,
        now: @escaping @Sendable () -> Date = Date.init,
        categoryNames: DefaultCategoryNames = AppLanguage.defaultCategoryNames
    ) {
        self.categoryNames = categoryNames
        taskRepository = tasks
        categoryRepository = categories
        self.defaults = defaults
        self.now = now
    }

    /// The store's clock (injected in tests).
    func currentDate() -> Date { now() }

    // MARK: - Loading

    func load() async {
        if let loadTask { return await loadTask.value }
        let task = Task { await performLoad() }
        loadTask = task
        await task.value
    }

    private func performLoad() async {
        do {
            try await reloadFromStorage(seedIfNeeded: true)
            // Nothing before this point may be undone into: it would be computed against empty state.
            history.clear()
            loadState = .ready
        } catch {
            logger.error("Loading failed: \(String(describing: type(of: error)), privacy: .public)")
            loadState = .failed(String(localized: "Trellis couldn't read your task data."))
        }
    }

    // MARK: - Changes

    /// Runs `edit` on a copy of the tree. A thrown domain error is reported and nothing changes.
    /// Returns false when the store refuses changes (loading, recovering, or the data couldn't be read).
    @discardableResult
    func mutateTasks(_ edit: (inout TaskTree, Date) throws -> Void) -> Bool {
        guard acceptsChanges() else { return false }
        var newTree = tree
        do {
            try edit(&newTree, now())
        } catch {
            lastError = Self.message(for: error)
            return true
        }
        let changes = TaskChangeSet.between(tree, newTree)
        guard !changes.isEmpty else { return true }
        history.record(snapshot)
        tree = newTree
        enqueueWrite { [taskRepository] in try await taskRepository.apply(changes) }
        return true
    }

    /// Runs `edit` on a copy of the category catalog. Returns false when the store refuses changes.
    @discardableResult
    func mutateCategories(_ edit: (inout CategoryCatalog, Date) throws -> Void) -> Bool {
        guard acceptsChanges() else { return false }
        var newCatalog = catalog
        do {
            try edit(&newCatalog, now())
        } catch {
            lastError = Self.message(for: error)
            return true
        }
        let changes = CategoryChangeSet.between(catalog.ordered, newCatalog.ordered)
        guard !changes.isEmpty else { return true }
        history.record(snapshot)
        catalog = newCatalog
        enqueueWrite { [categoryRepository] in try await categoryRepository.apply(changes) }
        return true
    }

    /// Deletes a category and uncategorizes its tasks in one write.
    func deleteCategory(_ id: UUID) {
        guard acceptsChanges() else { return }
        var newCatalog = catalog
        var newTree = tree
        do {
            try newCatalog.remove(id)
        } catch {
            lastError = Self.message(for: error)
            return
        }
        newTree.clearCategory(id, now: now())
        let updatedTasks = TaskChangeSet.between(tree, newTree).upserts
        history.record(snapshot)
        catalog = newCatalog
        tree = newTree
        enqueueWrite { [categoryRepository] in
            try await categoryRepository.deleteCategory(id, updatingTasks: updatedTasks)
        }
    }

    // MARK: - Import

    /// "Replace my tasks": the backup's contents become everything in Trellis. One write, one undo step.
    @discardableResult
    func replaceAll(tree newTree: TaskTree, catalog newCatalog: CategoryCatalog) -> Bool {
        guard acceptsChanges() else { return false }
        let target = StoreSnapshot(tree: newTree, catalog: newCatalog)
        guard target != snapshot else { return true }
        history.record(snapshot)
        restore(target)
        return true
    }

    /// "Add to my tasks": the backup's tasks and categories next to the current ones (BackupMerge). One write, one undo step.
    @discardableResult
    func addImported(_ document: BackupDocument) -> Bool {
        guard acceptsChanges() else { return false }
        let merged = BackupMerge.adding(document, to: tree, catalog: catalog, now: now())
        let target = StoreSnapshot(tree: merged.tree, catalog: merged.catalog)
        guard target != snapshot else { return true }
        history.record(snapshot)
        restore(target)
        return true
    }

    func undo() {
        guard acceptsChanges(), let target = history.undo(current: snapshot) else { return }
        restore(target)
    }

    func redo() {
        guard acceptsChanges(), let target = history.redo(current: snapshot) else { return }
        restore(target)
    }

    /// Waits until every queued write has finished (used by tests and before quitting).
    func persistenceIdle() async {
        while let write = pendingWrite {
            await write.value
            if pendingWrite == write { pendingWrite = nil }
        }
    }

    // MARK: - Private

    /// Changes are refused until the data has loaded, while recovering, and after a failed read: they would be
    /// computed against state that isn't what storage holds (an undo into the empty pre-load state would delete
    /// everything).
    private func acceptsChanges() -> Bool {
        if isRecovering {
            lastError = String(localized: "Trellis is reloading your tasks. Try again in a moment.")
            return false
        }
        switch loadState {
        case .ready:
            return true
        case .loading:
            lastError = String(localized: "Trellis is still loading your tasks. Try again in a moment.")
            return false
        case .failed:
            lastError = String(localized: "Trellis couldn't read your task data, so changes are turned off. Quit and reopen Trellis.")
            return false
        }
    }

    private var snapshot: StoreSnapshot {
        StoreSnapshot(tree: tree, catalog: catalog)
    }

    /// Publishes `target` and writes the difference from the current state.
    private func restore(_ target: StoreSnapshot) {
        let categoryChanges = CategoryChangeSet.between(catalog.ordered, target.catalog.ordered)
        let taskChanges = TaskChangeSet.between(tree, target.tree)
        catalog = target.catalog
        tree = target.tree
        guard !categoryChanges.isEmpty || !taskChanges.isEmpty else { return }
        // One transaction, categories first, so restored tasks never reference a category that isn't stored yet.
        enqueueWrite { [categoryRepository] in
            try await categoryRepository.apply(categories: categoryChanges, tasks: taskChanges)
        }
    }

    private func enqueueWrite(_ operation: @escaping @Sendable () async throws -> Void) {
        let previous = pendingWrite
        let generation = writeGeneration
        pendingWrite = Task { [weak self] in
            await previous?.value
            guard let self, self.writeGeneration == generation else { return }
            do {
                try await operation()
            } catch {
                await self.recoverFromWriteFailure(error)
            }
        }
    }

    private func recoverFromWriteFailure(_ error: any Error) async {
        writeGeneration += 1
        writeFailures += 1
        isRecovering = true
        history.clear()
        logger.error("Write failed, reloading: \(String(describing: type(of: error)), privacy: .public)")
        do {
            try await reloadFromStorage(seedIfNeeded: false)
        } catch {
            loadState = .failed(String(localized: "Trellis couldn't read your task data."))
        }
        history.clear()
        isRecovering = false
        lastError = String(localized: "Couldn't save your last change. Trellis reloaded your saved tasks.")
    }

    private func reloadFromStorage(seedIfNeeded: Bool) async throws {
        let storedTasks = try await taskRepository.fetchTasks()
        var storedCategories = try await categoryRepository.fetchCategories()

        if seedIfNeeded, storedCategories.isEmpty, !defaults.bool(forKey: SettingsKeys.didSeedCategories) {
            let seeded = CategoryCatalog.defaults(now: now(), names: categoryNames)
            try await categoryRepository.apply(CategoryChangeSet(upserts: seeded))
            storedCategories = seeded
        }
        if !storedCategories.isEmpty {
            defaults.set(true, forKey: SettingsKeys.didSeedCategories)
        }

        let newCatalog = CategoryCatalog(categories: storedCategories)
        let (repairedTree, report) = TaskTree.repaired(storedTasks, validCategoryIDs: Set(newCatalog.ordered.map(\.id)))
        if !report.isEmpty {
            logger.notice("""
                Repaired stored tasks: duplicates \(report.duplicates), orphans \(report.orphans), \
                cycles \(report.cycles), depth \(report.depthViolations), \
                categories \(report.danglingCategories), order \(report.reindexedGroups)
                """)
            try await taskRepository.apply(TaskChangeSet.between(TaskTree(tasks: storedTasks), repairedTree))
        }

        catalog = newCatalog
        tree = repairedTree
    }

    private static func message(for error: any Error) -> String {
        guard let error = error as? TaskTreeError else {
            return String(localized: "Something went wrong. Try again.")
        }
        switch error {
        case .emptyTitle:
            return String(localized: "Titles can't be empty.")
        case .maxDepthExceeded:
            return String(localized: "Tasks can be nested up to 4 levels.")
        case .cycle:
            return String(localized: "A task can't be moved inside itself.")
        case .noPreviousSibling:
            return String(localized: "There's no task above to indent under.")
        case .alreadyRoot:
            return String(localized: "This task is already at the top level.")
        case .invalidIndex:
            return String(localized: "That position isn't available.")
        case .duplicateCategoryName:
            return String(localized: "A category with this name already exists.")
        case .notFound:
            return String(localized: "That task no longer exists.")
        case .categoryNotFound:
            return String(localized: "That category no longer exists.")
        case .invalidDueDate:
            return String(localized: "That date doesn't exist. Pick another day.")
        }
    }
}
