import XCTest
import TrellisDomain
@testable import Trellis

@MainActor
final class OutlineSnapshotTests: XCTestCase {
    private func keys(_ model: TaskListModel) -> [String] {
        OutlineSnapshot.make(model: model, theme: Theme(), style: .trailingDot).items.map { item in
            switch item {
            case .task(let cell): "task:\(cell.row.task.title)"
            case .editing(let id, _): "edit:\(model.store.tree.task(id)?.title ?? "?")"
            case .draft: "draft"
            case .tags: "tags"
            case .notes(let id, _): "notes:\(model.store.tree.task(id)?.title ?? "?")"
            }
        }
    }

    func test_items_subtaskDraft_followsParentsLastVisibleDescendant() async throws {
        let fixture = await StoreFixture()
        let p = await fixture.add("P")
        await fixture.add("C", under: p)
        await fixture.add("Q")
        let model = fixture.makeModel()
        model.beginSubtaskDraft(under: p)
        XCTAssertEqual(keys(model), ["task:P", "task:C", "draft", "task:Q"])
        model.finishDraft()
        model.beginRootDraft()
        XCTAssertEqual(keys(model), ["task:P", "task:C", "task:Q", "draft"])
    }

    func test_items_editingRow_isHosted_withTagSuggestionsUnderIt() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        await fixture.add("B")
        let model = fixture.makeModel()
        model.beginEditingTitle(a)
        XCTAssertEqual(keys(model), ["edit:A", "task:B"])
        model.updateEditingTitle("A #Wo")
        XCTAssertEqual(keys(model), ["edit:A", "tags", "task:B"])
    }

    func test_items_notesEditor_followsItsRow_andTaskRowsKeepTheirIndex() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        await fixture.add("B")
        let model = fixture.makeModel()
        model.toggleNotesEditor(a)
        let items = OutlineSnapshot.make(model: model, theme: Theme(), style: .trailingDot).items
        XCTAssertEqual(keys(model), ["task:A", "notes:A", "task:B"])
        XCTAssertEqual(items.map(\.rowIndex), [0, nil, 1])
    }

    func test_items_selectionAndDueEditor_markOnlyTheirRow() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let b = await fixture.add("B")
        let model = fixture.makeModel()
        model.select(b)
        model.dueEditorID = b
        let cells = OutlineSnapshot.make(model: model, theme: Theme(), style: .trailingDot).items.compactMap { item -> TaskCellModel? in
            if case .task(let cell) = item { return cell } else { return nil }
        }
        XCTAssertEqual(cells.map(\.isSelected), [false, true])
        XCTAssertEqual(cells.map(\.isDueEditorOpen), [false, true])
        XCTAssertEqual(cells.first?.row.id, a)
    }
}

final class OutlineDiffTests: XCTestCase {
    func test_changes_expandAndCollapse_insertAndRemoveOnlyThoseRows() {
        XCTAssertEqual(OutlineDiff.changes(from: ["p", "q"], to: ["p", "c1", "c2", "q"]),
                       .init(removed: [], inserted: [1, 2]))
        XCTAssertEqual(OutlineDiff.changes(from: ["p", "c1", "c2", "q"], to: ["p", "q"]),
                       .init(removed: [1, 2], inserted: []))
    }

    func test_changes_removeAndInsertTogether_useOldAndNewIndexes() {
        XCTAssertEqual(OutlineDiff.changes(from: ["a", "b", "c"], to: ["a", "c", "d"]),
                       .init(removed: [1], inserted: [2]))
    }

    func test_changes_rowsThatStayChangeOrder_returnsNil() {
        XCTAssertNil(OutlineDiff.changes(from: ["a", "b", "c"], to: ["b", "a", "c"]))
        XCTAssertNil(OutlineDiff.changes(from: ["a", "a"], to: ["a"]))
    }

    func test_changes_sameRows_isEmpty() {
        XCTAssertEqual(OutlineDiff.changes(from: ["a", "b"], to: ["a", "b"]), .init(removed: [], inserted: []))
    }
}
