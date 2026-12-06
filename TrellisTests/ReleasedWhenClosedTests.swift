import AppKit
import SwiftUI
import XCTest
@testable import Trellis

/// Settings releases its views when its window closes and rebuilds them when it reopens (memory, BC-APP-1).
@MainActor
final class ReleasedWhenClosedTests: XCTestCase {
    /// Counts how many content trees were built and freed.
    final class Probe: @unchecked Sendable {
        var built = 0
        var freed = 0
    }

    /// State owned by the content; freed only when the content's view tree is released.
    final class Token {
        let probe: Probe
        init(_ probe: Probe) { self.probe = probe; probe.built += 1 }
        deinit { probe.freed += 1 }
    }

    struct Content: View {
        @State private var token: Token
        init(probe: Probe) { _token = State(wrappedValue: Token(probe)) }
        var body: some View { Text("Settings") }
    }

    private func spin(_ seconds: TimeInterval = 0.3) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    func test_releasedWhenClosed_closingRemovesContent_reopeningRebuildsIt() {
        let probe = Probe()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ReleasedWhenClosed { Content(probe: probe) })
        window.makeKeyAndOrderFront(nil)
        spin()
        // SwiftUI may build and drop extra copies while laying out; count the live ones.
        XCTAssertEqual(probe.built - probe.freed, 1, "one live content tree while open")
        let builtWhileOpen = probe.built

        window.close()
        spin()
        XCTAssertEqual(probe.built - probe.freed, 0, "closing the window frees the content's state")

        // As Settings… and ⌘, do: bring Trellis to the front, then the window.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        spin()
        XCTAssertGreaterThan(probe.built, builtWhileOpen, "reopening builds the content again")
        XCTAssertEqual(probe.built - probe.freed, 1, "one live content tree while open")
        window.close()
    }

    /// Freed heap pages go back to macOS at once instead of staying counted against Trellis. Read by libmalloc at
    /// launch; set through LaunchServices so it applies however Trellis is opened (Finder, login item, `open`).
    func test_infoPlist_asksForSpaceEfficientMalloc() throws {
        let environment = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "LSEnvironment") as? [String: String])
        XCTAssertEqual(environment["MallocSpaceEfficient"], "1")
    }
}
