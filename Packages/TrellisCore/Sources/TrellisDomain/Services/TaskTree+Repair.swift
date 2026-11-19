import Foundation

/// Counts of the problems fixed by `TaskTree.repaired`. Contains no user content, so it is safe to log.
public struct RepairReport: Equatable, Sendable {
    public var duplicates = 0
    public var orphans = 0
    public var cycles = 0
    public var depthViolations = 0
    public var danglingCategories = 0
    public var reindexedGroups = 0

    public init() {}

    public var isEmpty: Bool { self == RepairReport() }
}

extension TaskTree {
    /// Builds a tree from untrusted records, fixing invariant violations without dropping any record.
    public static func repaired(_ tasks: [TaskItem], validCategoryIDs: Set<UUID>) -> (tree: TaskTree, report: RepairReport) {
        var report = RepairReport()

        // 1. Duplicate ids: keep the most recently updated record.
        var byID: [UUID: TaskItem] = [:]
        for task in tasks {
            if let existing = byID[task.id] {
                report.duplicates += 1
                if task.updatedAt > existing.updatedAt { byID[task.id] = task }
            } else {
                byID[task.id] = task
            }
        }

        // Re-parented tasks go after their new siblings; final renumbering makes indices contiguous.
        let appendIndex = Int.max / 2

        // 2. Missing parents.
        for (id, task) in byID {
            if let parentID = task.parentID, byID[parentID] == nil {
                byID[id]?.parentID = nil
                byID[id]?.sortIndex = appendIndex
                report.orphans += 1
            }
        }

        // 3. Cycles: break each by making its oldest member a root.
        for startID in byID.keys.sorted(by: { $0.uuidString < $1.uuidString }) {
            var path: [UUID] = []
            var current: UUID? = startID
            while let id = current {
                if let loopStart = path.firstIndex(of: id) {
                    let members = path[loopStart...].compactMap { byID[$0] }
                    if let oldest = members.min(by: { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }) {
                        byID[oldest.id]?.parentID = nil
                        byID[oldest.id]?.sortIndex = appendIndex
                        report.cycles += 1
                    }
                    break
                }
                path.append(id)
                current = byID[id]?.parentID
            }
        }

        // 4. Depth beyond the limit: re-parent to the level-3 ancestor, shallowest first.
        func ancestorChain(of id: UUID) -> [UUID] {
            var chain: [UUID] = []
            var current = byID[id]?.parentID
            while let parentID = current {
                chain.insert(parentID, at: 0)
                current = byID[parentID]?.parentID
            }
            return chain
        }
        let byDepth = byID.keys.sorted {
            (ancestorChain(of: $0).count, $0.uuidString) < (ancestorChain(of: $1).count, $1.uuidString)
        }
        for id in byDepth {
            let chain = ancestorChain(of: id)
            if chain.count + 1 > maxDepth {
                byID[id]?.parentID = chain[maxDepth - 2]
                byID[id]?.sortIndex = appendIndex
                report.depthViolations += 1
            }
        }

        // 5. Links to categories that no longer exist.
        for (id, task) in byID {
            if let categoryID = task.categoryID, !validCategoryIDs.contains(categoryID) {
                byID[id]?.categoryID = nil
                report.danglingCategories += 1
            }
        }

        // 6. Contiguous sibling order.
        let groups = Dictionary(grouping: byID.values, by: \.parentID)
        for siblings in groups.values {
            let ordered = siblings.sorted {
                ($0.sortIndex, $0.createdAt, $0.id.uuidString) < ($1.sortIndex, $1.createdAt, $1.id.uuidString)
            }
            var changed = false
            for (index, task) in ordered.enumerated() where task.sortIndex != index {
                byID[task.id]?.sortIndex = index
                changed = true
            }
            if changed { report.reindexedGroups += 1 }
        }

        return (TaskTree(tasks: Array(byID.values)), report)
    }
}
