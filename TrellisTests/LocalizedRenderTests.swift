import AppKit
import SwiftUI
import XCTest
import TrellisDomain
@testable import Trellis

/// The popover and Settings in the language the test run uses, for checking by eye that translated text fits
/// (BC-I18N-1). Run with `-testLanguage de` (or `ja`); writes `localized-*-‹lang›-light.png` to $TMPDIR/TrellisRenders/.
/// In the normal English run it still renders, so the views are exercised.
@MainActor
final class LocalizedRenderTests: XCTestCase {
    private var language: String { Bundle.main.preferredLocalizations.first ?? "en" }

    private func capture<V: View>(_ name: String, _ view: V) throws {
        let rep = try WindowCaptureTests.capture("localized-\(name)-\(language)", view, scheme: .light)
        XCTAssertGreaterThan(rep.pixelsWide, 0)
    }

    func test_render_popoverWithFiltersDueAndDeleteBar() async throws {
        let fixture = await StoreFixture()
        let catalog = fixture.store.catalog.ordered
        let now = fixture.store.currentDate()
        let launch = await fixture.add("Launch website")
        let copy = await fixture.add("Write the landing page copy", under: launch)
        let rent = await fixture.add("Pay rent")
        let trip = await fixture.add("Plan trip")
        await fixture.add("Pack", under: trip)
        await fixture.add("Book hotel", under: trip)
        fixture.store.mutateTasks { tree, t in
            try tree.setCategory(launch, catalog[1].id, now: t)
            try tree.setPriority(launch, .urgent, now: t)
            try tree.setDue(copy, .moment(now.addingTimeInterval(26 * 3_600)), now: t)
            try tree.setDue(rent, .moment(now.addingTimeInterval(-3_600)), now: t)
            try tree.setPinned(rent, true, now: t)
        }
        let model = fixture.makeModel()
        model.setExpanded(launch, true)
        model.select(copy)
        try capture("popover", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model))
        model.requestDelete(trip)
        try capture("popover-delete", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model))
    }

    func test_render_walkthroughCards() async throws {
        let fixture = await StoreFixture()
        await fixture.add("Buy milk")
        let walkthrough = WalkthroughModel(defaults: fixture.defaults)
        for index in WalkthroughModel.Step.allCases.indices {
            try capture("walkthrough-\(index)", MenuBarContent(bootstrap: .ready(fixture.store), listModel: fixture.makeModel(),
                                                                walkthrough: walkthrough))
            walkthrough.next()
        }
    }

    func test_render_settings() async throws {
        let fixture = await StoreFixture()
        try capture("settings-general", GeneralSettingsView(defaults: fixture.defaults, loginItem: FakeLoginItem())
            .frame(width: 480, height: 480))
        try capture("settings-shortcuts", ShortcutsSettingsView().frame(width: 480, height: 560))
        try capture("settings-about", AboutSettingsView().frame(width: 480, height: 400))
        try capture("settings-notifications", NotificationSettingsView(
            model: NotificationSettingsModel(defaults: fixture.defaults, center: FakeNotificationCenter()))
            .frame(width: 480, height: 480))
        let data = DataTransferModel(store: fixture.store, dialogs: FakeFileDialogs(),
                                     backupsDirectory: FileManager.default.temporaryDirectory, appVersion: "0.2.0")
        try capture("settings-data", DataSettingsView(model: data).frame(width: 480, height: 480))
        try capture("settings-categories", CategoriesSettingsView(model: CategoriesSettingsModel(store: fixture.store))
            .frame(width: 480, height: 400))
    }
}
