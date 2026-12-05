import Foundation
import OSLog
import UserNotifications

private let logger = Logger(subsystem: "app.trellis", category: "Notifications")

enum AuthorizationState: Equatable, Sendable {
    case notDetermined, allowed, denied
}

/// A local notification Trellis has scheduled, as the scheduler sees it.
struct PendingReminder: Equatable, Sendable {
    static let dueCategory = "TASK_DUE"

    let id: String
    let taskID: UUID?
    let fireDate: Date
    let title: String
    let body: String
    /// `ReminderSound` raw value.
    let sound: String
    /// The task's due date when scheduled (`DueDate` day string or epoch seconds); snoozes compare it.
    let dueKey: String

    var isSnooze: Bool { id.hasPrefix("snooze.") }
    /// True for a date-only task (its `dueKey` is a `yyyy-MM-dd` day, not epoch seconds).
    var isDateOnly: Bool { dueKey.contains("-") }
}

/// The parts of `UNUserNotificationCenter` the scheduler uses, so tests can substitute a fake.
protocol NotificationCenterClient: Sendable {
    func authorization() async -> AuthorizationState
    func requestAuthorization() async -> Bool
    func pending() async -> [PendingReminder]
    func add(_ reminder: PendingReminder) async throws
    func removePending(_ ids: [String]) async
    func deliveredIDs() async -> [String]
    func removeDelivered(_ ids: [String]) async
}

/// The real notification center.
struct SystemNotificationCenter: NotificationCenterClient {
    static let markDoneAction = "MARK_DONE"
    static let snoozeAction = "SNOOZE"

    private var center: UNUserNotificationCenter { .current() }

    /// Registers the "Mark done" and "Snooze 10 min" actions. Call once at launch.
    func registerCategories() {
        let done = UNNotificationAction(identifier: Self.markDoneAction, title: String(localized: "Mark done"))
        let snooze = UNNotificationAction(identifier: Self.snoozeAction, title: String(localized: "Snooze 10 min"))
        center.setNotificationCategories([
            UNNotificationCategory(identifier: PendingReminder.dueCategory, actions: [done, snooze], intentIdentifiers: []),
        ])
    }

    func authorization() async -> AuthorizationState {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        default: return .allowed
        }
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            logger.error("Permission request failed: \(String(describing: type(of: error)), privacy: .public)")
            return false
        }
    }

    func pending() async -> [PendingReminder] {
        await center.pendingNotificationRequests().compactMap(Self.reminder(from:))
    }

    func add(_ reminder: PendingReminder) async throws {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.categoryIdentifier = PendingReminder.dueCategory
        content.userInfo = ["taskID": reminder.taskID?.uuidString ?? "", "sound": reminder.sound, "dueKey": reminder.dueKey]
        switch ReminderSound(rawValue: reminder.sound) ?? .standard {
        case .none: content.sound = nil
        case .standard: content.sound = .default
        case let custom: content.sound = custom.fileName.map { UNNotificationSound(named: UNNotificationSoundName($0)) }
        }
        let trigger: UNNotificationTrigger
        if reminder.isSnooze {
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, reminder.fireDate.timeIntervalSinceNow), repeats: false)
        } else {
            let parts = Self.triggerComponents(for: reminder, calendar: .current)
            trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        }
        try await center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
    }

    func removePending(_ ids: [String]) async {
        guard !ids.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    func deliveredIDs() async -> [String] {
        await center.deliveredNotifications().map(\.request.identifier)
    }

    func removeDelivered(_ ids: [String]) async {
        guard !ids.isEmpty else { return }
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    /// A timed task's reminder is pinned to its time zone so it fires at the same instant even if Trellis isn't
    /// running when the zone changes. A date-only task's reminder floats: "09:00" in whatever zone the Mac is in.
    static func triggerComponents(for reminder: PendingReminder, calendar: Calendar) -> DateComponents {
        var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: reminder.fireDate)
        if !reminder.isDateOnly { parts.timeZone = calendar.timeZone }
        return parts
    }

    private static func reminder(from request: UNNotificationRequest) -> PendingReminder? {
        let fireDate: Date?
        switch request.trigger {
        case let trigger as UNCalendarNotificationTrigger: fireDate = trigger.nextTriggerDate()
        case let trigger as UNTimeIntervalNotificationTrigger: fireDate = trigger.nextTriggerDate()
        default: fireDate = nil
        }
        guard let fireDate else { return nil }
        let info = request.content.userInfo
        return PendingReminder(
            id: request.identifier,
            taskID: (info["taskID"] as? String).flatMap(UUID.init(uuidString:)),
            fireDate: fireDate,
            title: request.content.title,
            body: request.content.body,
            sound: info["sound"] as? String ?? "",
            dueKey: info["dueKey"] as? String ?? ""
        )
    }
}
