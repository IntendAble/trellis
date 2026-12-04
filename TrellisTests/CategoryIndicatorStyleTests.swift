import SwiftUI
import XCTest
import TrellisDomain
@testable import Trellis

final class CategoryIndicatorStyleTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let name = "CategoryIndicatorStyleTests.\(UUID().uuidString)"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: name) }
        return UserDefaults(suiteName: name)!
    }

    func test_style_defaultsToTrailingDot() {
        XCTAssertEqual(CategoryIndicatorStyle.load(defaults()), .trailingDot)
    }

    func test_style_readsSavedAndIgnoresGarbage() {
        let store = defaults()
        store.set(CategoryIndicatorStyle.checkbox.rawValue, forKey: SettingsKeys.categoryIndicator)
        XCTAssertEqual(CategoryIndicatorStyle.load(store), .checkbox)
        store.set("sparkles", forKey: SettingsKeys.categoryIndicator)
        XCTAssertEqual(CategoryIndicatorStyle.load(store), .trailingDot)
    }

    func test_style_order_matchesSettingsPicker() {
        XCTAssertEqual(CategoryIndicatorStyle.allCases, [.trailingDot, .checkbox, .leadingBar])
    }
}
