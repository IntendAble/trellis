import AppKit
import SwiftUI
import XCTest
import TrellisDomain
@testable import Trellis

/// Hosts the real popover content in an offscreen window and captures it with AppKit, so scroll views,
/// text fields and the lattice overlay render as they do in the app. PNGs go to $TMPDIR/TrellisRenders/.
@MainActor
final class WindowCaptureTests: XCTestCase {
    /// Pass `reuse` to capture an already laid-out host as is (no new layout).
    static func capture<V: View>(_ name: String, _ view: V, scheme: ColorScheme, settle: TimeInterval = 0.6, reuse: NSView? = nil) throws -> NSBitmapImageRep {
        let host: NSView
        var window: NSWindow?
        if let reuse {
            host = reuse
        } else {
            host = NSHostingView(rootView: view.environment(\.colorScheme, scheme))
            let newWindow = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: 360, height: 600),
                                     styleMask: [.borderless], backing: .buffered, defer: false)
            newWindow.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            newWindow.contentView = host
            newWindow.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(settle))
            newWindow.setContentSize(host.fittingSize)
            RunLoop.main.run(until: Date().addingTimeInterval(settle))
            window = newWindow
        }
        let rep = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(host.bounds.width * 2), pixelsHigh: Int(host.bounds.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: rep)).cgContext
        context.scaleBy(x: 2, y: 2)
        // Paint the window background, then the layer tree (SwiftUI draws text into layers).
        context.setFillColor((scheme == .dark ? NSColor(white: 0.16, alpha: 1) : NSColor(white: 0.97, alpha: 1)).cgColor)
        context.fill(CGRect(origin: .zero, size: host.bounds.size))
        // CALayer.render draws top-down; the bitmap context is bottom-up.
        context.translateBy(x: 0, y: host.bounds.height)
        context.scaleBy(x: 1, y: -1)
        try XCTUnwrap(host.layer).render(in: context)
        window?.orderOut(nil)
        let dir = RenderSnapshotTests.outputDirectory
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try png.write(to: dir.appendingPathComponent("\(name)-\(scheme == .dark ? "dark" : "light").png"))
        return rep
    }

    func test_capture_popoverAtLaunch() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let b = await fixture.add("B", under: a)
        let c = await fixture.add("Second child", under: a)
        let other = await fixture.add("Another root")
        fixture.store.mutateTasks { tree, now in
            try tree.setNotes(other, "Ask Dana about the hero image.", now: now)
            try tree.setCompleted(b, true, now: now)
            try tree.setCompleted(c, true, now: now)
        }
        let model = fixture.makeModel()
        model.setExpanded(a, true)
        model.select(b)
        for scheme in [ColorScheme.dark, .light] {
            let rep = try Self.capture("window-popover", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: scheme)
            XCTAssertGreaterThan(rep.pixelsWide, 0)
        }
    }

    func test_capture_categoriesSettings() async throws {
        let fixture = await StoreFixture()
        let model = CategoriesSettingsModel(store: fixture.store)
        model.add()
        for scheme in [ColorScheme.dark, .light] {
            let view = CategoriesSettingsView(model: model).frame(width: 360, height: 360)
            let rep = try Self.capture("window-settings-categories", view, scheme: scheme)
            XCTAssertGreaterThan(rep.pixelsWide, 0)
        }
    }

    func test_capture_notificationSettings() async throws {
        let fixture = await StoreFixture()
        let center = FakeNotificationCenter()
        center.state = .denied
        let model = NotificationSettingsModel(defaults: fixture.defaults, center: center)
        model.prefs.rules.offsets = [.atDue, .day1, nil]
        await model.refreshAuthorization()
        for scheme in [ColorScheme.dark, .light] {
            let view = NotificationSettingsView(model: model).frame(width: 460, height: 440)
            let rep = try Self.capture("window-settings-notifications", view, scheme: scheme)
            XCTAssertGreaterThan(rep.pixelsWide, 0)
        }
    }

    /// Every priority level, three categories, a long title and a completed task with a category.
    func test_capture_rowIndicators() async throws {
        let fixture = await StoreFixture()
        let catalog = fixture.store.catalog.ordered
        let work = try XCTUnwrap(catalog.first { $0.name == "Work" })
        let ideas = try XCTUnwrap(catalog.first { $0.name == "Ideas" })
        let learning = try XCTUnwrap(catalog.first { $0.name == "Learning" })
        let launch = await fixture.add("Launch website")
        let copy = await fixture.add("Write the landing page copy and get it reviewed by the whole team", under: launch)
        let photos = await fixture.add("Pick photos", under: launch)
        let low = await fixture.add("Read a book")
        let medium = await fixture.add("Plan weekend")
        let none = await fixture.add("Water plants")
        fixture.store.mutateTasks { tree, now in
            try tree.setPriority(launch, .urgent, now: now)
            try tree.setCategory(launch, work.id, now: now)
            try tree.setPriority(copy, .high, now: now)
            try tree.setCategory(copy, ideas.id, now: now)
            try tree.setCategory(photos, work.id, now: now)
            try tree.setCompleted(photos, true, now: now)
            try tree.setPriority(low, .low, now: now)
            try tree.setCategory(low, learning.id, now: now)
            try tree.setPriority(medium, .medium, now: now)
            _ = none
        }
        let model = fixture.makeModel()
        model.setExpanded(launch, true)
        for scheme in [ColorScheme.dark, .light] {
            let rep = try Self.capture("window-indicators", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: scheme)
            XCTAssertGreaterThan(rep.pixelsWide, 0)
        }
        for style in [CategoryIndicatorStyle.checkbox, .leadingBar] {
            fixture.defaults.set(style.rawValue, forKey: SettingsKeys.categoryIndicator)
            let rep = try Self.capture("window-indicators-\(style.rawValue)",
                                       MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: .light)
            XCTAssertGreaterThan(rep.pixelsWide, 0)
        }
    }

    func test_capture_dueLabels() async throws {
        let fixture = await StoreFixture()
        let now = fixture.store.currentDate()
        let cal = Calendar.autoupdatingCurrent
        let launch = await fixture.add("Launch website")
        let copy = await fixture.add("Write copy", under: launch)
        let photos = await fixture.add("Pick photos", under: launch)
        let rent = await fixture.add("Pay rent")
        let call = await fixture.add("Call the bank")
        let trip = await fixture.add("Book train tickets")
        func day(_ offset: Int) -> DueDate {
            let parts = cal.dateComponents([.year, .month, .day], from: cal.date(byAdding: .day, value: offset, to: now)!)
            return .day(year: parts.year!, month: parts.month!, day: parts.day!)
        }
        fixture.store.mutateTasks { tree, t in
            try tree.setDue(launch, .moment(now.addingTimeInterval(3 * 86_400)), now: t)
            try tree.setDue(copy, day(1), now: t)
            try tree.setDue(rent, day(-2), now: t)
            try tree.setDue(call, .moment(now.addingTimeInterval(3_600)), now: t)
            try tree.setDue(trip, day(40), now: t)
            try tree.setCompleted(trip, true, now: t)
            _ = photos
        }
        let model = fixture.makeModel()
        model.setExpanded(launch, true)
        model.select(photos)
        for scheme in [ColorScheme.dark, .light] {
            let rep = try Self.capture("window-due", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: scheme)
            XCTAssertGreaterThan(rep.pixelsWide, 0)
        }
    }
}

extension WindowCaptureTests {
    /// Launch order in the app: popover content exists before the store has loaded.
    func test_capture_popoverLoadingAfterShown() async throws {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var tree = TaskTree(tasks: [])
        let a = try tree.create(title: "A", parentID: nil, now: t0).id
        let b = try tree.create(title: "B", parentID: a, now: t0).id
        let c = try tree.create(title: "jknjk", parentID: a, now: t0).id
        try tree.setCompleted(b, true, now: t0)
        try tree.setCompleted(c, true, now: t0)
        let repository = InMemoryRepository(tasks: tree.allTasks)
        let suite = "WindowCapture.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        ExpansionStore(defaults: defaults).save([a])
        let store = TaskStore(tasks: repository, categories: repository, defaults: defaults, now: { t0 })
        let model = TaskListModel(store: store, expansion: ExpansionStore(defaults: defaults))

        let host = NSHostingView(rootView: MenuBarContent(bootstrap: .ready(store), listModel: model)
            .environment(\.colorScheme, .dark))
        let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: 360, height: 200),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        window.orderFrontRegardless()
        try await Task.sleep(for: .seconds(0.3))
        await store.load()
        try await Task.sleep(for: .seconds(0.6))
        window.setContentSize(host.fittingSize)
        try await Task.sleep(for: .seconds(0.6))
        window.orderOut(nil)
        _ = try Self.capture("window-launch", MenuBarContent(bootstrap: .ready(store), listModel: model), scheme: .dark, settle: 0.01, reuse: host)
    }
}

extension WindowCaptureTests {
    /// Pinned section over the list, the footer's Hidden count, the hidden area, and the details bar.
    func test_capture_pinnedAndHidden() async throws {
        let fixture = await StoreFixture()
        let work = await fixture.add("Work")
        let launch = await fixture.add("Launch website", under: work)
        let invoice = await fixture.add("Send invoice", under: launch)
        let passport = await fixture.add("Renew passport")
        let old = await fixture.add("Old ideas")
        let gifts = await fixture.add("Gift list", under: passport)
        fixture.store.mutateTasks { tree, now in
            try tree.setPinned(passport, true, now: now)
            try tree.setPinned(invoice, true, now: now)
            try tree.setPriority(invoice, .high, now: now)
            try tree.setDue(invoice, .moment(now.addingTimeInterval(3_600)), now: now)
        }
        let model = fixture.makeModel()
        model.setExpanded(work, true)
        model.hide(old)
        model.hide(gifts)
        for scheme in [ColorScheme.dark, .light] {
            _ = try Self.capture("window-pinned", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: scheme)
        }
        model.select(launch)
        model.toggleNotesEditor(launch)
        _ = try Self.capture("window-details", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: .light)
        model.closeNotesEditor()
        model.showHidden()
        for scheme in [ColorScheme.dark, .light] {
            _ = try Self.capture("window-hidden", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: scheme)
        }
        model.restore(old)
        model.restore(gifts)
        _ = try Self.capture("window-hidden-empty", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: .light)
    }
}

extension WindowCaptureTests {
    /// Search field, filter chips and menu, the due chip, filtered list with context rows, search results,
    /// the empty filter result and the rearrange hint.
    func test_capture_searchAndFilters() async throws {
        let fixture = await StoreFixture()
        let catalog = fixture.store.catalog.ordered
        let work = try XCTUnwrap(catalog.first { $0.name == "Work" })
        let now = fixture.store.currentDate()
        let launch = await fixture.add("Launch website")
        let copy = await fixture.add("Write the landing page copy", under: launch)
        let invoice = await fixture.add("Send invoice", under: launch)
        let rent = await fixture.add("Pay rent")
        await fixture.add("Plan weekend")
        fixture.store.mutateTasks { tree, t in
            try tree.setCategory(copy, work.id, now: t)
            try tree.setCategory(invoice, work.id, now: t)
            try tree.setNotes(rent, "Invoice from the landlord", now: t)
            try tree.setDue(rent, .moment(now.addingTimeInterval(-3_600)), now: t)
            try tree.setDue(invoice, .moment(now.addingTimeInterval(3_600)), now: t)
        }
        let model = fixture.makeModel()
        model.setExpanded(launch, true)
        for scheme in [ColorScheme.dark, .light] {
            _ = try Self.capture("window-filters-none", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: scheme)
        }
        model.setCategoryFilter(.category(work.id))
        _ = try Self.capture("window-filters-work", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: .light)
        model.setMinimumPriority(.urgent)
        _ = try Self.capture("window-filters-empty", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: .light)
        model.clearFilters()
        model.setSort(.alphabetical)
        model.select(rent)
        _ = model.handle(.tab, textFieldFocused: false)
        _ = try Self.capture("window-filters-hint", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: .light)
        model.setSort(.custom)
        model.updateSearch("invoice")
        model.moveSearchHighlight(by: 1)
        for scheme in [ColorScheme.dark, .light] {
            _ = try Self.capture("window-search", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: scheme)
        }
        model.updateSearch("zebra")
        _ = try Self.capture("window-search-none", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: .light)
    }
}

extension WindowCaptureTests {
    /// Settings → General, Shortcuts and About, and the popover in Hide mode with "N completed".
    func test_capture_settingsM9() async throws {
        let fixture = await StoreFixture()
        let login = FakeLoginItem()
        login.status = .requiresApproval
        for scheme in [ColorScheme.dark, .light] {
            _ = try Self.capture("window-settings-general",
                                 GeneralSettingsView(defaults: fixture.defaults, loginItem: login).frame(width: 480, height: 480),
                                 scheme: scheme)
        }
        _ = try Self.capture("window-settings-shortcuts", ShortcutsSettingsView().frame(width: 480, height: 480), scheme: .light)
        _ = try Self.capture("window-settings-about", AboutSettingsView().frame(width: 480, height: 480), scheme: .dark)

        let done = await fixture.add("Book flights")
        let parent = await fixture.add("Plan trip")
        await fixture.add("Pack", under: parent)
        await fixture.add("Water plants")
        fixture.store.mutateTasks { tree, now in
            try tree.setCompleted(done, true, now: now)
            try tree.setCompleted(parent, true, now: now)
        }
        fixture.defaults.set(CompletedDisplay.hide.rawValue, forKey: SettingsKeys.completedDisplay)
        let model = fixture.makeModel()
        model.setExpanded(parent, true)
        _ = try Self.capture("window-completed-hide", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: .light)
    }
}

extension WindowCaptureTests {
    /// Settings → Data.
    func test_capture_dataSettings() async throws {
        let fixture = await StoreFixture()
        let model = DataTransferModel(store: fixture.store, dialogs: FakeFileDialogs(),
                                      backupsDirectory: FileManager.default.temporaryDirectory, appVersion: "0.2.0")
        for scheme in [ColorScheme.dark, .light] {
            _ = try Self.capture("window-settings-data", DataSettingsView(model: model).frame(width: 480, height: 480), scheme: scheme)
        }
    }
}

extension WindowCaptureTests {
    /// A four-level branch, fully expanded, before and after its deepest tasks are completed.
    func test_capture_nestedFourLevels() async throws {
        let fixture = await StoreFixture()
        let catalog = fixture.store.catalog.ordered
        let work = try XCTUnwrap(catalog.first { $0.name == "Work" })
        let launch = await fixture.add("Launch website")
        let design = await fixture.add("Design", under: launch)
        let home = await fixture.add("Home page", under: design)
        let hero = await fixture.add("Pick hero image", under: home)
        let headline = await fixture.add("Write headline", under: home)
        await fixture.add("Pricing page", under: design)
        await fixture.add("Write copy", under: launch)
        await fixture.add("Renew passport")
        fixture.store.mutateTasks { tree, now in
            try tree.setCategory(launch, work.id, now: now)
            try tree.setPriority(launch, .high, now: now)
        }
        let model = fixture.makeModel()
        for id in [launch, design, home] {
            model.setExpanded(id, true)
        }
        for (step, completed) in [nil, hero, headline].enumerated() {
            if let completed {
                fixture.store.mutateTasks { tree, now in try tree.setCompleted(completed, true, now: now) }
            }
            for scheme in [ColorScheme.dark, .light] {
                let rep = try Self.capture("window-nested-\(step)", MenuBarContent(bootstrap: .ready(fixture.store), listModel: model), scheme: scheme)
                XCTAssertGreaterThan(rep.pixelsWide, 0)
            }
        }
    }
}
