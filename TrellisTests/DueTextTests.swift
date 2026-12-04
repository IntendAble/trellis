import XCTest
import TrellisDomain
@testable import Trellis

final class DueTextTests: XCTestCase {
    private let locale = Locale(identifier: "en_GB")
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        calendar.locale = Locale(identifier: "en_GB")
        return calendar
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    /// Thursday 2026-12-03 10:00.
    private var now: Date { date(2026, 12, 3, 10) }

    private func label(_ due: DueDate) -> String {
        DueText.label(due, now: now, calendar: calendar, locale: locale)
    }

    func test_label_relativeWords() {
        XCTAssertEqual(label(.day(year: 2026, month: 12, day: 3)), "Today")
        XCTAssertEqual(label(.day(year: 2026, month: 12, day: 4)), "Tomorrow")
        XCTAssertEqual(label(.day(year: 2026, month: 12, day: 2)), "Yesterday")
    }

    func test_label_weekdayWithinSixDays() {
        XCTAssertEqual(label(.day(year: 2026, month: 12, day: 8)), "Tuesday")
        XCTAssertEqual(label(.day(year: 2026, month: 12, day: 9)), "Wednesday")
        XCTAssertEqual(label(.day(year: 2026, month: 12, day: 10)), "10 Dec")
    }

    func test_label_farDate() {
        XCTAssertEqual(label(.day(year: 2026, month: 12, day: 12)), "12 Dec")
        XCTAssertEqual(label(.day(year: 2026, month: 11, day: 20)), "20 Nov")
        XCTAssertEqual(label(.day(year: 2027, month: 12, day: 12)), "12 Dec 2027")
    }

    func test_label_momentAppendsTime() {
        XCTAssertEqual(label(.moment(date(2026, 12, 3, 17))), "Today 17:00")
        XCTAssertEqual(label(.moment(date(2026, 12, 12, 9, 5))), "12 Dec 09:05")
    }

    func test_sentence_relativeToFireDate() {
        let fire = date(2026, 12, 3, 17)
        XCTAssertEqual(DueText.sentence(.moment(date(2026, 12, 4, 17)), now: fire, calendar: calendar, locale: locale),
                       "Due tomorrow at 17:00")
        XCTAssertEqual(DueText.sentence(.day(year: 2026, month: 12, day: 3), now: fire, calendar: calendar, locale: locale),
                       "Due today")
        XCTAssertEqual(DueText.sentence(.day(year: 2026, month: 12, day: 8), now: fire, calendar: calendar, locale: locale),
                       "Due Tuesday")
        XCTAssertEqual(DueText.sentence(.moment(date(2026, 12, 12, 9)), now: fire, calendar: calendar, locale: locale),
                       "Due 12 Dec at 09:00")
    }

    func test_accessibility_fullDateAndOverdue() {
        XCTAssertEqual(DueText.accessibility(.day(year: 2026, month: 12, day: 5), status: .upcoming, calendar: calendar, locale: locale),
                       "due 5 December 2026")
        XCTAssertEqual(DueText.accessibility(.moment(date(2026, 12, 1, 17)), status: .overdue, calendar: calendar, locale: locale),
                       "due 1 December 2026 at 17:00, overdue")
    }
}
