import XCTest
import TrellisDomain
@testable import Trellis

@MainActor
final class TaskListDueTests: XCTestCase {
    private var london: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        return calendar
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        london.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    // MARK: Model

    func test_setDue_recordsOneUndoStep() async throws {
        let fixture = await StoreFixture()
        let id = await fixture.add("Task")
        let model = fixture.makeModel()
        var calls = 0
        model.onDueDateSet = { calls += 1 }
        model.setDue(id, .day(year: 2026, month: 12, day: 5))
        XCTAssertEqual(fixture.store.tree.task(id)?.due, .day(year: 2026, month: 12, day: 5))
        XCTAssertEqual(calls, 1)
        model.undo()
        XCTAssertNil(fixture.store.tree.task(id)?.due)
        XCTAssertNotNil(fixture.store.tree.task(id), "undo removed only the date")
    }

    func test_setDue_sameValue_noUndo() async throws {
        let fixture = await StoreFixture()
        let id = await fixture.add("Task")
        let model = fixture.makeModel()
        model.setDue(id, nil)
        model.undo()
        XCTAssertNil(fixture.store.tree.task(id), "the no-op recorded nothing, so undo removed the task")
    }

    func test_setDue_removing_doesNotCallDueDateSet() async throws {
        let fixture = await StoreFixture()
        let id = await fixture.add("Task")
        let model = fixture.makeModel()
        model.setDue(id, .moment(Date(timeIntervalSince1970: 1_800_000_000)))
        var calls = 0
        model.onDueDateSet = { calls += 1 }
        model.setDue(id, nil)
        XCTAssertEqual(calls, 0)
    }

    func test_editDueKey_opensEditorForSelection() async throws {
        let fixture = await StoreFixture()
        let id = await fixture.add("Task")
        let model = fixture.makeModel()
        model.select(id)
        XCTAssertTrue(model.handle(.editDue, textFieldFocused: false))
        XCTAssertEqual(model.dueEditorID, id)
        model.finishDueEditor(id, result: nil)
        XCTAssertNil(model.dueEditorID)
        XCTAssertNil(fixture.store.tree.task(id)?.due)
    }

    func test_editDueKey_noSelection_ignored() async throws {
        let fixture = await StoreFixture()
        await fixture.add("Task")
        let model = fixture.makeModel()
        XCTAssertFalse(model.handle(.editDue, textFieldFocused: false))
        XCTAssertNil(model.dueEditorID)
    }

    func test_editDueKey_whileTyping_ignored() async throws {
        let fixture = await StoreFixture()
        let id = await fixture.add("Task")
        let model = fixture.makeModel()
        model.select(id)
        XCTAssertFalse(model.handle(.editDue, textFieldFocused: true))
        XCTAssertNil(model.dueEditorID)
    }

    func test_finishDueEditor_appliesResult() async throws {
        let fixture = await StoreFixture()
        let id = await fixture.add("Task")
        let model = fixture.makeModel()
        model.openDueEditor(id)
        model.finishDueEditor(id, result: .some(.day(year: 2026, month: 12, day: 9)))
        XCTAssertEqual(fixture.store.tree.task(id)?.due, .day(year: 2026, month: 12, day: 9))
        model.openDueEditor(id)
        model.finishDueEditor(id, result: .some(nil))
        XCTAssertNil(fixture.store.tree.task(id)?.due)
    }

    // MARK: Draft

    func test_dueDraft_initial_noDate_today_nextWholeHour() {
        let draft = DueDraft.initial(for: nil, now: date(2026, 12, 3, 10, 20), calendar: london)
        XCTAssertFalse(draft.hasTime)
        XCTAssertEqual(draft.date, date(2026, 12, 3, 11))
    }

    func test_dueDraft_initial_existingMoment() {
        let draft = DueDraft.initial(for: .moment(date(2026, 12, 9, 17, 30)), now: date(2026, 12, 3, 10), calendar: london)
        XCTAssertTrue(draft.hasTime)
        XCTAssertEqual(draft.date, date(2026, 12, 9, 17, 30))
    }

    func test_dueDraft_initial_existingDay_usesNineOClock() {
        let draft = DueDraft.initial(for: .day(year: 2026, month: 12, day: 9), now: date(2026, 12, 3, 10), calendar: london)
        XCTAssertFalse(draft.hasTime)
        XCTAssertEqual(draft.date, date(2026, 12, 9, 9))
    }

    func test_dueDraft_toDueDate_dayVsMoment() {
        var draft = DueDraft(date: date(2026, 12, 9, 17, 30), hasTime: false)
        XCTAssertEqual(draft.dueDate(calendar: london), .day(year: 2026, month: 12, day: 9))
        draft.hasTime = true
        XCTAssertEqual(draft.dueDate(calendar: london), .moment(date(2026, 12, 9, 17, 30)))
    }

    func test_dueDraft_quickDays_keepTimeOfDay() {
        var draft = DueDraft(date: date(2026, 12, 9, 17, 30), hasTime: true)
        draft.setDay(date(2026, 12, 4, 8), calendar: london)
        XCTAssertEqual(draft.date, date(2026, 12, 4, 17, 30))
    }
}
