import XCTest
import TrellisDomain
@testable import Trellis

/// Importing a backup into the store: replace or add, one write and one undo step (BC-DATA-3).
@MainActor
final class TaskStoreImportTests: XCTestCase {
    private func backup(titles: [String], category: String) -> BackupDocument {
        let t = Date(timeIntervalSince1970: 1_700_000_000)
        let cat = TrellisDomain.Category(name: category, symbolName: "leaf", color: .green, createdAt: t, updatedAt: t)
        let tasks = titles.enumerated().map { index, title in
            TaskItem(title: title, categoryID: cat.id, sortIndex: index, createdAt: t, updatedAt: t)
        }
        return BackupDocument(appVersion: "0.2.0", exportedAt: t, tasks: tasks, categories: [cat])
    }

    func test_replaceAll_persistsExactlyTheBackup_andUndoRestoresPrevious() async throws {
        let fixture = await StoreFixture()
        await fixture.add("Current task")
        await fixture.store.persistenceIdle()
        let before = Set(fixture.repository.storedTasks)
        let beforeCategories = Set(fixture.repository.storedCategories)
        let doc = backup(titles: ["From backup", "Second"], category: "Garden")
        let contents = BackupCodec.contents(of: doc)

        XCTAssertTrue(fixture.store.replaceAll(tree: contents.tree, catalog: contents.catalog))
        await fixture.store.persistenceIdle()
        XCTAssertEqual(Set(fixture.repository.storedTasks.map(\.title)), ["From backup", "Second"])
        XCTAssertEqual(fixture.repository.storedCategories.map(\.name), ["Garden"])
        XCTAssertEqual(fixture.store.tree.allTasks.count, 2)

        fixture.store.undo()
        await fixture.store.persistenceIdle()
        XCTAssertEqual(Set(fixture.repository.storedTasks), before)
        XCTAssertEqual(Set(fixture.repository.storedCategories), beforeCategories)
    }

    func test_addImported_appendsAndIsOneUndoStep() async throws {
        let fixture = await StoreFixture()
        await fixture.add("Current task")
        await fixture.store.persistenceIdle()
        XCTAssertTrue(fixture.store.addImported(backup(titles: ["Imported"], category: "work")))
        await fixture.store.persistenceIdle()
        XCTAssertEqual(fixture.store.tree.children(of: nil).map(\.title), ["Current task", "Imported"])
        let work = try XCTUnwrap(fixture.store.catalog.ordered.first { $0.name == "Work" })
        XCTAssertEqual(fixture.store.tree.allTasks.first { $0.title == "Imported" }?.categoryID, work.id,
                       "merged into the existing Work category")
        XCTAssertEqual(Set(fixture.repository.storedTasks.map(\.title)), ["Current task", "Imported"])
        fixture.store.undo()
        await fixture.store.persistenceIdle()
        XCTAssertEqual(fixture.repository.storedTasks.map(\.title), ["Current task"])
    }

    func test_import_refusedWhileLoading() async {
        let repository = InMemoryRepository()
        let suite = "TaskStoreImportTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TaskStore(tasks: repository, categories: repository, defaults: defaults)
        let doc = backup(titles: ["X"], category: "Garden")
        let contents = BackupCodec.contents(of: doc)
        XCTAssertFalse(store.replaceAll(tree: contents.tree, catalog: contents.catalog))
        XCTAssertFalse(store.addImported(doc))
        await store.persistenceIdle()
        XCTAssertTrue(repository.storedTasks.isEmpty)
    }
}
