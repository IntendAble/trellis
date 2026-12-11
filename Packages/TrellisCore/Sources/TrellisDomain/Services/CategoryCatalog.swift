import Foundation

/// Ordered set of categories and the rules for changing them.
public struct CategoryCatalog: Sendable, Equatable {
    public private(set) var ordered: [Category]

    public init(categories: [Category]) {
        ordered = categories.sorted { ($0.sortIndex, $0.createdAt, $0.id.uuidString) < ($1.sortIndex, $1.createdAt, $1.id.uuidString) }
        renumber()
    }

    public func category(_ id: UUID) -> Category? {
        ordered.first { $0.id == id }
    }

    @discardableResult
    public mutating func add(
        name: String,
        symbolName: String,
        color: CategoryColor,
        id: UUID = UUID(),
        now: Date
    ) throws -> Category {
        let normalized = try validName(name, excluding: nil)
        let category = Category(
            id: id,
            name: normalized,
            symbolName: symbolName,
            color: color,
            sortIndex: ordered.count,
            createdAt: now,
            updatedAt: now
        )
        ordered.append(category)
        return category
    }

    public mutating func rename(_ id: UUID, to name: String, now: Date) throws {
        let normalized = try validName(name, excluding: id)
        try update(id, now: now) { $0.name = normalized }
    }

    public mutating func setSymbol(_ id: UUID, _ symbolName: String, now: Date) throws {
        try update(id, now: now) { $0.symbolName = symbolName }
    }

    public mutating func setColor(_ id: UUID, _ color: CategoryColor, now: Date) throws {
        try update(id, now: now) { $0.color = color }
    }

    /// Moves a category to `index` (in `0..<count`) and renumbers.
    public mutating func move(_ id: UUID, to index: Int, now: Date) throws {
        guard let position = ordered.firstIndex(where: { $0.id == id }) else { throw TaskTreeError.categoryNotFound(id) }
        guard ordered.indices.contains(index) else { throw TaskTreeError.invalidIndex }
        var category = ordered.remove(at: position)
        category.updatedAt = now
        ordered.insert(category, at: index)
        renumber()
    }

    @discardableResult
    public mutating func remove(_ id: UUID) throws -> Category {
        guard let position = ordered.firstIndex(where: { $0.id == id }) else { throw TaskTreeError.categoryNotFound(id) }
        let removed = ordered.remove(at: position)
        renumber()
        return removed
    }

    /// Categories created on first launch, named in the app's language (the app passes the names in).
    public static func defaults(now: Date, names: DefaultCategoryNames = .english) -> [Category] {
        let specs: [(String, String, CategoryColor)] = [
            (names.personal, "person", .blue),
            (names.work, "briefcase", .indigo),
            (names.projects, "folder", .orange),
            (names.learning, "book", .green),
            (names.ideas, "lightbulb", .yellow),
        ]
        return specs.enumerated().map { index, spec in
            Category(name: spec.0, symbolName: spec.1, color: spec.2, sortIndex: index, createdAt: now, updatedAt: now)
        }
    }

    // MARK: - Private

    private func validName(_ raw: String, excluding id: UUID?) throws -> String {
        guard let normalized = TitleNormalizer.normalize(raw) else { throw TaskTreeError.emptyTitle }
        let clash = ordered.contains {
            $0.id != id && $0.name.compare(normalized, options: [.caseInsensitive]) == .orderedSame
        }
        if clash { throw TaskTreeError.duplicateCategoryName }
        return normalized
    }

    private mutating func update(_ id: UUID, now: Date, _ change: (inout Category) -> Void) throws {
        guard let position = ordered.firstIndex(where: { $0.id == id }) else { throw TaskTreeError.categoryNotFound(id) }
        change(&ordered[position])
        ordered[position].updatedAt = now
    }

    private mutating func renumber() {
        for index in ordered.indices where ordered[index].sortIndex != index {
            ordered[index].sortIndex = index
        }
    }
}

/// Names of the categories seeded on first launch. The app passes them in its own language; the domain holds no
/// translations.
public struct DefaultCategoryNames: Sendable, Equatable {
    public var personal, work, projects, learning, ideas: String

    public init(personal: String, work: String, projects: String, learning: String, ideas: String) {
        self.personal = personal
        self.work = work
        self.projects = projects
        self.learning = learning
        self.ideas = ideas
    }

    public static let english = DefaultCategoryNames(personal: "Personal", work: "Work", projects: "Projects",
                                                     learning: "Learning", ideas: "Ideas")
}
