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
            hiddenAt: t0.addingTimeInterval(2), due: .moment(t0.addingTimeInterval(7)), createdAt: t0, updatedAt: t0.addingTimeInterval(9)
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

    func test_taskRecord_roundTripsDayAndMoment() {
        let day = TaskItem(title: "A", due: .day(year: 2026, month: 12, day: 5), createdAt: t0, updatedAt: t0)
        let dayRecord = TaskRecord(day)
        XCTAssertEqual(dayRecord.dueDay, "2026-12-05")
        XCTAssertNil(dayRecord.dueAt)
        XCTAssertEqual(dayRecord.item, day)
        let moment = TaskItem(title: "B", due: .moment(t0), createdAt: t0, updatedAt: t0)
        let momentRecord = TaskRecord(moment)
        XCTAssertNil(momentRecord.dueDay)
        XCTAssertEqual(momentRecord.dueAt, t0)
        XCTAssertEqual(momentRecord.item, moment)
        momentRecord.update(from: day)
        XCTAssertEqual(momentRecord.item.due, day.due)
        XCTAssertNil(momentRecord.dueAt)
    }

    func test_taskRecord_bothSet_keepsMoment() {
        let record = TaskRecord(TaskItem(title: "A", due: .moment(t0), createdAt: t0, updatedAt: t0))
        record.dueDay = "2026-12-05"
        XCTAssertEqual(record.item.due, .moment(t0))
        XCTAssertTrue(record.hasInvalidDue)
    }

    func test_taskRecord_badDay_readsNil() {
        let record = TaskRecord(TaskItem(title: "A", createdAt: t0, updatedAt: t0))
        XCTAssertFalse(record.hasInvalidDue)
        record.dueDay = "2026-02-30"
        XCTAssertNil(record.item.due)
        XCTAssertTrue(record.hasInvalidDue)
    }
}
