import XCTest
@testable import Trellis

/// First-start walkthrough (BC-HELP-1).
@MainActor
final class WalkthroughTests: XCTestCase {
    /// Isolated defaults, removed after the test.
    private func makeDefaults() -> UserDefaults {
        let suiteName = "WalkthroughTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: suiteName) }
        return defaults
    }

    func test_walkthrough_firstLaunch_showsWelcome() {
        let defaults = makeDefaults()
        let model = WalkthroughModel(defaults: defaults)
        XCTAssertEqual(model.step, .welcome)
        XCTAssertEqual(model.position, 1)
        XCTAssertEqual(WalkthroughModel.Step.allCases.count, 5)
    }

    func test_walkthrough_nextAndBack_moveThroughSteps_stopAtTheEnds() {
        let defaults = makeDefaults()
        let model = WalkthroughModel(defaults: defaults)
        model.back()
        XCTAssertEqual(model.step, .welcome, "Back on the first step does nothing")
        model.next()
        XCTAssertEqual(model.step, .addTasks)
        model.next(); model.next(); model.next()
        XCTAssertEqual(model.step, .keepSafe)
        XCTAssertTrue(model.isLastStep)
        model.back()
        XCTAssertEqual(model.step, .find)
    }

    func test_walkthrough_doneOnLastStep_marksSeen_nextLaunchShowsNothing() {
        let defaults = makeDefaults()
        let model = WalkthroughModel(defaults: defaults)
        for _ in 1..<WalkthroughModel.Step.allCases.count { model.next() }
        model.next()
        XCTAssertNil(model.step)
        XCTAssertTrue(defaults.bool(forKey: SettingsKeys.walkthroughSeen))
        XCTAssertNil(WalkthroughModel(defaults: defaults).step)
    }

    func test_walkthrough_skip_marksSeen() {
        let defaults = makeDefaults()
        let model = WalkthroughModel(defaults: defaults)
        model.next()
        model.skip()
        XCTAssertNil(model.step)
        XCTAssertNil(WalkthroughModel(defaults: defaults).step)
    }

    func test_walkthrough_notDismissed_showsAgainNextLaunch() {
        let defaults = makeDefaults()
        let model = WalkthroughModel(defaults: defaults)
        model.next()
        XCTAssertEqual(WalkthroughModel(defaults: defaults).step, .welcome)
    }

    func test_walkthrough_restart_showsFromWelcome() {
        let defaults = makeDefaults()
        let model = WalkthroughModel(defaults: defaults)
        model.skip()
        model.restart()
        XCTAssertEqual(model.step, .welcome)
    }
}
