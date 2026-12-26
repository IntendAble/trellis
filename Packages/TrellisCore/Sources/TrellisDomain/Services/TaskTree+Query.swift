import Foundation

extension TaskTree {
    /// Rows of the main list for `query`, in display order.
    public func visibleRows(_ query: TaskQuery) -> [VisibleRow] {
        var relevant: [UUID: Bool] = [:]
        func isRelevant(_ id: UUID) -> Bool {
            if let cached = relevant[id] { return cached }
            guard let task = task(id), !task.isHidden else {
                relevant[id] = false
                return false
            }
            let result = matches(task, query) || (childIDs[id] ?? []).contains(where: isRelevant)
            relevant[id] = result
            return result
        }

        // Subtree counts, memoized so progress for every row costs O(n) in total, not O(n × depth).
        var counts: [UUID: (completed: Int, total: Int)] = [:]
        func subtreeCounts(_ id: UUID) -> (completed: Int, total: Int) {
            if let cached = counts[id] { return cached }
            var completed = 0
            var total = 0
            for childID in childIDs[id] ?? [] {
                guard let child = tasksByID[childID] else { continue }
                let below = subtreeCounts(childID)
                completed += below.completed + (child.isCompleted ? 1 : 0)
                total += below.total + 1
            }
            counts[id] = (completed, total)
            return (completed, total)
        }

        // Same result as `progress(of:)`.
        func progress(_ id: UUID) -> TaskProgress? {
            let below = subtreeCounts(id)
            return below.total == 0 ? nil : TaskProgress(completed: below.completed, total: below.total)
        }

        var rows: [VisibleRow] = []
        func emit(_ parentID: UUID?, depth: Int) {
            let siblings = children(of: parentID).filter { isRelevant($0.id) }
            for task in sorted(siblings, by: query.sort, calendar: query.calendar) {
                let hasChildren = (childIDs[task.id] ?? []).contains(where: isRelevant)
                let isExpanded = hasChildren && (query.isFiltering || query.expanded.contains(task.id))
                rows.append(VisibleRow(
                    task: task,
                    depth: depth,
                    hasChildren: hasChildren,
                    isExpanded: isExpanded,
                    isContextOnly: !matches(task, query),
                    progress: progress(task.id)
                ))
                if isExpanded { emit(task.id, depth: depth + 1) }
            }
        }
        emit(nil, depth: 1)
        return rows
    }

    /// Completed tasks left out only because of the hide setting (for the footer "N completed"): those the list
    /// would show if completed tasks were revealed but doesn't show now. Uses the same rules as `visibleRows`.
    public func hiddenCompletedCount(_ query: TaskQuery) -> Int {
        guard query.completion == .any, query.completedDisplay == .hide, !query.revealCompleted else { return 0 }
        var revealed = query
        revealed.revealCompleted = true
        let shown = relevantIDs(query)
        return relevantIDs(revealed).count { id in !shown.contains(id) && task(id)?.isCompleted == true }
    }

    /// Tasks the list shows for `query` with every branch expanded (matches and their ancestors as context).
    func relevantIDs(_ query: TaskQuery) -> Set<UUID> {
        var relevant: [UUID: Bool] = [:]
        func isRelevant(_ id: UUID) -> Bool {
            if let cached = relevant[id] { return cached }
            guard let task = task(id), !task.isHidden else {
                relevant[id] = false
                return false
            }
            let result = matches(task, query) || (childIDs[id] ?? []).contains(where: isRelevant)
            relevant[id] = result
            return result
        }
        return Set(tasksByID.keys.filter(isRelevant))
    }

    /// Case- and accent-insensitive search over titles, notes and category names, in tree order.
    public func search(_ text: String, categories: [Category], inHiddenArea: Bool = false) -> [SearchResult] {
        let needle = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        let categoryNames = Dictionary(categories.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        func contains(_ haystack: String) -> Bool {
            haystack.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
        return allTasks
            .filter { isEffectivelyHidden($0.id) == inHiddenArea }
            .filter { task in
                contains(task.title) || contains(task.notes)
                    || task.categoryID.flatMap { categoryNames[$0] }.map(contains) == true
            }
            .map { SearchResult(task: $0, breadcrumb: breadcrumb(for: $0.id)) }
    }

    // MARK: - Private

    private func matches(_ task: TaskItem, _ query: TaskQuery) -> Bool {
        let hiddenAsCompleted = isHiddenAsCompleted(task, query)
        // Tasks created this session stay visible despite filters, but Hide mode still applies once completed.
        if query.alwaysVisible.contains(task.id) { return !hiddenAsCompleted }
        guard passesAttributeFilters(task, query) else { return false }
        switch query.completion {
        case .open:
            return !task.isCompleted
        case .completed:
            return task.isCompleted
        case .any:
            return !hiddenAsCompleted
        }
    }

    /// Hide mode leaves a completed task out only once its whole top-level task is done, so completed subtasks stay
    /// in view while the work around them is open. A just-completed top-level task keeps its branch while it lingers.
    private func isHiddenAsCompleted(_ task: TaskItem, _ query: TaskQuery) -> Bool {
        guard task.isCompleted, query.completion == .any, query.completedDisplay == .hide, !query.revealCompleted else {
            return false
        }
        let root = ancestors(of: task.id).first ?? task
        return root.isCompleted && !query.lingering.contains(task.id) && !query.lingering.contains(root.id)
    }

    private func passesAttributeFilters(_ task: TaskItem, _ query: TaskQuery) -> Bool {
        switch query.category {
        case .all: break
        case .uncategorized: if task.categoryID != nil { return false }
        case .category(let id): if task.categoryID != id { return false }
        }
        if let minimum = query.minimumPriority, task.priority < minimum { return false }
        if query.dueOnly {
            guard !task.isCompleted, let status = task.due?.status(now: query.now, calendar: query.calendar),
                  status != .upcoming else { return false }
        }
        return true
    }

    private func sorted(_ siblings: [TaskItem], by sort: TaskSort, calendar: Calendar) -> [TaskItem] {
        // `siblings` arrive in custom order, so a stable sort keeps custom order for ties.
        let ranked = siblings.enumerated().map { (offset: $0.offset, task: $0.element) }
        let ordered: [(offset: Int, task: TaskItem)]
        switch sort {
        case .custom:
            return siblings
        case .priority:
            ordered = ranked.sorted { ($1.task.priority.rawValue, $0.offset) < ($0.task.priority.rawValue, $1.offset) }
        case .created:
            ordered = ranked.sorted { $0.task.createdAt != $1.task.createdAt ? $0.task.createdAt > $1.task.createdAt : $0.offset < $1.offset }
        case .updated:
            ordered = ranked.sorted { $0.task.updatedAt != $1.task.updatedAt ? $0.task.updatedAt > $1.task.updatedAt : $0.offset < $1.offset }
        case .dueDate:
            let keys = Dictionary(uniqueKeysWithValues: siblings.map { ($0.id, Self.sortInstant($0.due, calendar: calendar)) })
            ordered = ranked.sorted {
                switch (keys[$0.task.id]!, keys[$1.task.id]!) {
                case let (a?, b?): return a != b ? a < b : $0.offset < $1.offset
                case (.some, nil): return true
                case (nil, .some): return false
                case (nil, nil): return $0.offset < $1.offset
                }
            }
        case .alphabetical:
            ordered = ranked.sorted {
                let order = $0.task.title.localizedStandardCompare($1.task.title)
                return order == .orderedSame ? $0.offset < $1.offset : order == .orderedAscending
            }
        }
        return ordered.map(\.task)
    }

    /// When a due date sorts: its instant, or the start of its day for a date-only task.
    static func sortInstant(_ due: DueDate?, calendar: Calendar) -> Date? {
        switch due {
        case nil: return nil
        case .moment(let date)?: return date
        case let .day(year, month, day)?:
            return calendar.dueDates.date(from: DateComponents(year: year, month: month, day: day))
        }
    }
}
