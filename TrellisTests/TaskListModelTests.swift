import XCTest
import TrellisDomain
@testable import Trellis

@MainActor
final class TaskListModelTests: XCTestCase {
    func test_expansion_referencingDeletedTasks_isPrunedOnSave() async throws {
        let fixture = await StoreFixture()
        let live = await fixture.add("Live")
        await fixture.add("Child", under: live)
        let deleted = UUID()
        ExpansionStore(defaults: fixture.defaults).save([deleted])
        let model = fixture.makeModel()
        XCTAssertEqual(model.rows.count, 1)                     // unknown id ignored, no crash
        model.toggleExpanded(live)
        XCTAssertEqual(ExpansionStore(defaults: fixture.defaults).load(), [live])
    }

    func test_rows_respectExpansion() async throws {
        let fixture = await StoreFixture()
        let p = await fixture.add("P")
        let c = await fixture.add("C", under: p)
        let model = fixture.makeModel()
        XCTAssertEqual(model.rows.map(\.id), [p])
        model.toggleExpanded(p)
        XCTAssertEqual(model.rows.map(\.id), [p, c])
        model.setExpanded(p, false)
        XCTAssertEqual(model.rows.map(\.id), [p])
    }

    func test_expansion_persistsAcrossModels() async throws {
        let fixture = await StoreFixture()
        let p = await fixture.add("P")
        await fixture.add("C", under: p)
        fixture.makeModel().setExpanded(p, true)
        XCTAssertTrue(fixture.makeModel().expanded.contains(p))
        XCTAssertEqual(fixture.makeModel().rows.count, 2)
    }

    func test_moveSelection_downUpAndClamps() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let b = await fixture.add("B")
        let c = await fixture.add("C")
        let model = fixture.makeModel()
        XCTAssertNil(model.selection)
        model.moveSelection(by: 1)
        XCTAssertEqual(model.selection, a)
        model.moveSelection(by: 1)
        model.moveSelection(by: 1)
        model.moveSelection(by: 1)
        XCTAssertEqual(model.selection, c)
        model.moveSelection(by: -1)
        XCTAssertEqual(model.selection, b)
        model.moveSelection(by: -5)
        XCTAssertEqual(model.selection, a)
        model.select(nil)
        model.moveSelection(by: -1)
        XCTAssertEqual(model.selection, c)
    }
}
