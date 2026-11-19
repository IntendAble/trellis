import Foundation

/// A user-managed task category.
public struct Category: Identifiable, Sendable, Equatable, Hashable {
    public let id: UUID
    public var name: String
    public var symbolName: String
    public var color: CategoryColor
    public var sortIndex: Int
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        symbolName: String,
        color: CategoryColor,
        sortIndex: Int = 0,
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
        self.color = color
        self.sortIndex = sortIndex
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
