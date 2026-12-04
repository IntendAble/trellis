import AppKit
import XCTest
import TrellisDomain
@testable import Trellis

@MainActor
final class CategoriesSettingsModelTests: XCTestCase {
    private func names(_ model: CategoriesSettingsModel) -> [String] { model.categories.map(\.name) }

    func test_add_twice_namesAreUnique() async throws {
        let fixture = await StoreFixture()
        let model = CategoriesSettingsModel(store: fixture.store)
        XCTAssertNotNil(model.add())
        XCTAssertNotNil(model.add())
        XCTAssertNotNil(model.add())
        XCTAssertEqual(names(model).suffix(3), ["New category", "New category 2", "New category 3"])
        XCTAssertNil(model.errorMessage)
    }

    func test_rename_duplicateIgnoringCase_refusedWithMessage() async throws {
        let fixture = await StoreFixture()
        let model = CategoriesSettingsModel(store: fixture.store)
        let personal = try XCTUnwrap(model.categories.first { $0.name == "Personal" })
        XCTAssertFalse(model.rename(personal.id, to: "work"))
        XCTAssertEqual(model.errorMessage, "A category with this name already exists.")
        XCTAssertEqual(fixture.store.catalog.category(personal.id)?.name, "Personal")
        XCTAssertNil(fixture.store.lastError)
        XCTAssertTrue(model.rename(personal.id, to: "Home"))
        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(fixture.store.catalog.category(personal.id)?.name, "Home")
    }

    func test_rename_whitespace_refusedWithMessage() async throws {
        let fixture = await StoreFixture()
        let model = CategoriesSettingsModel(store: fixture.store)
        let personal = try XCTUnwrap(model.categories.first)
        XCTAssertFalse(model.rename(personal.id, to: "   "))
        XCTAssertEqual(model.errorMessage, "Category names can't be empty.")
        XCTAssertEqual(fixture.store.catalog.category(personal.id)?.name, "Personal")
    }

    func test_move_onMoveSemantics_renumbers() async throws {
        let fixture = await StoreFixture()
        let model = CategoriesSettingsModel(store: fixture.store)
        model.move(fromOffsets: IndexSet(integer: 0), toOffset: 3)
        XCTAssertEqual(names(model), ["Work", "Projects", "Personal", "Learning", "Ideas"])
        XCTAssertEqual(model.categories.map(\.sortIndex), [0, 1, 2, 3, 4])
        model.move(fromOffsets: IndexSet(integer: 4), toOffset: 0)
        XCTAssertEqual(names(model), ["Ideas", "Work", "Projects", "Personal", "Learning"])
    }

    func test_assignedTaskCount_includesHiddenAndCompleted() async throws {
        let fixture = await StoreFixture()
        let model = CategoriesSettingsModel(store: fixture.store)
        let work = try XCTUnwrap(model.categories.first { $0.name == "Work" })
        let a = await fixture.add("A")
        let b = await fixture.add("B", under: a)
        let c = await fixture.add("C")
        await fixture.add("D")
        fixture.store.mutateTasks { tree, now in
            for id in [a, b, c] { try tree.setCategory(id, work.id, now: now) }
            try tree.setHidden(a, true, now: now)
            try tree.setCompleted(c, true, now: now)
        }
        XCTAssertEqual(model.assignedTaskCount(work.id), 3)
    }

    func test_delete_uncategorizesTasks_andUndoRestores() async throws {
        let fixture = await StoreFixture()
        let model = CategoriesSettingsModel(store: fixture.store)
        let work = try XCTUnwrap(model.categories.first { $0.name == "Work" })
        let task = await fixture.add("Task")
        fixture.store.mutateTasks { tree, now in try tree.setCategory(task, work.id, now: now) }
        model.delete(work.id)
        XCTAssertNil(fixture.store.catalog.category(work.id))
        XCTAssertNil(fixture.store.tree.task(task)?.categoryID)
        fixture.store.undo()
        XCTAssertNotNil(fixture.store.catalog.category(work.id))
        XCTAssertEqual(fixture.store.tree.task(task)?.categoryID, work.id)
    }

    func test_setColorAndSymbol_update() async throws {
        let fixture = await StoreFixture()
        let model = CategoriesSettingsModel(store: fixture.store)
        let work = try XCTUnwrap(model.categories.first { $0.name == "Work" })
        model.setColor(work.id, .pink)
        model.setSymbol(work.id, "hammer")
        XCTAssertEqual(fixture.store.catalog.category(work.id)?.color, .pink)
        XCTAssertEqual(fixture.store.catalog.category(work.id)?.symbolName, "hammer")
    }

    func test_curatedSymbols_allExistOnThisSystem() {
        XCTAssertEqual(CategoriesSettingsModel.curatedSymbols.count, 40)
        XCTAssertEqual(Set(CategoriesSettingsModel.curatedSymbols).count, 40)
        for name in ["person", "briefcase", "folder", "book", "lightbulb", "tag"] {
            XCTAssertTrue(CategoriesSettingsModel.curatedSymbols.contains(name), name)
        }
        for name in CategoriesSettingsModel.curatedSymbols {
            XCTAssertNotNil(NSImage(systemSymbolName: name, accessibilityDescription: nil), name)
        }
    }

    func test_commitPendingNames_savesTypedNamesWhenSettingsClose() async throws {
        let fixture = await StoreFixture()
        let model = CategoriesSettingsModel(store: fixture.store)
        let work = try XCTUnwrap(model.categories.first { $0.name == "Work" })
        model.editName(work.id, "Office")
        XCTAssertEqual(model.displayName(work.id), "Office")
        model.commitPendingNames()
        XCTAssertEqual(fixture.store.catalog.category(work.id)?.name, "Office")
        XCTAssertTrue(model.editedNames.isEmpty)
    }

    func test_commitName_refused_revertsField() async throws {
        let fixture = await StoreFixture()
        let model = CategoriesSettingsModel(store: fixture.store)
        let personal = try XCTUnwrap(model.categories.first { $0.name == "Personal" })
        model.editName(personal.id, "work")
        XCTAssertFalse(model.commitName(personal.id))
        XCTAssertEqual(model.displayName(personal.id), "Personal")
        XCTAssertEqual(model.errorMessage, "A category with this name already exists.")
    }

    func test_commitName_normalizesToSame_showsStoredName() async throws {
        let fixture = await StoreFixture()
        let model = CategoriesSettingsModel(store: fixture.store)
        let work = try XCTUnwrap(model.categories.first { $0.name == "Work" })
        model.editName(work.id, "  Work ")
        XCTAssertTrue(model.commitName(work.id))
        XCTAssertEqual(model.displayName(work.id), "Work")
    }
}
