import XCTest
@testable import Trellis

@MainActor
final class AppBootstrapTests: XCTestCase {
    private var directory: URL!
    private var suiteName: String!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        suiteName = "AppBootstrapTests.\(UUID().uuidString)"
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    func test_bootstrap_validTempURL_isReady() async throws {
        let url = directory.appendingPathComponent("Trellis.store")
        guard case .ready(let store) = AppBootstrap.make(storeURL: url, defaults: UserDefaults(suiteName: suiteName)!) else {
            return XCTFail("Expected ready")
        }
        await store.load()
        XCTAssertEqual(store.loadState, .ready)
    }

    func test_bootstrap_corruptStoreFile_failsAndLeavesFileUntouched() throws {
        let url = directory.appendingPathComponent("Trellis.store")
        var generator = SystemRandomNumberGenerator()
        let garbage = Data((0..<1024).map { _ in UInt8.random(in: 0...255, using: &generator) })
        try garbage.write(to: url)

        let result = AppBootstrap.make(storeURL: url, defaults: UserDefaults(suiteName: suiteName)!)

        guard case .failed(_, let reportedURL) = result else {
            return XCTFail("Expected failure for a corrupt store")
        }
        XCTAssertEqual(reportedURL, url)
        XCTAssertEqual(try Data(contentsOf: url), garbage)
    }
}
