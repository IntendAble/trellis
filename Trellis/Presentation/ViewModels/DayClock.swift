import AppKit
import Observation

/// "Now", refreshed when the day, the clock or the time zone changes, and after the Mac wakes.
/// Views that show day-relative values (the menu bar count) read `now` so they update at midnight.
@MainActor
@Observable
final class DayClock {
    private(set) var now: Date
    @ObservationIgnored private let clock: () -> Date

    init(now: @escaping () -> Date = Date.init, center: NotificationCenter = .default,
         workspaceCenter: NotificationCenter? = nil) {
        clock = now
        self.now = now()
        let names: [Notification.Name] = [.NSCalendarDayChanged, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange]
        for name in names {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
        workspaceCenter?.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func refresh() {
        now = clock()
    }
}
