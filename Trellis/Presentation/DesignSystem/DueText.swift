import Foundation
import TrellisDomain

/// Wording for due dates: the short row label, the notification sentence and the spoken description.
enum DueText {
    /// "Today", "Tomorrow", "Yesterday", a weekday within the next 6 days, else "12 Dec" ("12 Dec 2027" in another
    /// year). Timed dates append the short time: "Today 17:00".
    static func label(_ due: DueDate, now: Date, calendar: Calendar, locale: Locale) -> String {
        let day = dayWord(due, now: now, calendar: calendar, locale: locale, capitalized: true)
        guard let time = time(due, calendar: calendar, locale: locale) else { return day }
        return "\(day) \(time)"
    }

    /// "Due today", "Due tomorrow at 17:00", "Due Tuesday", "Due 12 Dec at 09:00". `now` is the moment the
    /// text is read (for a reminder, its fire date).
    static func sentence(_ due: DueDate, now: Date, calendar: Calendar, locale: Locale) -> String {
        let offset = dayOffset(due, now: now, calendar: calendar)
        let time = time(due, calendar: calendar, locale: locale)
        switch (offset, time) {
        case (0, nil): return String(localized: "Due today")
        case (0, let time?): return String(localized: "Due today at \(time)")
        case (1, nil): return String(localized: "Due tomorrow")
        case (1, let time?): return String(localized: "Due tomorrow at \(time)")
        case (-1, nil): return String(localized: "Due yesterday")
        case (-1, let time?): return String(localized: "Due yesterday at \(time)")
        default:
            let day = dayWord(due, now: now, calendar: calendar, locale: locale, capitalized: true)
            if let time { return String(localized: "Due \(day) at \(time)") }
            return String(localized: "Due \(day)")
        }
    }

    /// "due 5 December 2026", "due 1 December 2026 at 17:00, overdue".
    static func accessibility(_ due: DueDate, status: DueStatus, calendar: Calendar, locale: Locale) -> String {
        let date = referenceDate(due, calendar: calendar)
        let full = date.formatted(format(calendar: calendar, locale: locale).day().month(.wide).year())
        var text: String
        if let time = time(due, calendar: calendar, locale: locale) {
            text = String(localized: "due \(full) at \(time)")
        } else {
            text = String(localized: "due \(full)")
        }
        if status == .overdue { text += ", " + String(localized: "overdue") }
        return text
    }

    // MARK: - Private

    private static func format(calendar: Calendar, locale: Locale) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }

    /// Noon on the due day (for `.day`), or the instant.
    private static func referenceDate(_ due: DueDate, calendar: Calendar) -> Date {
        switch due {
        case .moment(let date):
            return date
        case let .day(year, month, day):
            return calendar.dueDates.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
        }
    }

    private static func dayOffset(_ due: DueDate, now: Date, calendar: Calendar) -> Int {
        let start = calendar.startOfDay(for: now)
        let target = calendar.startOfDay(for: referenceDate(due, calendar: calendar))
        return calendar.dateComponents([.day], from: start, to: target).day ?? 0
    }

    private static func dayWord(_ due: DueDate, now: Date, calendar: Calendar, locale: Locale, capitalized: Bool) -> String {
        let offset = dayOffset(due, now: now, calendar: calendar)
        let date = referenceDate(due, calendar: calendar)
        switch offset {
        case 0: return String(localized: "Today", comment: "Due date label: due today")
        case 1: return String(localized: "Tomorrow")
        case -1: return String(localized: "Yesterday")
        case 2...6: return date.formatted(format(calendar: calendar, locale: locale).weekday(.wide))
        default:
            let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
            let style = format(calendar: calendar, locale: locale).day().month(.abbreviated)
            return date.formatted(sameYear ? style : style.year())
        }
    }

    private static func time(_ due: DueDate, calendar: Calendar, locale: Locale) -> String? {
        guard case .moment(let date) = due else { return nil }
        return date.formatted(format(calendar: calendar, locale: locale).hour().minute())
    }
}
