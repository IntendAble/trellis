import Foundation

/// Everything in a Trellis backup: all tasks and categories, and (from 0.2) the app's settings.
public struct BackupDocument: Equatable, Sendable {
    public var appVersion: String
    public var exportedAt: Date
    public var tasks: [TaskItem]
    public var categories: [Category]
    /// Settings by key; nil in backups made without them. The app decides which keys it writes and accepts.
    public var settings: [String: BackupSettingValue]?

    public init(appVersion: String, exportedAt: Date, tasks: [TaskItem], categories: [Category],
                settings: [String: BackupSettingValue]? = nil) {
        self.appVersion = appVersion
        self.exportedAt = exportedAt
        self.tasks = tasks
        self.categories = categories
        self.settings = settings
    }
}

/// One setting value in a backup: a JSON boolean, integer, string or list of integers.
public enum BackupSettingValue: Equatable, Sendable, Codable {
    case bool(Bool)
    case int(Int)
    case string(String)
    case ints([Int])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else {
            self = .ints(try container.decode([Int].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .ints(let value): try container.encode(value)
        }
    }
}

public enum BackupError: Error, Equatable, Sendable {
    /// Not a Trellis backup, damaged, or inconsistent (for example duplicate ids).
    case unreadable
    /// Made by a newer Trellis with a format this version doesn't know.
    case newerVersion
}

/// A backup ready to become the store's contents: the tasks after the normal repair rules (BC-STORE-4).
public struct BackupContents: Sendable {
    public let tree: TaskTree
    public let catalog: CategoryCatalog
    public let repair: RepairReport
}

/// Reads and writes the backup file (`app.trellis.backup`, format version 1, UTF-8 JSON).
public enum BackupCodec {
    public static let format = "app.trellis.backup"
    public static let formatVersion = 1

    public static func encode(_ document: BackupDocument) throws -> Data {
        let file = BackupFile(
            format: format,
            formatVersion: formatVersion,
            appVersion: document.appVersion,
            exportedAt: document.exportedAt,
            categories: document.categories.map(CategoryDTO.init),
            tasks: document.tasks.map(TaskDTO.init),
            settings: document.settings.map { $0.mapValues(LossySetting.init) }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(ISO8601.string(from: date))
        }
        return try encoder.encode(file)
    }

    public static func decode(_ data: Data, fallbacks: BackupFallbacks = .english) throws -> BackupDocument {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = ISO8601.date(from: text) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not an ISO 8601 date")
            }
            return date
        }
        // Check the header first, so a newer format is reported as such even if the rest has changed shape.
        guard let header = try? decoder.decode(BackupHeader.self, from: data), header.format == format else {
            throw BackupError.unreadable
        }
        guard header.formatVersion <= formatVersion else { throw BackupError.newerVersion }
        guard let file = try? decoder.decode(BackupFile.self, from: data) else { throw BackupError.unreadable }
        var tasks = try file.tasks.map { try $0.item() }
        let decodedCategories = try file.categories.map { try $0.category() }
        guard Set(tasks.map(\.id)).count == tasks.count,
              Set(decodedCategories.map(\.id)).count == decodedCategories.count else {
            throw BackupError.unreadable
        }
        // The file may be hand-edited: apply the app's own name rules. Titles and names are normalized (an empty
        // one gets a placeholder, never dropped); categories whose names clash are merged into the first one.
        var categories: [Category] = []
        var categoryMap: [UUID: UUID] = [:]
        for var category in decodedCategories.sorted(by: { $0.sortIndex < $1.sortIndex }) {
            category.name = TitleNormalizer.normalize(category.name) ?? fallbacks.category
            if let first = categories.first(where: { BackupMerge.sameName($0.name, category.name) }) {
                categoryMap[category.id] = first.id
            } else {
                categories.append(category)
                categoryMap[category.id] = category.id
            }
        }
        for index in tasks.indices {
            tasks[index].title = TitleNormalizer.normalize(tasks[index].title) ?? fallbacks.untitledTask
            if let categoryID = tasks[index].categoryID, let mapped = categoryMap[categoryID] {
                tasks[index].categoryID = mapped
            }
        }
        // Settings of a shape this version doesn't know are left out, not an error.
        let settings = file.settings.map { $0.compactMapValues(\.value) }
        return BackupDocument(appVersion: file.appVersion, exportedAt: file.exportedAt, tasks: tasks, categories: categories,
                              settings: settings)
    }

    /// The backup as a tree and catalog, repaired like data read at launch (no record is dropped).
    public static func contents(of document: BackupDocument) -> BackupContents {
        let catalog = CategoryCatalog(categories: document.categories)
        let repaired = TaskTree.repaired(document.tasks, validCategoryIDs: Set(catalog.ordered.map(\.id)))
        return BackupContents(tree: repaired.tree, catalog: catalog, repair: repaired.report)
    }
}

/// "Add to my tasks": the backup's tasks and categories added next to the current ones.
public enum BackupMerge {
    /// Imported tasks and categories get new ids (they never collide with current ones). An imported category whose
    /// name matches a current one, ignoring case, is merged into it; others are added after the current ones.
    /// Imported root tasks follow the current roots; hierarchy, completion, priority, notes, dates, pin and hide
    /// state are kept.
    public static func adding(_ document: BackupDocument, to tree: TaskTree, catalog: CategoryCatalog, now: Date)
        -> (tree: TaskTree, catalog: CategoryCatalog) {
        var categories = catalog.ordered
        var categoryMap: [UUID: UUID] = [:]
        for imported in document.categories.sorted(by: { $0.sortIndex < $1.sortIndex }) {
            if let existing = categories.first(where: { sameName($0.name, imported.name) }) {
                categoryMap[imported.id] = existing.id
            } else {
                let added = Category(name: imported.name, symbolName: imported.symbolName, color: imported.color,
                                     sortIndex: categories.count, createdAt: imported.createdAt, updatedAt: now)
                categories.append(added)
                categoryMap[imported.id] = added.id
            }
        }

        let importedIDs = Set(document.tasks.map(\.id))
        var taskMap: [UUID: UUID] = [:]
        for task in document.tasks { taskMap[task.id] = UUID() }
        // Imported roots follow the current roots in their backup order, then tasks whose parent isn't in the backup
        // (like the repair rule for missing parents). Ranks, not arithmetic on file values, so any sortIndex is safe.
        let order: (TaskItem, TaskItem) -> Bool = {
            ($0.sortIndex, $0.createdAt, $0.id.uuidString) < ($1.sortIndex, $1.createdAt, $1.id.uuidString)
        }
        let roots = document.tasks.filter { $0.parentID == nil }.sorted(by: order)
        let strays = document.tasks.filter { $0.parentID.map { !importedIDs.contains($0) } ?? false }.sorted(by: order)
        let rootOffset = tree.children(of: nil).count
        var rootRank: [UUID: Int] = [:]
        for (rank, task) in (roots + strays).enumerated() { rootRank[task.id] = rootOffset + rank }
        let imported = document.tasks.map { task -> TaskItem in
            let parentID = task.parentID.flatMap { importedIDs.contains($0) ? taskMap[$0] : nil }
            return TaskItem(
                id: taskMap[task.id]!,
                parentID: parentID,
                title: task.title,
                notes: task.notes,
                isCompleted: task.isCompleted,
                completedAt: task.completedAt,
                priority: task.priority,
                categoryID: task.categoryID.flatMap { categoryMap[$0] },
                sortIndex: rootRank[task.id] ?? task.sortIndex,
                pinnedAt: task.pinnedAt,
                hiddenAt: task.hiddenAt,
                due: task.due,
                createdAt: task.createdAt,
                updatedAt: now
            )
        }
        let mergedCatalog = CategoryCatalog(categories: categories)
        let repaired = TaskTree.repaired(tree.allTasks + imported, validCategoryIDs: Set(mergedCatalog.ordered.map(\.id)))
        return (repaired.tree, mergedCatalog)
    }

    /// Category names match like the catalog's own rule: normalized, ignoring case.
    static func sameName(_ a: String, _ b: String) -> Bool {
        let left = TitleNormalizer.normalize(a) ?? a
        let right = TitleNormalizer.normalize(b) ?? b
        return left.compare(right, options: [.caseInsensitive]) == .orderedSame
    }

    /// True when some of the backup's tasks are already in `tree` (the same backup imported before).
    public static func overlaps(_ document: BackupDocument, tree: TaskTree) -> Bool {
        document.tasks.contains { tree.task($0.id) != nil }
    }
}

// MARK: - File format

private enum ISO8601 {
    static func string(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    /// Accepts dates with or without fractional seconds.
    static func date(from text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }
}

private struct BackupHeader: Decodable {
    let format: String
    let formatVersion: Int
}

private struct BackupFile: Codable {
    let format: String
    let formatVersion: Int
    let appVersion: String
    let exportedAt: Date
    let categories: [CategoryDTO]
    let tasks: [TaskDTO]
    /// Absent in backups made before settings were included; `encodeIfPresent` keeps it absent when nil.
    let settings: [String: LossySetting]?
}

/// A setting that decodes to nil instead of failing the whole file.
private struct LossySetting: Codable {
    let value: BackupSettingValue?

    init(_ value: BackupSettingValue) { self.value = value }

    init(from decoder: Decoder) throws {
        value = try? BackupSettingValue(from: decoder)
    }

    func encode(to encoder: Encoder) throws {
        try value.encode(to: encoder)
    }
}

private struct CategoryDTO: Codable {
    let id: UUID
    let name: String
    let symbolName: String
    let color: String
    let sortIndex: Int
    let createdAt: Date
    let updatedAt: Date

    init(_ category: Category) {
        id = category.id
        name = category.name
        symbolName = category.symbolName
        color = category.color.rawValue
        sortIndex = category.sortIndex
        createdAt = category.createdAt
        updatedAt = category.updatedAt
    }

    func category() throws -> Category {
        guard let color = CategoryColor(rawValue: color) else { throw BackupError.unreadable }
        return Category(id: id, name: name, symbolName: symbolName, color: color, sortIndex: sortIndex,
                        createdAt: createdAt, updatedAt: updatedAt)
    }
}

private struct DueDTO: Codable {
    let day: String?
    let at: Date?
}

private struct TaskDTO: Codable {
    let id: UUID
    let parentID: UUID?
    let title: String
    let notes: String
    let sortIndex: Int
    let isCompleted: Bool
    let completedAt: Date?
    let priority: Int
    let categoryID: UUID?
    let pinnedAt: Date?
    let hiddenAt: Date?
    let due: DueDTO?
    let createdAt: Date
    let updatedAt: Date

    init(_ item: TaskItem) {
        id = item.id
        parentID = item.parentID
        title = item.title
        notes = item.notes
        sortIndex = item.sortIndex
        isCompleted = item.isCompleted
        completedAt = item.completedAt
        priority = item.priority.rawValue
        categoryID = item.categoryID
        pinnedAt = item.pinnedAt
        hiddenAt = item.hiddenAt
        switch item.due {
        case nil: due = nil
        case .day?: due = DueDTO(day: item.due?.dayString, at: nil)
        case .moment(let date)?: due = DueDTO(day: nil, at: date)
        }
        createdAt = item.createdAt
        updatedAt = item.updatedAt
    }

    func item() throws -> TaskItem {
        guard let priority = TaskPriority(rawValue: priority) else { throw BackupError.unreadable }
        var dueDate: DueDate?
        if let due {
            if let at = due.at {
                dueDate = .moment(at)
            } else if let day = due.day {
                guard let parsed = DueDate.day(fromString: day) else { throw BackupError.unreadable }
                dueDate = parsed
            }
        }
        return TaskItem(id: id, parentID: parentID, title: title, notes: notes, isCompleted: isCompleted,
                        completedAt: completedAt, priority: priority, categoryID: categoryID, sortIndex: sortIndex,
                        pinnedAt: pinnedAt, hiddenAt: hiddenAt, due: dueDate, createdAt: createdAt, updatedAt: updatedAt)
    }
}

/// Names given at import to a task or category whose name is empty, in the app's language (passed in by the app).
public struct BackupFallbacks: Sendable, Equatable {
    public var untitledTask: String
    public var category: String

    public init(untitledTask: String, category: String) {
        self.untitledTask = untitledTask
        self.category = category
    }

    public static let english = BackupFallbacks(untitledTask: "Untitled task", category: "Category")
}
