import AppKit
import XCTest
import TrellisDomain
@testable import Trellis

/// M9 settings: appearance, completed tasks, launch at login (BC-SET-*, BC-DONE-2).
@MainActor
final class SettingsTests: XCTestCase {
    // MARK: Appearance

    func test_appearance_mapsToNSAppearance_defaultSystem() async {
        let fixture = await StoreFixture()
        XCTAssertEqual(AppearanceMode.load(fixture.defaults), .system)
        XCTAssertNil(AppearanceMode.system.nsAppearance)
        XCTAssertEqual(AppearanceMode.light.nsAppearance?.name, .aqua)
        XCTAssertEqual(AppearanceMode.dark.nsAppearance?.name, .darkAqua)
        fixture.defaults.set("dark", forKey: SettingsKeys.appearance)
        XCTAssertEqual(AppearanceMode.load(fixture.defaults), .dark)
        fixture.defaults.set("bogus", forKey: SettingsKeys.appearance)
        XCTAssertEqual(AppearanceMode.load(fixture.defaults), .system)
    }

    // MARK: Completed tasks

    func test_completedHide_leavesCompletedOut_footerCountRevealsUntilClose() async {
        let fixture = await StoreFixture()
        let done = await fixture.add("Done")
        let open = await fixture.add("Open")
        let parent = await fixture.add("Parent done")
        let child = await fixture.add("Open child", under: parent)
        fixture.store.mutateTasks { tree, now in
            try tree.setCompleted(done, true, now: now)
            try tree.setCompleted(parent, true, now: now)
        }
        let model = fixture.makeModel()
        model.setExpanded(parent, true)
        model.setCompletedDisplay(.hide)
        XCTAssertEqual(model.rows.map(\.id), [open, parent, child])
        XCTAssertEqual(model.rows.first { $0.id == parent }?.isContextOnly, true)
        XCTAssertEqual(model.hiddenCompletedCount, 1, "Parent done stays on screen for its open child")
        model.toggleRevealCompleted()
        XCTAssertEqual(model.rows.map(\.id), [done, open, parent, child])
        model.popoverDidClose()
        XCTAssertFalse(model.revealCompleted)
        XCTAssertEqual(model.rows.map(\.id), [open, parent, child])
    }

    func test_completedShowInPlace_hasNoFooterCount() async {
        let fixture = await StoreFixture()
        let done = await fixture.add("Done")
        fixture.store.mutateTasks { tree, now in try tree.setCompleted(done, true, now: now) }
        let model = fixture.makeModel()
        XCTAssertEqual(model.completedDisplay, .showInPlace)
        XCTAssertEqual(model.hiddenCompletedCount, 0)
        XCTAssertEqual(model.rows.map(\.id), [done])
    }

    func test_completedHide_completingSelectedTaskMovesSelection() async {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let b = await fixture.add("B")
        let model = fixture.makeModel()
        model.setCompletedDisplay(.hide)
        model.select(a)
        _ = model.handle(.space, textFieldFocused: false)
        XCTAssertEqual(model.selection, b)
    }

    func test_completedHide_pinnedSectionLeavesOutCompleted() async {
        let fixture = await StoreFixture()
        let done = await fixture.add("Done")
        let open = await fixture.add("Open")
        fixture.store.mutateTasks { tree, now in
            try tree.setPinned(done, true, now: now)
            try tree.setPinned(open, true, now: now)
            try tree.setCompleted(done, true, now: now)
        }
        let model = fixture.makeModel()
        model.setCompletedDisplay(.hide)
        XCTAssertEqual(model.pinnedRows.map(\.id), [open])
        model.toggleRevealCompleted()
        XCTAssertEqual(Set(model.pinnedRows.map(\.id)), [done, open])
    }

    func test_completedHide_newTaskCompletedLeavesListAndMovesSelection() async {
        let fixture = await StoreFixture()
        let other = await fixture.add("Other")
        let model = fixture.makeModel()
        model.setCompletedDisplay(.hide)
        model.beginRootDraft()
        model.updateDraft("Buy milk")
        model.finishDraft()
        let milk = model.selection
        _ = model.handle(.space, textFieldFocused: false)
        XCTAssertFalse(model.rows.contains { $0.id == milk })
        XCTAssertEqual(model.selection, other)
        XCTAssertEqual(model.hiddenCompletedCount, 1)
    }

    func test_completedHide_completionFilterOverridesForPinned() async {
        let fixture = await StoreFixture()
        let done = await fixture.add("Done")
        fixture.store.mutateTasks { tree, now in
            try tree.setPinned(done, true, now: now)
            try tree.setCompleted(done, true, now: now)
        }
        let model = fixture.makeModel()
        model.setCompletedDisplay(.hide)
        model.setCompletionFilter(.completed)
        XCTAssertEqual(model.pinnedRows.map(\.id), [done])
    }

    func test_changingCompletedDisplay_endsReveal() async {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        model.setCompletedDisplay(.hide)
        model.toggleRevealCompleted()
        model.setCompletedDisplay(.showInPlace)
        model.setCompletedDisplay(.hide)
        XCTAssertFalse(model.revealCompleted)
    }

    func test_syncSettings_picksUpChangeMadeInSettingsWindow() async {
        let fixture = await StoreFixture()
        let done = await fixture.add("Done")
        fixture.store.mutateTasks { tree, now in try tree.setCompleted(done, true, now: now) }
        let model = fixture.makeModel()
        XCTAssertEqual(model.rows.map(\.id), [done])
        fixture.defaults.set(CompletedDisplay.hide.rawValue, forKey: SettingsKeys.completedDisplay)
        model.syncSettings()
        XCTAssertTrue(model.rows.isEmpty)
    }

    func test_completedHide_subtaskStaysWhileTopLevelTaskIsOpen() async {
        let fixture = await StoreFixture()
        let launch = await fixture.add("Launch")
        let copy = await fixture.add("Copy", under: launch)
        fixture.store.mutateTasks { tree, now in try tree.setPinned(copy, true, now: now) }
        let model = fixture.makeModel()
        model.completionLinger = .seconds(5)
        model.setCompletedDisplay(.hide)
        model.setExpanded(launch, true)
        model.select(copy)
        _ = model.handle(.space, textFieldFocused: false)
        XCTAssertEqual(model.rows.map(\.id), [launch, copy])
        XCTAssertEqual(model.selection, copy)
        XCTAssertTrue(model.lingering.isEmpty, "no pause: the row isn't leaving")
        XCTAssertEqual(model.pinnedRows.map(\.id), [copy])
        XCTAssertEqual(model.hiddenCompletedCount, 0)
    }

    func test_completedDisplay_loadsFromSettings() async {
        let fixture = await StoreFixture()
        fixture.defaults.set(CompletedDisplay.hide.rawValue, forKey: SettingsKeys.completedDisplay)
        XCTAssertEqual(fixture.makeModel().completedDisplay, .hide)
    }

    func test_aboutVersionText_showsVersionAndBuild() {
        XCTAssertEqual(AboutSettingsView.versionText(["CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "7"]),
                       "Version 0.1.0 (7)")
    }

    func test_about_translationGuideURL_pointsAtGuide() {
        XCTAssertEqual(AboutSettingsView.translationGuideURL.absoluteString,
                       "https://github.com/IntendAble/trellis/blob/main/docs/TRANSLATING.md")
    }

    // MARK: Launch at login

    func test_launchAtLogin_registersAndReflectsStatus() {
        let client = FakeLoginItem()
        let model = LaunchAtLoginModel(client: client)
        XCTAssertFalse(model.isEnabled)
        model.setEnabled(true)
        XCTAssertEqual(client.calls, ["register"])
        XCTAssertTrue(model.isEnabled)
        XCTAssertNil(model.errorMessage)
        model.setEnabled(false)
        XCTAssertEqual(client.calls, ["register", "unregister"])
        XCTAssertFalse(model.isEnabled)
    }

    func test_launchAtLogin_requiresApproval_showsHint() {
        let client = FakeLoginItem()
        client.statusAfterRegister = .requiresApproval
        let model = LaunchAtLoginModel(client: client)
        model.setEnabled(true)
        XCTAssertTrue(model.isEnabled)
        XCTAssertTrue(model.needsApproval)
    }

    func test_launchAtLogin_failure_showsErrorAndKeepsRealStatus() {
        let client = FakeLoginItem()
        client.fails = true
        let model = LaunchAtLoginModel(client: client)
        model.setEnabled(true)
        XCTAssertFalse(model.isEnabled)
        XCTAssertEqual(model.errorMessage,
                       "Couldn't turn on Open at login. Add Trellis in System Settings → General → Login Items instead.")
    }
}

final class FakeLoginItem: LoginItemClient {
    var status: LoginItemStatus = .notRegistered
    var statusAfterRegister: LoginItemStatus = .enabled
    var fails = false
    var calls: [String] = []

    func register() throws {
        calls.append("register")
        if fails { throw NSError(domain: "test", code: 1) }
        status = statusAfterRegister
    }

    func unregister() throws {
        calls.append("unregister")
        if fails { throw NSError(domain: "test", code: 1) }
        status = .notRegistered
    }

    func openSystemSettings() {
        calls.append("open")
    }
}
