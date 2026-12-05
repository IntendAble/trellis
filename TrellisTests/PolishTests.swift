import XCTest
import TrellisDomain
@testable import Trellis

/// M10 polish: completion linger in Hide mode, notice timer restarts, reveal scrolls, due draft at night.
@MainActor
final class PolishTests: XCTestCase {
    func test_completedHide_rowLingersThenLeaves_selectionMovesAfter() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let b = await fixture.add("B")
        let model = fixture.makeModel()
        model.completionLinger = .milliseconds(80)
        model.setCompletedDisplay(.hide)
        model.select(a)
        _ = model.handle(.space, textFieldFocused: false)
        XCTAssertEqual(model.rows.map(\.id), [a, b], "the completed row stays briefly so the change is visible")
        XCTAssertEqual(model.selection, a)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(model.rows.map(\.id), [b])
        XCTAssertEqual(model.selection, b)
    }

    func test_completedHide_reopeningWhileLingering_keepsRow() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let model = fixture.makeModel()
        model.completionLinger = .milliseconds(80)
        model.setCompletedDisplay(.hide)
        model.toggleCompleted(a)
        model.toggleCompleted(a)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(model.rows.map(\.id), [a])
    }

    func test_rearrangeHint_eachPressRestartsItsTimer() async {
        let fixture = await StoreFixture()
        let b = await fixture.add("B")
        let model = fixture.makeModel()
        model.setSort(.alphabetical)
        model.indent(b)
        let first = model.noticeToken
        model.indent(b)
        XCTAssertNotEqual(model.noticeToken, first)
    }

    func test_reveal_requestsScrollEvenWhenAlreadySelected() async {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let model = fixture.makeModel()
        model.select(a)
        let before = model.scrollRequest
        model.reveal(a)
        XCTAssertNotEqual(model.scrollRequest, before)
    }

    func test_dueDraft_lateEvening_defaultsToToday() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        let lateEvening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 23, minute: 30))!
        let draft = DueDraft.initial(for: nil, now: lateEvening, calendar: calendar)
        XCTAssertEqual(draft.dueDate(calendar: calendar), .day(year: 2026, month: 12, day: 5))
    }
}
