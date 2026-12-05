import XCTest
import TrellisDomain
@testable import Trellis

/// Regression tests for the M6 final review findings (I-1 … I-5).
@MainActor
final class ReviewFixTests: XCTestCase {
    private func calendar(_ id: Calendar.Identifier, zone: String = "Europe/London") -> Calendar {
        var calendar = Calendar(identifier: id)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    // I-1: a reminder that failed to schedule before permission is scheduled once permission is granted.
    func test_permissionGranted_reconcilesFailedAdds() async {
        let fixture = await StoreFixture()
        let center = FakeNotificationCenter()
        center.state = .notDetermined
        center.failAddUnlessAllowed = true
        let scheduler = ReminderScheduler(store: fixture.store, center: center, defaults: fixture.defaults,
                                          calendar: { Calendar.current }, now: { fixture.store.currentDate() })
        let model = fixture.makeModel()
        let id = await fixture.add("First")
        model.setDue(id, .moment(fixture.store.currentDate().addingTimeInterval(3_600)))
        await scheduler.reconcile()
        XCTAssertTrue(center.pendingByID.isEmpty, "add fails before permission")
        await scheduler.dueDateWasSet()
        XCTAssertNotNil(center.pendingByID["due.\(id.uuidString).0"])
    }

    // I-2: timed reminders fire at their instant whatever the time zone; date-only ones float with local time.
    func test_triggerComponents_momentIsAbsolute_dayFloats() {
        let fire = Date(timeIntervalSince1970: 1_800_000_000)
        let moment = PendingReminder(id: "due.x.0", taskID: nil, fireDate: fire, title: "", body: "", sound: "", dueKey: "1800000000")
        let day = PendingReminder(id: "due.y.0", taskID: nil, fireDate: fire, title: "", body: "", sound: "", dueKey: "2027-01-15")
        let london = calendar(.gregorian)
        let momentParts = SystemNotificationCenter.triggerComponents(for: moment, calendar: london)
        XCTAssertEqual(momentParts.timeZone, london.timeZone)
        var newYork = calendar(.gregorian, zone: "America/New_York")
        newYork.timeZone = TimeZone(identifier: "America/New_York")!
        XCTAssertEqual(newYork.date(from: momentParts), fire, "an absolute trigger keeps its instant in another zone")
        let dayParts = SystemNotificationCenter.triggerComponents(for: day, calendar: london)
        XCTAssertNil(dayParts.timeZone)
        XCTAssertEqual(dayParts.hour, london.component(.hour, from: fire))
    }

    // I-3: a day-change notification posted off the main thread must not crash and still refreshes.
    func test_dayClock_offMainPost_refreshesOnMain() async {
        let center = NotificationCenter()
        let box = DateBox()
        let clock = DayClock(now: { box.value }, center: center)
        box.value = Date(timeIntervalSince1970: 86_400)
        await Task.detached { center.post(name: .NSCalendarDayChanged, object: nil) }.value
        try? await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(clock.now, Date(timeIntervalSince1970: 86_400))
    }

    // I-4: row labels follow the day clock, not only tree changes.
    func test_dueDisplay_followsDayClock() async {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        let start = fixture.store.currentDate()
        let box = DateBox()
        box.value = start
        let clock = DayClock(now: { box.value }, center: NotificationCenter())
        model.clock = clock
        let id = await fixture.add("Task")
        let cal = Calendar.current
        let tomorrow = cal.dateComponents([.year, .month, .day], from: cal.date(byAdding: .day, value: 1, to: start)!)
        model.setDue(id, .day(year: tomorrow.year!, month: tomorrow.month!, day: tomorrow.day!))
        XCTAssertEqual(model.dueDisplay(for: fixture.store.tree.task(id)!)?.status, .upcoming)
        box.value = cal.date(byAdding: .day, value: 1, to: start)!
        clock.refresh()
        XCTAssertEqual(model.dueDisplay(for: fixture.store.tree.task(id)!)?.status, .today)
    }

    // I-5: date-only dates are Gregorian whatever calendar the user has.
    func test_dueDraft_hebrewCalendar_storesGregorianDay() {
        let hebrew = calendar(.hebrew)
        let gregorian = calendar(.gregorian)
        let date = gregorian.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 10))!
        let draft = DueDraft(date: date, hasTime: false)
        XCTAssertEqual(draft.dueDate(calendar: hebrew), .day(year: 2026, month: 12, day: 9))
        let initial = DueDraft.initial(for: .day(year: 2026, month: 12, day: 9), now: date, calendar: hebrew)
        XCTAssertEqual(gregorian.component(.day, from: initial.date), 9)
    }

    func test_dueStatusAndPlan_buddhistCalendar_matchGregorian() throws {
        let buddhist = calendar(.buddhist)
        let gregorian = calendar(.gregorian)
        let now = gregorian.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 10))!
        let due = DueDate.day(year: 2026, month: 12, day: 3)
        XCTAssertEqual(due.status(now: now, calendar: buddhist), .today)
        XCTAssertEqual(ReminderPlan.dueInstant(due, rules: ReminderRules(), calendar: buddhist),
                       gregorian.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 9)))
        var tree = TaskTree(tasks: [])
        let id = try tree.create(title: "T", parentID: nil, now: now).id
        XCTAssertNoThrow(try tree.setDue(id, .day(year: 2026, month: 2, day: 28), now: now, calendar: calendar(.hebrew)))
        XCTAssertThrowsError(try tree.setDue(id, .day(year: 2026, month: 2, day: 30), now: now, calendar: calendar(.hebrew)))
        XCTAssertEqual(DueText.label(due, now: now, calendar: buddhist, locale: Locale(identifier: "en_GB")), "Today")
    }
}

/// Mutable date for injected clocks.
final class DateBox: @unchecked Sendable {
    var value = Date(timeIntervalSince1970: 0)
}
