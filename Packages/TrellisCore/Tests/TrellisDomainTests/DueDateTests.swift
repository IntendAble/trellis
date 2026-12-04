import XCTest
@testable import TrellisDomain

final class DueDateTests: XCTestCase {
    private func calendar(_ zone: String = "Europe/London") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    /// 2026-12-03 10:00 in London.
    private var now: Date { date(2026, 12, 3, 10, 0) }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0, zone: String = "Europe/London") -> Date {
        calendar(zone).date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    // MARK: DueDate

    func test_dayString_roundTrips() {
        XCTAssertEqual(DueDate.day(year: 2026, month: 12, day: 5).dayString, "2026-12-05")
        XCTAssertEqual(DueDate.day(fromString: "2026-12-05"), .day(year: 2026, month: 12, day: 5))
        XCTAssertNil(DueDate.moment(now).dayString)
    }

    func test_dayFromString_rejectsImpossibleAndMalformed() {
        XCTAssertNil(DueDate.day(fromString: "2026-02-30"))
        XCTAssertNil(DueDate.day(fromString: "2026-1-5"))
        XCTAssertNil(DueDate.day(fromString: "x"))
        XCTAssertNil(DueDate.day(fromString: "2026-12-05T10"))
        XCTAssertNotNil(DueDate.day(fromString: "2028-02-29"))
    }

    func test_dueStatus_moment() {
        let cal = calendar()
        XCTAssertEqual(DueDate.moment(now.addingTimeInterval(-60)).status(now: now, calendar: cal), .overdue)
        XCTAssertEqual(DueDate.moment(date(2026, 12, 3, 17)).status(now: now, calendar: cal), .today)
        XCTAssertEqual(DueDate.moment(date(2026, 12, 4, 9)).status(now: now, calendar: cal), .upcoming)
    }

    func test_dueStatus_day_notOverdueUntilDayEnds() {
        let cal = calendar()
        let today = DueDate.day(year: 2026, month: 12, day: 3)
        XCTAssertEqual(today.status(now: date(2026, 12, 3, 23, 59), calendar: cal), .today)
        XCTAssertEqual(today.status(now: date(2026, 12, 4, 0, 1), calendar: cal), .overdue)
        XCTAssertEqual(DueDate.day(year: 2026, month: 12, day: 4).status(now: now, calendar: cal), .upcoming)
        XCTAssertEqual(DueDate.day(year: 2025, month: 12, day: 31).status(now: now, calendar: cal), .overdue)
    }

    func test_dueStatus_day_independentOfTimeZone() {
        // 2026-12-03 20:00 UTC is already Dec 4 in Auckland and still Dec 3 in Los Angeles.
        let instant = date(2026, 12, 3, 20, 0, zone: "UTC")
        let dec4 = DueDate.day(year: 2026, month: 12, day: 4)
        XCTAssertEqual(dec4.status(now: instant, calendar: calendar("Pacific/Auckland")), .today)
        XCTAssertEqual(dec4.status(now: instant, calendar: calendar("America/Los_Angeles")), .upcoming)
    }

    // MARK: TaskTree

    func test_setDue_setsAndClears_updatesTimestamp() throws {
        var tree = TaskTree(tasks: [])
        let id = try tree.add("A")
        try tree.setDue(id, .day(year: 2026, month: 12, day: 5), now: t1, calendar: calendar())
        XCTAssertEqual(tree.task(id)?.due, .day(year: 2026, month: 12, day: 5))
        XCTAssertEqual(tree.task(id)?.updatedAt, t1)
        try tree.setDue(id, nil, now: t2, calendar: calendar())
        XCTAssertNil(tree.task(id)?.due)
        XCTAssertEqual(tree.task(id)?.updatedAt, t2)
    }

    func test_setDue_doesNotTouchSubtasks() throws {
        var tree = TaskTree(tasks: [])
        let parent = try tree.add("P")
        let child = try tree.add("C", under: parent)
        try tree.setDue(parent, .moment(now), now: t1, calendar: calendar())
        XCTAssertNil(tree.task(child)?.due)
        XCTAssertEqual(tree.task(child)?.updatedAt, t0)
    }

    func test_setDue_invalidDay_throws() throws {
        var tree = TaskTree(tasks: [])
        let id = try tree.add("A")
        XCTAssertThrowsError(try tree.setDue(id, .day(year: 2026, month: 2, day: 30), now: t1, calendar: calendar())) {
            XCTAssertEqual($0 as? TaskTreeError, .invalidDueDate)
        }
        XCTAssertThrowsError(try tree.setDue(UUID(), nil, now: t1, calendar: calendar()))
        XCTAssertNil(tree.task(id)?.due)
    }

    func test_completing_keepsDue() throws {
        var tree = TaskTree(tasks: [])
        let id = try tree.add("A")
        try tree.setDue(id, .moment(now), now: t1, calendar: calendar())
        try tree.setCompleted(id, true, now: t2)
        XCTAssertEqual(tree.task(id)?.due, .moment(now))
    }

    func test_isActive_falseForCompletedOrHiddenAncestor() throws {
        var tree = TaskTree(tasks: [])
        let parent = try tree.add("P")
        let child = try tree.add("C", under: parent)
        let done = try tree.add("D")
        try tree.setCompleted(done, true, now: t1)
        XCTAssertTrue(tree.isActive(child))
        try tree.setHidden(parent, true, now: t1)
        XCTAssertFalse(tree.isActive(child))
        XCTAssertFalse(tree.isActive(done))
        XCTAssertFalse(tree.isActive(UUID()))
    }

    // MARK: MenuBarCount

    private func countingTree() throws -> TaskTree {
        let cal = calendar()
        var tree = TaskTree(tasks: [])
        try tree.setDue(try tree.add("today"), .day(year: 2026, month: 12, day: 3), now: t0, calendar: cal)
        try tree.setDue(try tree.add("overdue"), .moment(date(2026, 12, 1, 9)), now: t0, calendar: cal)
        try tree.setDue(try tree.add("later"), .day(year: 2026, month: 12, day: 9), now: t0, calendar: cal)
        try tree.add("undated")
        let done = try tree.add("done overdue")
        try tree.setDue(done, .day(year: 2026, month: 12, day: 1), now: t0, calendar: cal)
        try tree.setCompleted(done, true, now: t0)
        let hiddenParent = try tree.add("hidden")
        let underHidden = try tree.add("under hidden", under: hiddenParent)
        try tree.setDue(underHidden, .day(year: 2026, month: 12, day: 3), now: t0, calendar: cal)
        try tree.setHidden(hiddenParent, true, now: t0)
        return tree
    }

    func test_menuBarCount_dueToday_countsTodayAndOverdueActiveOnly() throws {
        XCTAssertEqual(MenuBarCount.value(tree: try countingTree(), mode: .dueToday, now: now, calendar: calendar()), 2)
    }

    func test_menuBarCount_open_countsActive() throws {
        // today, overdue, later, undated
        XCTAssertEqual(MenuBarCount.value(tree: try countingTree(), mode: .open, now: now, calendar: calendar()), 4)
    }

    func test_menuBarCount_off_isNil() throws {
        XCTAssertNil(MenuBarCount.value(tree: try countingTree(), mode: .off, now: now, calendar: calendar()))
    }

    func test_menuBarCount_none_isZero() {
        XCTAssertEqual(MenuBarCount.value(tree: TaskTree(tasks: []), mode: .dueToday, now: now, calendar: calendar()), 0)
    }
}
