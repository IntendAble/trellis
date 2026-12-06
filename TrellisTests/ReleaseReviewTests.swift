import XCTest
import TrellisDomain
@testable import Trellis

/// Final pre-release review: no changes before data has loaded or after it failed to reload; reminder actions
/// keep the list's bookkeeping; small invariants.
@MainActor
final class ReleaseReviewTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() async throws {
        suiteName = "ReleaseReviewTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeStore(_ repository: InMemoryRepository) -> TaskStore {
        let t0 = self.t0
        return TaskStore(tasks: repository, categories: repository, defaults: defaults, now: { t0 })
    }

    func test_changesBeforeLoad_areRefused_andUndoAfterLoadNeverEmptiesTheStore() async throws {
        var seed = TaskTree(tasks: [])
        try seed.create(title: "Saved task", parentID: nil, now: t0)
        let repository = InMemoryRepository(tasks: seed.allTasks)
        let store = makeStore(repository)
        store.mutateCategories { catalog, now in
            _ = try catalog.add(name: "Early", symbolName: "star", color: .red, now: now)
        }
        store.mutateTasks { tree, now in _ = try tree.create(title: "Early task", parentID: nil, now: now) }
        XCTAssertNotNil(store.lastError)
        await store.load()
        await store.persistenceIdle()
        XCTAssertFalse(store.canUndo)
        store.undo()
        await store.persistenceIdle()
        XCTAssertEqual(repository.storedTasks.map(\.title), ["Saved task"])
        XCTAssertFalse(repository.storedCategories.isEmpty)
    }

    func test_failedReload_refusesFurtherChanges() async throws {
        let repository = InMemoryRepository()
        let store = makeStore(repository)
        await store.load()
        await store.persistenceIdle()
        repository.failNextApply = true
        repository.failFetch = true
        store.mutateTasks { tree, now in _ = try tree.create(title: "Fails", parentID: nil, now: now) }
        await store.persistenceIdle()
        guard case .failed = store.loadState else { return XCTFail("reload should have failed") }
        repository.failFetch = false
        let accepted = store.mutateTasks { tree, now in _ = try tree.create(title: "After", parentID: nil, now: now) }
        await store.persistenceIdle()
        XCTAssertFalse(accepted)
        XCTAssertTrue(repository.storedTasks.isEmpty)
    }

    func test_completeFromReminder_keepsListBookkeeping() async {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let b = await fixture.add("B")
        let model = fixture.makeModel()
        model.setCompletionFilter(.open)
        model.select(a)
        model.toggleNotesEditor(a)
        model.updateNotes("typed")
        XCTAssertTrue(model.completeFromReminder(a))
        XCTAssertEqual(fixture.store.tree.task(a)?.isCompleted, true)
        XCTAssertEqual(fixture.store.tree.task(a)?.notes, "typed")
        XCTAssertNil(model.notesEditorID)
        XCTAssertEqual(model.selection, b)
        XCTAssertTrue(model.completeFromReminder(a), "already completed: nothing to do, still handled")
    }

    func test_subtaskDraft_cancelsPendingDelete() async {
        let fixture = await StoreFixture()
        let parent = await fixture.add("P")
        await fixture.add("C", under: parent)
        let model = fixture.makeModel()
        model.select(parent)
        model.requestDelete(parent)
        _ = model.handle(.newSubtask, textFieldFocused: false)
        XCTAssertNil(model.pendingDelete)
        model.requestDelete(parent)
        model.beginRootDraft()
        XCTAssertNil(model.pendingDelete)
    }

    func test_reveal_leavesSearchAndHiddenArea() async {
        let fixture = await StoreFixture()
        let a = await fixture.add("Alpha")
        let model = fixture.makeModel()
        model.updateSearch("zzz")
        model.reveal(a)
        XCTAssertFalse(model.isSearching)
        model.showHidden()
        model.reveal(a)
        XCTAssertFalse(model.isShowingHidden)
        XCTAssertEqual(model.selection, a)
    }
}
