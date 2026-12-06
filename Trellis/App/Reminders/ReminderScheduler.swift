import AppKit
import Observation
import OSLog
import TrellisDomain

private let logger = Logger(subsystem: "app.trellis", category: "Reminders")

enum ReminderAction: Equatable, Sendable {
    case open, markDone, snooze
}

/// Keeps the pending notifications equal to `ReminderPlan` for the current tasks and settings.
///
/// Every reconcile computes the whole plan and diffs it against what is pending, so undo, redo, crashes and
/// clock or time zone changes all take the same path. Logs counts only.
@MainActor
final class ReminderScheduler {
    static let snoozeInterval: TimeInterval = 10 * 60

    private let store: TaskStore
    private let center: any NotificationCenterClient
    private let defaults: UserDefaults
    private let calendar: () -> Calendar
    private let now: () -> Date
    /// Notification actions that arrived before the store loaded.
    private var queuedActions: [(ReminderAction, UUID)] = []
    private var running: Task<Void, Never>?
    private var debounce: Task<Void, Never>?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    /// Opens the popover on a task (notification clicked).
    var onOpenTask: ((UUID) -> Void)?
    /// Completes a task for "Mark done" through the list model, so its selection and editors follow. Returns false
    /// when the store refused the change. Nil: complete through the store directly.
    var onMarkDone: ((UUID) -> Bool)?

    init(store: TaskStore, center: any NotificationCenterClient, defaults: UserDefaults,
         calendar: @escaping () -> Calendar = { .autoupdatingCurrent }, now: @escaping () -> Date = Date.init) {
        self.store = store
        self.center = center
        self.defaults = defaults
        self.calendar = calendar
        self.now = now
    }

    // MARK: - Triggers

    /// Reconciles after task changes, setting changes, wake, clock, time zone and day changes (debounced 0.5 s).
    func start() {
        observeStore()
        let system: [(NotificationCenter, Notification.Name)] = [
            (.default, UserDefaults.didChangeNotification),
            // Permission may have been granted in System Settings meanwhile.
            (.default, NSApplication.didBecomeActiveNotification),
            (.default, .NSCalendarDayChanged),
            (.default, .NSSystemClockDidChange),
            (.default, .NSSystemTimeZoneDidChange),
            (NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification),
        ]
        for (center, name) in system {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleReconcile() }
            }
            observers.append((center, token))
        }
        scheduleReconcile()
    }

    private func observeStore() {
        withObservationTracking {
            _ = store.tree
            _ = store.loadState
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.scheduleReconcile()
                self?.observeStore()
            }
        }
    }

    func scheduleReconcile() {
        debounce?.cancel()
        debounce = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await self?.reconcile()
        }
    }

    // MARK: - Reconcile

    /// Runs one reconcile after any that is already running.
    func reconcile() async {
        let previous = running
        let task = Task { [weak self] in
            await previous?.value
            await self?.performReconcile()
        }
        running = task
        await task.value
    }

    private func performReconcile() async {
        guard store.loadState == .ready else { return }
        await flushQueuedActions()
        let prefs = NotificationPreferences.load(defaults)
        let tree = store.tree
        let calendar = calendar()
        let pending = await center.pending()

        let snoozes = pending.filter(\.isSnooze)
        let keptSnoozes = snoozes.filter { snooze in
            guard prefs.rules.isEnabled, let id = snooze.taskID, tree.isActive(id),
                  let due = tree.task(id)?.due else { return false }
            return ReminderContent.dueKey(due) == snooze.dueKey
        }
        let desired = ReminderPlan.requests(tree: tree, rules: prefs.rules, now: now(), calendar: calendar,
                                            reservedSlots: keptSnoozes.count)
            .compactMap { request -> PendingReminder? in
                guard let task = tree.task(request.taskID), let due = task.due else { return nil }
                return ReminderContent.make(id: request.id, task: task, due: due, fireDate: request.fireDate,
                                            breadcrumb: tree.breadcrumb(for: task.id), prefs: prefs, calendar: calendar)
            }
        let desiredByID = Dictionary(desired.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let existingDue = pending.filter { $0.id.hasPrefix("due.") }
        let existingByID = Dictionary(existingDue.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        var toRemove = existingDue.filter { existing in
            guard let wanted = desiredByID[existing.id] else { return true }
            return !Self.matches(existing, wanted)
        }.map(\.id)
        let keptSnoozeIDs = Set(keptSnoozes.map(\.id))
        toRemove += snoozes.map(\.id).filter { !keptSnoozeIDs.contains($0) }
        let toAdd = desired.filter { wanted in
            guard let existing = existingByID[wanted.id] else { return true }
            return !Self.matches(existing, wanted)
        }

        await center.removePending(toRemove)
        var failures = 0
        for reminder in toAdd {
            do { try await center.add(reminder) } catch { failures += 1 }
        }

        let staleDelivered = await center.deliveredIDs().filter { id in
            guard let taskID = ReminderContent.taskID(fromRequestID: id) else { return false }
            return !tree.isActive(taskID)
        }
        await center.removeDelivered(staleDelivered)

        if !toRemove.isEmpty || !toAdd.isEmpty || !staleDelivered.isEmpty || failures > 0 {
            logger.info("Reminders: +\(toAdd.count, privacy: .public) -\(toRemove.count, privacy: .public) delivered -\(staleDelivered.count, privacy: .public) failed \(failures, privacy: .public)")
        }
    }

    /// Same fire time (to the second), text and sound.
    private static func matches(_ lhs: PendingReminder, _ rhs: PendingReminder) -> Bool {
        abs(lhs.fireDate.timeIntervalSince(rhs.fireDate)) < 1 && lhs.title == rhs.title && lhs.body == rhs.body
            && lhs.sound == rhs.sound
    }

    // MARK: - Actions

    func handle(action: ReminderAction, taskID: UUID) async {
        guard store.loadState == .ready else {
            queuedActions.append((action, taskID))
            return
        }
        guard await apply(action, taskID: taskID) else { return }
        await reconcile()
    }

    /// Carries out an action. Returns true when pending reminders may need to change. Never reconciles itself,
    /// so it is safe to call from inside a reconcile.
    private func apply(_ action: ReminderAction, taskID: UUID) async -> Bool {
        guard let task = store.tree.task(taskID) else { return false }
        switch action {
        case .open:
            onOpenTask?(taskID)
            return false
        case .markDone:
            guard !task.isCompleted else { return true }
            let accepted = onMarkDone?(taskID)
                ?? store.mutateTasks { tree, now in try tree.setCompleted(taskID, true, now: now) }
            if !accepted {
                // The store is reloading after a failed write: keep the action for the next reconcile.
                queuedActions.append((action, taskID))
                return false
            }
            return true
        case .snooze:
            guard let due = task.due else { return false }
            let prefs = NotificationPreferences.load(defaults)
            let fireDate = now().addingTimeInterval(Self.snoozeInterval)
            let reminder = ReminderContent.make(id: "snooze.\(taskID.uuidString)", task: task, due: due, fireDate: fireDate,
                                                breadcrumb: store.tree.breadcrumb(for: taskID), prefs: prefs, calendar: calendar())
            do {
                try await center.add(reminder)
            } catch {
                logger.error("Snooze failed: \(String(describing: type(of: error)), privacy: .public)")
            }
            return true
        }
    }

    private func flushQueuedActions() async {
        let queued = queuedActions
        queuedActions = []
        for (action, id) in queued {
            _ = await apply(action, taskID: id)
        }
    }

    // MARK: - Permission

    /// Asks for notification permission the first time a date is set (only while undecided).
    func dueDateWasSet() async {
        guard await center.authorization() == .notDetermined else { return }
        // Requests added while the prompt was up may have been refused; schedule them now.
        if await center.requestAuthorization() {
            await reconcile()
        }
    }
}
