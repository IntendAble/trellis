import Foundation
import SwiftData
import TrellisDomain

/// Schema version 2: V1 plus the task due date (`dueDay` for a calendar day, `dueAt` for an instant;
/// at most one is set). Reached from V1 by a lightweight stage. Never change after release: add V3.
public enum TrellisSchemaV2: VersionedSchema {
    public static let versionIdentifier = Schema.Version(2, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [TaskRecord.self, CategoryRecord.self]
    }

    @Model
    public final class TaskRecord {
        @Attribute(.unique) public var id: UUID
        public var parentID: UUID?
        public var title: String
        public var notes: String
        public var isCompleted: Bool
        public var completedAt: Date?
        public var priorityRaw: Int
        public var categoryID: UUID?
        public var sortIndex: Int
        public var pinnedAt: Date?
        public var hiddenAt: Date?
        /// `"yyyy-MM-dd"` for a date-only due date.
        public var dueDay: String?
        /// The instant for a due date with a time.
        public var dueAt: Date?
        public var createdAt: Date
        public var updatedAt: Date

        public init(_ item: TaskItem) {
            id = item.id
            parentID = item.parentID
            title = item.title
            notes = item.notes
            isCompleted = item.isCompleted
            completedAt = item.completedAt
            priorityRaw = item.priority.rawValue
            categoryID = item.categoryID
            sortIndex = item.sortIndex
            pinnedAt = item.pinnedAt
            hiddenAt = item.hiddenAt
            (dueDay, dueAt) = Self.storage(for: item.due)
            createdAt = item.createdAt
            updatedAt = item.updatedAt
        }

        public func update(from item: TaskItem) {
            parentID = item.parentID
            title = item.title
            notes = item.notes
            isCompleted = item.isCompleted
            completedAt = item.completedAt
            priorityRaw = item.priority.rawValue
            categoryID = item.categoryID
            sortIndex = item.sortIndex
            pinnedAt = item.pinnedAt
            hiddenAt = item.hiddenAt
            (dueDay, dueAt) = Self.storage(for: item.due)
            updatedAt = item.updatedAt
        }

        /// Repair on read: `dueAt` wins when both are set; an unparsable `dueDay` reads as no date.
        public var due: DueDate? {
            if let dueAt { return .moment(dueAt) }
            return dueDay.flatMap(DueDate.day(fromString:))
        }

        /// True when the stored due fields needed repair on read (both set, or an unparsable day).
        public var hasInvalidDue: Bool {
            guard let dueDay else { return false }
            return dueAt != nil || DueDate.day(fromString: dueDay) == nil
        }

        /// Rewrites the due fields from what they read as (`due`), so a repair made on read is stored.
        public func repairDue() {
            (dueDay, dueAt) = Self.storage(for: due)
        }

        private static func storage(for due: DueDate?) -> (String?, Date?) {
            switch due {
            case .none: return (nil, nil)
            case .day?: return (due?.dayString, nil)
            case .moment(let date)?: return (nil, date)
            }
        }

        public var item: TaskItem {
            TaskItem(
                id: id,
                parentID: parentID,
                title: title,
                notes: notes,
                isCompleted: isCompleted,
                completedAt: completedAt,
                priority: TaskPriority(rawValue: priorityRaw) ?? .none,
                categoryID: categoryID,
                sortIndex: sortIndex,
                pinnedAt: pinnedAt,
                hiddenAt: hiddenAt,
                due: due,
                createdAt: createdAt,
                updatedAt: updatedAt
            )
        }
    }

    @Model
    public final class CategoryRecord {
        @Attribute(.unique) public var id: UUID
        public var name: String
        public var symbolName: String
        public var colorRaw: String
        public var sortIndex: Int
        public var createdAt: Date
        public var updatedAt: Date

        public init(_ category: TrellisDomain.Category) {
            id = category.id
            name = category.name
            symbolName = category.symbolName
            colorRaw = category.color.rawValue
            sortIndex = category.sortIndex
            createdAt = category.createdAt
            updatedAt = category.updatedAt
        }

        public func update(from category: TrellisDomain.Category) {
            name = category.name
            symbolName = category.symbolName
            colorRaw = category.color.rawValue
            sortIndex = category.sortIndex
            updatedAt = category.updatedAt
        }

        public var category: TrellisDomain.Category {
            TrellisDomain.Category(
                id: id,
                name: name,
                symbolName: symbolName,
                color: CategoryColor(rawValue: colorRaw) ?? .gray,
                sortIndex: sortIndex,
                createdAt: createdAt,
                updatedAt: updatedAt
            )
        }
    }
}


public typealias TaskRecord = TrellisSchemaV2.TaskRecord
public typealias CategoryRecord = TrellisSchemaV2.CategoryRecord
