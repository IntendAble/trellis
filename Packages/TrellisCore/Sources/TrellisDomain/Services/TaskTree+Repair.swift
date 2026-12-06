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

        // 3. Cycles: break each by making its oldest member a root. Each task is walked once (linear time:
        //    imported files are untrusted and may hold very long chains).
        var settled = Set<UUID>()
        for startID in byID.keys.sorted(by: { $0.uuidString < $1.uuidString }) where !settled.contains(startID) {
            var path: [UUID] = []
            var position: [UUID: Int] = [:]
            var current: UUID? = startID
            while let id = current, !settled.contains(id) {
                if let loopStart = position[id] {
                    let members = path[loopStart...].compactMap { byID[$0] }
                    if let oldest = members.min(by: { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }) {
                        byID[oldest.id]?.parentID = nil
                        byID[oldest.id]?.sortIndex = appendIndex
                        report.cycles += 1
                    }
                    break
                }
                position[id] = path.count
                path.append(id)
                current = byID[id]?.parentID
            }
            settled.formUnion(path)
        }

        // 4. Depth beyond the limit: re-parent to the level-3 ancestor, shallowest first. Depths are computed once
        //    without recursion; processing shallowest first means a task's ancestors are already final.
        var originalDepth: [UUID: Int] = [:]
        for id in byID.keys where originalDepth[id] == nil {
            var chain: [UUID] = []
            var current: UUID? = id
            while let next = current, originalDepth[next] == nil {
                chain.append(next)
                current = byID[next]?.parentID
            }
            var depth = current.flatMap { originalDepth[$0] } ?? 0
            for next in chain.reversed() {
                depth += 1
                originalDepth[next] = depth
            }
        }
        var depth: [UUID: Int] = [:]
        /// The level-3 ancestor (or the task itself at level 3) on the final chain.
        var levelThree: [UUID: UUID] = [:]
        for id in byID.keys.sorted(by: { (originalDepth[$0]!, $0.uuidString) < (originalDepth[$1]!, $1.uuidString) }) {
            var parentID = byID[id]?.parentID
            if let parent = parentID, depth[parent]! + 1 > maxDepth, let anchor = levelThree[parent] {
                byID[id]?.parentID = anchor
                byID[id]?.sortIndex = appendIndex
                report.depthViolations += 1
                parentID = anchor
            }
            let own = parentID.map { depth[$0]! + 1 } ?? 1
            depth[id] = own
            if own == maxDepth - 1 {
                levelThree[id] = id
            } else if own > maxDepth - 1, let parent = parentID {
                levelThree[id] = levelThree[parent]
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
