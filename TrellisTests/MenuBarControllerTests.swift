import AppKit
import SwiftUI
import XCTest
import TrellisDomain
@testable import Trellis

@MainActor
final class MenuBarControllerTests: XCTestCase {
    /// Waits until the item can show its popover. Having a window with a height is not enough: for a moment after
    /// the menu bar places a new item, `NSPopover.show` returns without showing anything, and nothing on the item
    /// tells that moment apart. Tests that opened then made every open in the test fail (CI flake, Dec 2026).
    private func makeController(store: TaskStore? = nil, defaults: UserDefaults = .standard) async -> MenuBarController {
        let clock = DayClock(now: { store?.currentDate() ?? Date() })
        let controller = MenuBarController(content: Text(verbatim: "Popover"), store: store, clock: clock,
                                           defaults: defaults)
        addTeardownBlock { @MainActor in controller.remove() }
        await waitUntil {
            guard (controller.button?.window?.frame.height ?? 0) > 0 else { return false }
            controller.open()
            defer { controller.close() }
            return controller.isOpen
        }
        return controller
    }

    func test_toggle_opensThenCloses() async {
        let controller = await makeController()
        XCTAssertFalse(controller.isOpen)
        controller.toggle()
        XCTAssertTrue(controller.isOpen)
        XCTAssertTrue(controller.button?.isHighlighted == true, "the menu bar item looks pressed while open")
        controller.toggle()
        XCTAssertFalse(controller.isOpen)
        XCTAssertFalse(controller.button?.isHighlighted == true)
    }

    func test_iconClick_opensThenCloses() async {
        let controller = await makeController()
        controller.button?.performClick(nil)
        XCTAssertTrue(controller.isOpen)
        controller.button?.performClick(nil)
        XCTAssertFalse(controller.isOpen, "a second click on the icon closes the popover")
    }

    /// Clicking the icon first takes focus from Trellis (the menu bar is drawn by the system), which closes the
    /// popover; the click reaches the icon a moment later and must not reopen it.
    func test_iconClick_thatClosedPopoverByFocusLoss_doesNotReopen() async {
        let controller = await makeController()
        controller.open()
        XCTAssertTrue(controller.isOpen)
        controller.closeForFocusLoss(mouseDownInMenuBar: true, at: 100)
        XCTAssertFalse(controller.isOpen)
        controller.iconPressed(at: 100.05)
        XCTAssertFalse(controller.isOpen, "the closing click stays closed")
        controller.iconPressed(at: 101)
        XCTAssertTrue(controller.isOpen, "the next click opens again")
    }

    func test_iconClick_afterFocusLossElsewhere_opens() async {
        let controller = await makeController()
        controller.open()
        controller.closeForFocusLoss(mouseDownInMenuBar: false, at: 100)
        controller.iconPressed(at: 100.05)
        XCTAssertTrue(controller.isOpen, "focus left for another app, so a click on the icon opens")
        controller.close()
        controller.open()
        controller.closeForFocusLoss(mouseDownInMenuBar: true, at: 200)
        controller.iconPressed(at: 201)
        XCTAssertTrue(controller.isOpen, "a later click is a new click")
    }

    /// A reminder clicked while Trellis isn't running opens the popover right after the item appears, when a show can
    /// silently fail; `open()` retries until it takes.
    func test_open_rightAfterItemAppears_opensEventually() async {
        let controller = MenuBarController(content: Text(verbatim: "Popover"), store: nil, clock: DayClock(), defaults: .standard)
        addTeardownBlock { @MainActor in controller.remove() }
        await waitUntil { (controller.button?.window?.frame.height ?? 0) > 0 }
        controller.open()
        await waitUntil { controller.isOpen }
        XCTAssertFalse(controller.isOpenPending)
        controller.close()
        XCTAssertFalse(controller.isOpen)
    }

    func test_close_cancelsPendingOpen() async {
        let controller = await makeController()
        controller.open()
        controller.close()
        XCTAssertFalse(controller.isOpenPending)
        try? await Task.sleep(for: .milliseconds(150))
        XCTAssertFalse(controller.isOpen, "a cancelled retry doesn't open the popover later")
    }

    func test_open_whenAlreadyOpen_staysOpen() async {
        let controller = await makeController()
        controller.open()
        controller.open()
        XCTAssertTrue(controller.isOpen)
        controller.close()
        XCTAssertFalse(controller.isOpen)
    }

    func test_label_isIconOnly_withoutStore() async {
        let controller = await makeController()
        XCTAssertEqual(controller.button?.title, "")
        XCTAssertNotNil(controller.button?.image)
        XCTAssertEqual(controller.button?.accessibilityLabel(), "Trellis")
    }

    func test_label_showsCount_followsSettingAndTasks() async {
        let fixture = await StoreFixture()
        let id = await fixture.add("Due now")
        let now = fixture.store.currentDate()
        fixture.store.mutateTasks { tree, t in try tree.setDue(id, .moment(now.addingTimeInterval(-60)), now: t) }
        let controller = await makeController(store: fixture.store, defaults: fixture.defaults)
        XCTAssertEqual(controller.button?.title, "1")

        fixture.defaults.set(MenuBarCountMode.off.rawValue, forKey: SettingsKeys.menuBarCount)
        await waitUntil { controller.button?.title == "" }

        fixture.defaults.set(MenuBarCountMode.open.rawValue, forKey: SettingsKeys.menuBarCount)
        await fixture.add("Undated")
        await waitUntil { controller.button?.title == "2" }
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<200 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(condition(), file: file, line: line)
    }
}
