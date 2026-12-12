import AppKit

/// Opens the menu bar popover from code. `MenuBarExtra` has no API for this, so it clicks the status item's
/// button, found in the app's status bar window. If the button can't be found, nothing happens and the task
/// is shown (selected) the next time the user opens the popover.
@MainActor
enum StatusItemOpener {
    static func open() {
        guard !isPopoverOpen else { return }
        clickStatusItem()
    }

    /// The global shortcut (BC-KEY-2): opens the popover with keyboard focus, or closes it when it's open.
    static func toggle() {
        if !isPopoverOpen { NSApp.activate(ignoringOtherApps: true) }
        clickStatusItem()
    }

    private static var isPopoverOpen: Bool {
        NSApp.windows.contains { $0.isVisible && $0.className.contains("MenuBarExtra") }
    }

    private static func clickStatusItem() {
        for window in NSApp.windows where window.className.contains("StatusBarWindow") {
            if let button = statusButton(in: window.contentView) {
                button.performClick(nil)
                return
            }
        }
    }

    private static func statusButton(in view: NSView?) -> NSStatusBarButton? {
        guard let view else { return nil }
        if let button = view as? NSStatusBarButton { return button }
        for subview in view.subviews {
            if let button = statusButton(in: subview) { return button }
        }
        return nil
    }
}
