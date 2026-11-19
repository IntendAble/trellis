import Foundation
import SwiftData
import TrellisDomain

/// Schema version 1. Records mirror the domain structs field for field; links are plain UUIDs
/// (no SwiftData relationships — see ADR 0003). Never change this type after release: add V2.
public enum TrellisSchemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)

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
            updatedAt = item.updatedAt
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

public typealias TaskRecord = TrellisSchemaV1.TaskRecord
public typealias CategoryRecord = TrellisSchemaV1.CategoryRecord
