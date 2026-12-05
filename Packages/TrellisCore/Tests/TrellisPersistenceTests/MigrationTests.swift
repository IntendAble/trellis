import SwiftData
import XCTest
import TrellisDomain
@testable import TrellisPersistence

final class MigrationTests: XCTestCase {
    private var directory: URL!
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func test_v1Store_opensAsV2_keepingAllFields() async throws {
        let url = directory.appendingPathComponent("Trellis.store")
        let category = Category(id: UUID(), name: "Work", symbolName: "briefcase", color: .indigo,
                                sortIndex: 1, createdAt: t0, updatedAt: t0)
        let parent = TaskItem(id: UUID(), title: "Parent", notes: "Some notes", priority: .high,
                              categoryID: category.id, sortIndex: 0, pinnedAt: t0, createdAt: t0, updatedAt: t0)
        let child = TaskItem(id: UUID(), parentID: parent.id, title: "Child", isCompleted: true,
                             completedAt: t0.addingTimeInterval(5), sortIndex: 0, hiddenAt: t0.addingTimeInterval(3),
                             createdAt: t0, updatedAt: t0.addingTimeInterval(9))

        do {
            let v1 = Schema(versionedSchema: TrellisSchemaV1.self)
            let container = try ModelContainer(for: v1, configurations: [ModelConfiguration(schema: v1, url: url)])
            let context = ModelContext(container)
            context.insert(TrellisSchemaV1.TaskRecord(parent))
            context.insert(TrellisSchemaV1.TaskRecord(child))
            context.insert(TrellisSchemaV1.CategoryRecord(category))
            try context.save()
        }

        let container = try PersistenceStack.makeContainer(storeURL: url)
        let store = SwiftDataStore(modelContainer: container)
        let tasks = try await store.fetchTasks().sorted { $0.title > $1.title }
        XCTAssertEqual(tasks, [parent, child])
        XCTAssertTrue(tasks.allSatisfy { $0.due == nil })
        let categories = try await store.fetchCategories()
        XCTAssertEqual(categories, [category])
    }
}
