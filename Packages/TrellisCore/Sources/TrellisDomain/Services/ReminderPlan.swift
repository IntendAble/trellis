import Foundation

/// How long before the due time a reminder fires, in minutes.
public enum ReminderOffset: Int, CaseIterable, Sendable {
    case atDue = 0
    case minutes5 = 5
    case minutes15 = 15
    case minutes30 = 30
    case hour1 = 60
    case day1 = 1440
    case days2 = 2880
    case week1 = 10080
}

/// The reminder rules shared by every dated task (set in Settings).
public struct ReminderRules: Sendable, Equatable {
    public var isEnabled: Bool
    /// Three slots; nil means "none".
    public var offsets: [ReminderOffset?]
    /// When date-only tasks remind, local time.
    public var dateOnlyHour: Int
    public var dateOnlyMinute: Int

    public init(isEnabled: Bool = true, offsets: [ReminderOffset?] = [.atDue, nil, nil], dateOnlyHour: Int = 9, dateOnlyMinute: Int = 0) {
        self.isEnabled = isEnabled
        self.offsets = offsets
        self.dateOnlyHour = dateOnlyHour
        self.dateOnlyMinute = dateOnlyMinute
    }

    /// The chosen offsets without "none" and duplicates, in slot order.
    public var effectiveOffsets: [ReminderOffset] {
        var seen: Set<ReminderOffset> = []
        return offsets.compactMap { $0 }.filter { seen.insert($0).inserted }
    }
}

/// One reminder that should be pending.
public struct ReminderRequest: Sendable, Equatable {
    public let id: String
    public let taskID: UUID
    public let offset: ReminderOffset
    public let fireDate: Date

    public init(id: String, taskID: UUID, offset: ReminderOffset, fireDate: Date) {
        self.id = id
        self.taskID = taskID
        self.offset = offset
        self.fireDate = fireDate
    }
}

/// The reminders that should be pending for a tree, computed from scratch each time.
public enum ReminderPlan {
    /// macOS keeps at most this many pending notifications per app.
    public static let limit = 64

    /// The instant a due date refers to. Date-only dates use the rules' local reminder time.
    public static func dueInstant(_ due: DueDate, rules: ReminderRules, calendar: Calendar) -> Date? {
        switch due {
        case .moment(let date):
            return date
        case let .day(year, month, day):
            return calendar.dueDates.date(from: DateComponents(year: year, month: month, day: day,
                                                      hour: rules.dateOnlyHour, minute: rules.dateOnlyMinute))
        }
    }

    /// Requests for every active dated task and offset whose fire date is after `now`, soonest first,
    /// capped at `limit - reservedSlots` (slots held by pending snoozes).
    public static func requests(tree: TaskTree, rules: ReminderRules, now: Date, calendar: Calendar, reservedSlots: Int = 0) -> [ReminderRequest] {
        guard rules.isEnabled else { return [] }
        var result: [ReminderRequest] = []
        for task in tree.tasksByID.values where tree.isActive(task.id) {
            guard let due = task.due, let instant = dueInstant(due, rules: rules, calendar: calendar) else { continue }
            for offset in rules.effectiveOffsets {
                let fireDate = instant.addingTimeInterval(-Double(offset.rawValue) * 60)
                guard fireDate > now else { continue }
                result.append(ReminderRequest(id: "due.\(task.id.uuidString).\(offset.rawValue)",
                                              taskID: task.id, offset: offset, fireDate: fireDate))
            }
        }
        result.sort { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }
        return Array(result.prefix(max(0, limit - reservedSlots)))
    }
}
