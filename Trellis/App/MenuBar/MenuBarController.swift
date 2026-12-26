import AppKit
import Observation
import SwiftUI

/// The menu bar item and its popover (ADR 0010). AppKit rather than `MenuBarExtra` because Trellis must open the
/// popover from code: the global shortcut (BC-KEY-2) and a reminder's "open" action.
@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private let store: TaskStore?
    private let clock: DayClock
    private let defaults: UserDefaults
    private var defaultsObserver: NSObjectProtocol?
    /// One observation at a time: a settings change re-renders without arming a second one.
    private var isTrackingLabel = false

    /// - Parameter content: the popover's root view. It lives as long as the controller, so its state (scroll
    ///   position, selection) survives closing.
    init(content: some View, store: TaskStore?, clock: DayClock, defaults: UserDefaults) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.store = store
        self.clock = clock
        self.defaults = defaults
        super.init()

        let host = NSHostingController(rootView: content.environment(\.closePopover, ClosePopoverAction { [weak self] in
            self?.close()
        }))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        // Closes on a click outside it and on Escape.
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self

        if let button = statusItem.button {
            let icon = NSImage(named: "MenuBarIcon")
            icon?.isTemplate = true
            button.image = icon
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            button.target = self
            button.action = #selector(buttonPressed)
            // On mouse-down, like other menu bar items.
            button.sendAction(on: .leftMouseDown)
            button.setAccessibilityLabel(String(localized: "Trellis"))
        }
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: defaults, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateLabel() }
        }
        updateLabel()
    }

    var isOpen: Bool { popover.isShown }

    /// The status item's button; internal for tests.
    var button: NSStatusBarButton? { statusItem.button }

    /// Retries left for an open that didn't take (see `open()`); nil when none is pending.
    private var openRetry: Task<Void, Never>?
    private static let openRetries = 20
    private static let openRetryDelay: Duration = .milliseconds(50)

    /// Shows the popover with keyboard focus. Does nothing when it is already open.
    ///
    /// For a moment after the menu bar places the item (at launch), `NSPopover.show` returns without showing
    /// anything. A reminder clicked while Trellis isn't running opens the popover in that moment, so a show that
    /// didn't take is tried again for up to a second. `close()` cancels the retries.
    func open() {
        openRetry?.cancel()
        openRetry = nil
        guard !show() else { return }
        openRetry = Task { @MainActor [weak self] in
            for _ in 0..<Self.openRetries {
                try? await Task.sleep(for: Self.openRetryDelay)
                guard let self, !Task.isCancelled else { return }
                if self.show() { break }
            }
            self?.openRetry = nil
        }
    }

    /// One attempt; true when the popover is showing.
    private func show() -> Bool {
        guard !popover.isShown else { return true }
        guard let button = statusItem.button else { return false }
        // An accessory app must be active for the popover to take typing.
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        guard popover.isShown else { return false }
        popover.contentViewController?.view.window?.makeKey()
        button.highlight(true)
        return true
    }

    /// Whether an open is still being retried. Internal for tests.
    var isOpenPending: Bool { openRetry != nil }

    func close() {
        openRetry?.cancel()
        openRetry = nil
        guard popover.isShown else { return }
        popover.close()
    }

    func toggle() {
        if popover.isShown || openRetry != nil { close() } else { open() }
    }

    @objc private func buttonPressed() {
        iconPressed(at: ProcessInfo.processInfo.systemUptime)
    }

    /// When the popover last closed because a click in the menu bar took focus from Trellis.
    private var closedByMenuBarClick: TimeInterval?
    /// The icon's action arrives within this time of the focus loss its own click caused.
    private static let sameClickWindow: TimeInterval = 0.5

    /// The icon was clicked. Internal for tests.
    func iconPressed(at time: TimeInterval) {
        if let closed = closedByMenuBarClick {
            closedByMenuBarClick = nil
            if time - closed < Self.sameClickWindow { return }
        }
        toggle()
    }

    /// The menu bar is drawn by the system, so clicking the icon first takes focus from Trellis, and only then
    /// reaches the icon. Losing focus closes the popover; this notes when a click in the menu bar caused it, so
    /// that click's arrival at the icon doesn't reopen it. Internal for tests.
    func closeForFocusLoss(mouseDownInMenuBar: Bool, at time: TimeInterval) {
        closedByMenuBarClick = mouseDownInMenuBar ? time : nil
        close()
    }

    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        guard let event = NSApp.currentEvent, event.type == .appKitDefined,
              event.subtype == .applicationDeactivated else { return true }
        closeForFocusLoss(mouseDownInMenuBar: Self.isMouseDownInMenuBar, at: ProcessInfo.processInfo.systemUptime)
        return false
    }

    func popoverDidClose(_ notification: Notification) {
        statusItem.button?.highlight(false)
    }

    /// The left button is down over a menu bar, on any display.
    private static var isMouseDownInMenuBar: Bool {
        guard NSEvent.pressedMouseButtons & 1 != 0 else { return false }
        let location = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(location) }) else { return false }
        let menuBarHeight = max(screen.frame.maxY - screen.visibleFrame.maxY, NSStatusBar.system.thickness)
        return location.y >= screen.frame.maxY - menuBarHeight
    }

    /// Takes the item out of the menu bar (tests).
    func remove() {
        close()
        if let defaultsObserver { NotificationCenter.default.removeObserver(defaultsObserver) }
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    /// Re-renders the count; re-arms itself whenever the tasks, their load state or the day change.
    private func updateLabel() {
        let render = { [store, clock, defaults] in
            MenuBarLabel.countText(store: store, mode: MenuBarLabel.mode(defaults), now: clock.now,
                                   calendar: .autoupdatingCurrent)
        }
        let count: String?
        if isTrackingLabel {
            count = render()
        } else {
            isTrackingLabel = true
            count = withObservationTracking(render) { [weak self] in
                Task { @MainActor in
                    self?.isTrackingLabel = false
                    self?.updateLabel()
                }
            }
        }
        guard let button = statusItem.button else { return }
        button.title = count ?? ""
        button.setAccessibilityValue(count.map {
            String(localized: "\($0) due", comment: "VoiceOver value of the menu bar icon: number of tasks due today or overdue")
        } ?? "")
    }
}

/// Closes the popover; views use it before showing a panel or alert, which must not sit under the popover.
struct ClosePopoverAction {
    let action: @MainActor () -> Void
    @MainActor func callAsFunction() { action() }
}

private struct ClosePopoverKey: EnvironmentKey {
    static let defaultValue = ClosePopoverAction {}
}

extension EnvironmentValues {
    var closePopover: ClosePopoverAction {
        get { self[ClosePopoverKey.self] }
        set { self[ClosePopoverKey.self] = newValue }
    }
}
