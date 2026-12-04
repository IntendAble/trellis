import XCTest
import TrellisDomain
@testable import Trellis

@MainActor
final class TaskListAttributeTests: XCTestCase {
    private func category(_ name: String, in fixture: StoreFixture) throws -> TrellisDomain.Category {
        try XCTUnwrap(fixture.store.catalog.ordered.first { $0.name == name })
    }

    func test_setPriority_changesOnlyThatTaskAndIsUndoable() async throws {
        let fixture = await StoreFixture()
        let parent = await fixture.add("Parent")
        let child = await fixture.add("Child", under: parent)
        let model = fixture.makeModel()
        model.setPriority(parent, .high)
        XCTAssertEqual(fixture.store.tree.task(parent)?.priority, .high)
        XCTAssertEqual(fixture.store.tree.task(child)?.priority, TaskPriority.none)
        model.undo()
        XCTAssertEqual(fixture.store.tree.task(parent)?.priority, TaskPriority.none)
    }

    func test_setCategory_childKeepsOwnCategory() async throws {
        let fixture = await StoreFixture()
        let parent = await fixture.add("Parent")
        let child = await fixture.add("Child", under: parent)
        let work = try category("Work", in: fixture)
        let model = fixture.makeModel()
        model.setCategory(parent, work.id)
        XCTAssertEqual(fixture.store.tree.task(parent)?.categoryID, work.id)
        XCTAssertNil(fixture.store.tree.task(child)?.categoryID)
    }

    func test_setCategory_nilClearsAssignment() async throws {
        let fixture = await StoreFixture()
        let task = await fixture.add("Task")
        let work = try category("Work", in: fixture)
        let model = fixture.makeModel()
        model.setCategory(task, work.id)
        model.setCategory(task, nil)
        XCTAssertNil(fixture.store.tree.task(task)?.categoryID)
    }

    func test_categoryFor_missingCategory_returnsNil() async throws {
        let fixture = await StoreFixture()
        let id = await fixture.add("Task")
        let model = fixture.makeModel()
        var task = try XCTUnwrap(fixture.store.tree.task(id))
        task.categoryID = UUID()
        XCTAssertNil(model.category(for: task))
        let work = try category("Work", in: fixture)
        task.categoryID = work.id
        XCTAssertEqual(model.category(for: task), work)
    }

    func test_setPriority_sameValue_recordsNoUndoStep() async throws {
        let fixture = await StoreFixture()
        let id = await fixture.add("Task")
        let model = fixture.makeModel()
        model.setPriority(id, .none)               // unchanged → no undo step
        model.undo()                               // so this undoes the creation
        XCTAssertNil(fixture.store.tree.task(id))
    }

    func test_categories_followCatalogOrder() async throws {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        XCTAssertEqual(model.categories.map(\.name), ["Personal", "Work", "Projects", "Learning", "Ideas"])
    }

    func test_categoryMenuItems_noneFirstThenCatalogOrder() async throws {
        let fixture = await StoreFixture()
        let items = CategoryMenuContent.items(categories: fixture.store.catalog.ordered)
        XCTAssertEqual(items.map(\.title), ["No category", "Personal", "Work", "Projects", "Learning", "Ideas"])
        XCTAssertNil(items.first?.id)
        XCTAssertEqual(items.dropFirst().map(\.id), fixture.store.catalog.ordered.map(\.id))
    }

    func test_priorityMenuOrder_urgentFirst() {
        XCTAssertEqual(PriorityMenuContent.order, [.urgent, .high, .medium, .low, .none])
    }

    func test_categoryMenuSelection_missingCategory_isNoCategory() async throws {
        let fixture = await StoreFixture()
        let catalog = fixture.store.catalog.ordered
        XCTAssertNil(CategoryMenuContent.selection(current: UUID(), categories: catalog))
        XCTAssertNil(CategoryMenuContent.selection(current: nil, categories: catalog))
        XCTAssertEqual(CategoryMenuContent.selection(current: catalog[1].id, categories: catalog), catalog[1].id)
    }
}
