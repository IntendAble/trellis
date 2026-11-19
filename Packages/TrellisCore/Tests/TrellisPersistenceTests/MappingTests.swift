import XCTest
import TrellisDomain
@testable import TrellisPersistence

final class MappingTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func test_taskRecord_roundTripsEveryField() {
        let item = TaskItem(
            id: UUID(), parentID: UUID(), title: "Title", notes: "Notes",
            isCompleted: true, completedAt: t0.addingTimeInterval(5), priority: .high,
            categoryID: UUID(), sortIndex: 3, pinnedAt: t0.addingTimeInterval(1),
            hiddenAt: t0.addingTimeInterval(2), createdAt: t0, updatedAt: t0.addingTimeInterval(9)
        )
        XCTAssertEqual(TaskRecord(item).item, item)
        let record = TaskRecord(TaskItem(id: item.id, title: "Old", createdAt: t0, updatedAt: t0))
        record.update(from: item)
        XCTAssertEqual(record.item, item)
    }

    func test_categoryRecord_roundTripsEveryField() {
        let category = Category(id: UUID(), name: "Work", symbolName: "briefcase", color: .indigo,
                                sortIndex: 2, createdAt: t0, updatedAt: t0.addingTimeInterval(3))
        XCTAssertEqual(CategoryRecord(category).category, category)
        let record = CategoryRecord(Category(id: category.id, name: "X", symbolName: "x", color: .red, createdAt: t0, updatedAt: t0))
        record.update(from: category)
        XCTAssertEqual(record.category, category)
    }

    func test_unknownRawValues_mapToDefaults() {
        let task = TaskRecord(TaskItem(title: "A", priority: .urgent, createdAt: t0, updatedAt: t0))
        task.priorityRaw = 99
        XCTAssertEqual(task.item.priority, TaskPriority.none)
        let category = CategoryRecord(Category(name: "A", symbolName: "a", color: .red, createdAt: t0, updatedAt: t0))
        category.colorRaw = "chartreuse"
        XCTAssertEqual(category.category.color, .gray)
    }
}
