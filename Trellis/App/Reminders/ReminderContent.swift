import Foundation
import TrellisDomain

/// What a reminder says. Titles are left out when the user turned them off in Settings.
enum ReminderContent {
    static func make(id: String, task: TaskItem, due: DueDate, fireDate: Date, breadcrumb: [String],
                     prefs: NotificationPreferences, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> PendingReminder {
        var body = DueText.sentence(due, now: fireDate, calendar: calendar, locale: locale)
        if prefs.showTitles, !breadcrumb.isEmpty {
            body += "\n" + breadcrumb.joined(separator: " › ")
        }
        return PendingReminder(
            id: id,
            taskID: task.id,
            fireDate: fireDate,
            title: prefs.showTitles ? task.title : String(localized: "A task is due"),
            body: body,
            sound: prefs.sound.rawValue,
            dueKey: dueKey(due)
        )
    }

    static func dueKey(_ due: DueDate) -> String {
        switch due {
        case .day: return due.dayString ?? ""
        case .moment(let date): return String(Int(date.timeIntervalSince1970.rounded(.down)))
        }
    }

    /// The task id in `due.<id>.<minutes>` or `snooze.<id>`.
    static func taskID(fromRequestID id: String) -> UUID? {
        let parts = id.split(separator: ".")
        guard parts.count >= 2, parts[0] == "due" || parts[0] == "snooze" else { return nil }
        return UUID(uuidString: String(parts[1]))
    }
}
