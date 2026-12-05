import XCTest
@testable import TrellisDomain

/// "Due date" sort and "Due" filter (M8 additions to BC-SORT-1 and BC-FILTER).
final class TaskQueryDueTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        return calendar
    }

    /// 2027-01-15 08:00 London (t0 is 2027-01-15 08:00 UTC; London is UTC+0 in January).
    private var now: Date { t0 }

    private func ids(_ rows: [VisibleRow]) -> [UUID] { rows.map(\.id) }

    private func query(sort: TaskSort = .custom, dueOnly: Bool = false) -> TaskQuery {
        var query = TaskQuery()
        query.sort = sort
        query.dueOnly = dueOnly
        query.now = now
        query.calendar = calendar
        return query
    }

    func test_sortDueDate_datedSoonestFirst_undatedAfterInCustomOrder() throws {
        var tree = TaskTree(tasks: [])
        let undatedA = try tree.add("Undated A")
        let later = try tree.add("Later")
        let undatedB = try tree.add("Undated B")
        let soon = try tree.add("Soon")
        let dayTask = try tree.add("Day")
        try tree.setDue(later, .moment(now.addingTimeInterval(3 * 86_400)), now: t0, calendar: calendar)
        try tree.setDue(soon, .moment(now.addingTimeInterval(3_600)), now: t0, calendar: calendar)
        try tree.setDue(dayTask, .day(year: 2027, month: 1, day: 16), now: t0, calendar: calendar)
        XCTAssertEqual(ids(tree.visibleRows(query(sort: .dueDate))), [soon, dayTask, later, undatedA, undatedB])
    }

    func test_sortDueDate_dayTaskSortsAtStartOfItsDay() throws {
        var tree = TaskTree(tasks: [])
        let timed = try tree.add("Tomorrow 09:00")
        let day = try tree.add("Tomorrow")
        try tree.setDue(timed, .moment(now.addingTimeInterval(25 * 3_600)), now: t0, calendar: calendar)
        try tree.setDue(day, .day(year: 2027, month: 1, day: 16), now: t0, calendar: calendar)
        XCTAssertEqual(ids(tree.visibleRows(query(sort: .dueDate))), [day, timed])
    }

    func test_sortDueDate_withinSiblingsOnly() throws {
        var tree = TaskTree(tasks: [])
        let parent = try tree.add("Parent")
        let childLate = try tree.add("Late", under: parent)
        let childSoon = try tree.add("Soon", under: parent)
        let rootSoon = try tree.add("Root soon")
        try tree.setDue(childLate, .moment(now.addingTimeInterval(7_200)), now: t0, calendar: calendar)
        try tree.setDue(childSoon, .moment(now.addingTimeInterval(60)), now: t0, calendar: calendar)
        try tree.setDue(rootSoon, .moment(now.addingTimeInterval(120)), now: t0, calendar: calendar)
        var q = query(sort: .dueDate)
        q.expanded = [parent]
        let rows = tree.visibleRows(q)
        XCTAssertEqual(ids(rows), [rootSoon, parent, childSoon, childLate])
        XCTAssertEqual(rows.map(\.depth), [1, 1, 2, 2])
    }

    func test_dueFilter_showsOpenTodayAndOverdue_withAncestorsAsContext() throws {
        var tree = TaskTree(tasks: [])
        let parent = try tree.add("Parent")
        let today = try tree.add("Today", under: parent)
        let overdue = try tree.add("Overdue")
        let upcoming = try tree.add("Upcoming")
        let doneToday = try tree.add("Done today")
        try tree.add("Undated")
        try tree.setDue(today, .day(year: 2027, month: 1, day: 15), now: t0, calendar: calendar)
        try tree.setDue(overdue, .moment(now.addingTimeInterval(-60)), now: t0, calendar: calendar)
        try tree.setDue(upcoming, .day(year: 2027, month: 1, day: 20), now: t0, calendar: calendar)
        try tree.setDue(doneToday, .day(year: 2027, month: 1, day: 15), now: t0, calendar: calendar)
        try tree.setCompleted(doneToday, true, now: t0)
        let rows = tree.visibleRows(query(dueOnly: true))
        XCTAssertEqual(ids(rows), [parent, today, overdue])
        XCTAssertEqual(rows.map(\.isContextOnly), [true, false, false])
    }

    func test_dueFilter_countsAsFiltering() {
        var q = TaskQuery()
        XCTAssertFalse(q.isFiltering)
        q.dueOnly = true
        XCTAssertTrue(q.isFiltering)
        XCTAssertFalse(q.allowsStructuralEdits)
        q.dueOnly = false
        q.sort = .dueDate
        XCTAssertFalse(q.allowsStructuralEdits)
    }
}
