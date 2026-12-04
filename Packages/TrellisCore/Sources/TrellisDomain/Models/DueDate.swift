import Foundation

/// When a task is due: a calendar day (independent of time zone) or an absolute instant.
public enum DueDate: Sendable, Hashable {
    case day(year: Int, month: Int, day: Int)
    case moment(Date)

    /// `"2026-12-05"` for a day; nil for a moment.
    public var dayString: String? {
        guard case let .day(year, month, day) = self else { return nil }
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// Parses a strict `yyyy-MM-dd` string. Returns nil for malformed text or impossible days.
    public static func day(fromString string: String) -> DueDate? {
        let parts = string.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        let due = DueDate.day(year: year, month: month, day: day)
        return due.isValid(calendar: Calendar(identifier: .gregorian)) ? due : nil
    }

    /// False for a day that doesn't exist (February 30th).
    public func isValid(calendar: Calendar) -> Bool {
        guard case let .day(year, month, day) = self else { return true }
        let components = DateComponents(year: year, month: month, day: day)
        guard components.isValidDate(in: calendar.dueDates) else { return false }
        return (1...12).contains(month) && day >= 1
    }

    public func status(now: Date, calendar: Calendar) -> DueStatus {
        switch self {
        case .moment(let date):
            if date < now { return .overdue }
            return calendar.isDate(date, inSameDayAs: now) ? .today : .upcoming
        case let .day(year, month, day):
            let today = calendar.dueDates.dateComponents([.year, .month, .day], from: now)
            let due = (year, month, day)
            let current = (today.year ?? 0, today.month ?? 0, today.day ?? 0)
            if due < current { return .overdue }
            return due == current ? .today : .upcoming
        }
    }
}

extension Calendar {
    /// The Gregorian calendar in this calendar's time zone. `DueDate.day` values are always Gregorian, whatever
    /// calendar the user has chosen; that calendar is used only for display.
    public var dueDates: Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        return gregorian
    }
}

public enum DueStatus: Sendable, Equatable {
    case overdue, today, upcoming
}
