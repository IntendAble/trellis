import Foundation
@testable import TrellisDomain

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
let t1 = t0.addingTimeInterval(60)
let t2 = t0.addingTimeInterval(120)

extension TaskTree {
    /// Creates a task and returns its id.
    @discardableResult
    mutating func add(_ title: String, under parent: UUID? = nil, category: UUID? = nil, at now: Date = t0) throws -> UUID {
        try create(title: title, parentID: parent, categoryID: category, now: now).id
    }

    /// Titles of the children of `parent`, in order.
    func titles(under parent: UUID?) -> [String] {
        children(of: parent).map(\.title)
    }
}
