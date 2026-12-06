import AppKit
import SwiftUI

/// Shows its content only while its window is open. SwiftUI keeps a closed window's views (and the images, fonts and
/// caches they pulled in) alive; closing the window here releases them, and reopening builds them again.
/// Used for the Settings window, which is opened rarely but costs several MB.
struct ReleasedWhenClosed<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var isOpen = true

    var body: some View {
        ZStack {
            // A placeholder keeps the observer below in the window while the content is gone.
            if isOpen { content() } else { Color.clear }
        }
        .background(WindowLifecycle(
            onOpen: { isOpen = true },
            onClose: { isOpen = false }
        ))
    }
}

/// Reports when the hosting window closes and when it comes back on screen.
private struct WindowLifecycle: NSViewRepresentable {
    let onOpen: () -> Void
    let onClose: () -> Void

    func makeNSView(context: Context) -> ObserverView { ObserverView() }

    func updateNSView(_ view: ObserverView, context: Context) {
        view.onOpen = onOpen
        view.onClose = onClose
    }

    final class ObserverView: NSView {
        var onOpen: () -> Void = {}
        var onClose: () -> Void = {}
        // Touched only on the main thread and in deinit, when nothing else can reach the view.
        nonisolated(unsafe) private var tokens: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            tokens.forEach(NotificationCenter.default.removeObserver)
            tokens = []
            guard let window else { return }
            let center = NotificationCenter.default
            tokens.append(center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) {
                [weak self] _ in MainActor.assumeIsolated { self?.onClose() }
            })
            // Reopening: the window becomes key (Settings… and ⌘, bring it to the front) or, if Trellis isn't active,
            // at least visible again.
            tokens.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) {
                [weak self] _ in MainActor.assumeIsolated { self?.onOpen() }
            })
            tokens.append(center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window,
                                             queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    if self?.window?.occlusionState.contains(.visible) == true { self?.onOpen() }
                }
            })
        }

        deinit {
            tokens.forEach(NotificationCenter.default.removeObserver)
        }
    }
}
