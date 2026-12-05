import XCTest
@testable import TrellisDomain

final class ReminderPlanTests: XCTestCase {
    private func calendar(_ zone: String = "Europe/London") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0, zone: String = "Europe/London") -> Date {
        calendar(zone).date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    private var now: Date { date(2026, 12, 3, 10, 0) }

    private func tree(_ dues: [DueDate?]) throws -> (TaskTree, [UUID]) {
        var tree = TaskTree(tasks: [])
        var ids: [UUID] = []
        for (index, due) in dues.enumerated() {
            let id = try tree.add("T\(index)")
            if let due { try tree.setDue(id, due, now: t0, calendar: calendar()) }
            ids.append(id)
        }
        return (tree, ids)
    }

    func test_plan_momentWithOffsets() throws {
        let (tree, ids) = try tree([.moment(date(2026, 12, 3, 17))])
        let rules = ReminderRules(offsets: [.atDue, .hour1, nil])
        let requests = ReminderPlan.requests(tree: tree, rules: rules, now: now, calendar: calendar())
        XCTAssertEqual(requests, [
            ReminderRequest(id: "due.\(ids[0].uuidString).60", taskID: ids[0], offset: .hour1, fireDate: date(2026, 12, 3, 16)),
            ReminderRequest(id: "due.\(ids[0].uuidString).0", taskID: ids[0], offset: .atDue, fireDate: date(2026, 12, 3, 17)),
        ])
    }

    func test_plan_day_usesLocalReminderTime() throws {
        let (tree, _) = try tree([.day(year: 2026, month: 12, day: 4)])
        var rules = ReminderRules()
        rules.dateOnlyHour = 9
        rules.dateOnlyMinute = 30
        let london = ReminderPlan.requests(tree: tree, rules: rules, now: now, calendar: calendar())
        XCTAssertEqual(london.map(\.fireDate), [date(2026, 12, 4, 9, 30)])
        let tokyo = ReminderPlan.requests(tree: tree, rules: rules, now: now, calendar: calendar("Asia/Tokyo"))
        XCTAssertEqual(tokyo.map(\.fireDate), [date(2026, 12, 4, 9, 30, zone: "Asia/Tokyo")])
    }

    func test_plan_dropsPastFireDates() throws {
        let (tree, _) = try tree([.moment(date(2026, 12, 3, 10, 30))])
        let rules = ReminderRules(offsets: [.atDue, .hour1, .minutes15])
        let requests = ReminderPlan.requests(tree: tree, rules: rules, now: now, calendar: calendar())
        XCTAssertEqual(requests.map(\.offset), [.minutes15, .atDue])
    }

    func test_plan_skipsInactiveAndUndated() throws {
        var (tree, ids) = try tree([.moment(date(2026, 12, 4, 9)), nil, .moment(date(2026, 12, 4, 9))])
        try tree.setCompleted(ids[0], true, now: t1)
        let child = try tree.add("child", under: ids[2])
        try tree.setDue(child, .moment(date(2026, 12, 5, 9)), now: t1, calendar: calendar())
        try tree.setHidden(ids[2], true, now: t1)
        XCTAssertEqual(ReminderPlan.requests(tree: tree, rules: ReminderRules(), now: now, calendar: calendar()), [])
    }

    func test_plan_disabled_isEmpty() throws {
        let (tree, _) = try tree([.moment(date(2026, 12, 4, 9))])
        var rules = ReminderRules()
        rules.isEnabled = false
        XCTAssertEqual(ReminderPlan.requests(tree: tree, rules: rules, now: now, calendar: calendar()), [])
    }

    func test_rules_effectiveOffsets_dedupes() {
        XCTAssertEqual(ReminderRules(offsets: [.day1, nil, .day1]).effectiveOffsets, [.day1])
        XCTAssertEqual(ReminderRules(offsets: [nil, .minutes5, .atDue]).effectiveOffsets, [.minutes5, .atDue])
        XCTAssertEqual(ReminderRules().effectiveOffsets, [.atDue])
    }

    func test_plan_capsAtLimit_soonestFirst() throws {
        let dues: [DueDate?] = (0..<70).map { .moment(now.addingTimeInterval(Double(70 - $0) * 3600)) }
        let (tree, _) = try tree(dues)
        let all = ReminderPlan.requests(tree: tree, rules: ReminderRules(), now: now, calendar: calendar())
        XCTAssertEqual(all.count, 64)
        XCTAssertEqual(all.first?.fireDate, now.addingTimeInterval(3600))
        XCTAssertEqual(all.last?.fireDate, now.addingTimeInterval(64 * 3600))
        XCTAssertEqual(all.map(\.fireDate), all.map(\.fireDate).sorted())
        let reserved = ReminderPlan.requests(tree: tree, rules: ReminderRules(), now: now, calendar: calendar(), reservedSlots: 2)
        XCTAssertEqual(reserved.count, 62)
    }
}
