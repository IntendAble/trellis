import SwiftData
import XCTest
@testable import TrellisPersistence

final class PersistenceStackTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func test_makeContainer_inMemory_succeeds() throws {
        let container = try PersistenceStack.makeContainer(storeURL: nil)
        XCTAssertEqual(container.schema.entities.count, 2)
    }

    func test_makeContainer_onDiskTempURL_createsStore() throws {
        let url = directory.appendingPathComponent("Nested/Trellis.store")
        let container = try PersistenceStack.makeContainer(storeURL: url)
        let context = ModelContext(container)
        try context.save()
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    func test_defaultStoreURL_isApplicationSupportTrellis() {
        let url = PersistenceStack.defaultStoreURL
        XCTAssertTrue(url.path.hasSuffix("Application Support/Trellis/Trellis.store"), url.path)
    }
}
