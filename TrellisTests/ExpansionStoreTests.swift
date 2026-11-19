import XCTest
@testable import Trellis

final class ExpansionStoreTests: XCTestCase {
    func test_expansionStore_roundTripsAndIgnoresGarbage() throws {
        let suite = "ExpansionStoreTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ExpansionStore(defaults: defaults)
        let a = UUID(), b = UUID()
        store.save([a, b])
        XCTAssertEqual(store.load(), [a, b])
        defaults.set(["not-a-uuid", a.uuidString], forKey: SettingsKeys.expandedTaskIDs)
        XCTAssertEqual(store.load(), [a])
    }
}
