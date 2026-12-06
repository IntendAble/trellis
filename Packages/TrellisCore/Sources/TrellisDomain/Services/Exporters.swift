import Foundation

/// Every task in custom order, depth first, with its level (root = 1). Filters, search and sort don't apply.
private func walk(_ tree: TaskTree, _ visit: (TaskItem, Int) -> Void) {
    func emit(_ parentID: UUID?, level: Int) {
        for task in tree.children(of: parentID) {
            visit(task, level)
            emit(task.id, level: level + 1)
        }
    }
    emit(nil, level: 1)
}

/// The task list as a Markdown outline with GitHub task checkboxes.
public enum MarkdownExporter {
    public static func render(tree: TaskTree, catalog: CategoryCatalog, now: Date, calendar: Calendar, locale: Locale) -> String {
        func formatter(_ format: String) -> DateFormatter {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateFormat = format
            return formatter
        }
        let dayFormat = formatter("d MMM yyyy")
        let momentFormat = formatter("d MMM yyyy HH:mm")
        var lines = ["# Trellis — \(dayFormat.string(from: now))", ""]
        walk(tree) { task, level in
            let indent = String(repeating: "  ", count: level - 1)
            var parts = [task.title]
            if let mark = mark(for: task.priority) { parts.append(mark) }
            if let category = task.categoryID.flatMap(catalog.category) { parts.append(category.name) }
            switch task.due {
            case .moment(let date)?:
                parts.append("due \(momentFormat.string(from: date))")
            case let .day(year, month, day)?:
                // A calendar day: format it at noon in the same calendar, so no time zone moves it.
                if let date = calendar.dueDates.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) {
                    parts.append("due \(dayFormat.string(from: date))")
                }
            case nil:
                break
            }
            if task.isPinned { parts.append("pinned") }
            if task.isHidden { parts.append("hidden") }
            lines.append("\(indent)- [\(task.isCompleted ? "x" : " ")] \(parts.joined(separator: " · "))")
            if !task.notes.isEmpty {
                for line in task.notes.components(separatedBy: .newlines) {
                    lines.append("\(indent)  > \(line)")
                }
            }
        }
        if lines.last == "" { lines.removeLast() }
        return lines.joined(separator: "\n") + "\n"
    }

    static func mark(for priority: TaskPriority) -> String? {
        switch priority {
        case .none: nil
        case .low: "↓"
        case .medium: "−"
        case .high: "!"
        case .urgent: "‼"
        }
    }
}

/// The task list as CSV (RFC 4180, CRLF line ends), one row per task in custom order.
public enum CSVExporter {
    public static let header = "Title,Path,Level,Completed,Completed at,Priority,Category,Due,Notes,Pinned,Hidden,Created,Updated"

    public static func render(tree: TaskTree, catalog: CategoryCatalog) -> String {
        var rows = [header]
        walk(tree) { task, level in
            let fields: [String] = [
                task.title,
                tree.breadcrumb(for: task.id).joined(separator: " › "),
                String(level),
                task.isCompleted ? "yes" : "no",
                task.completedAt.map(timestamp) ?? "",
                name(for: task.priority),
                task.categoryID.flatMap(catalog.category)?.name ?? "",
                due(task.due),
                task.notes,
                task.isPinned ? "yes" : "no",
                task.isHidden ? "yes" : "no",
                timestamp(task.createdAt),
                timestamp(task.updatedAt),
            ]
            rows.append(fields.map(quoted).joined(separator: ","))
        }
        return rows.joined(separator: "\r\n") + "\r\n"
    }

    private static func quoted(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func timestamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    private static func due(_ due: DueDate?) -> String {
        switch due {
        case .moment(let date)?: timestamp(date)
        case .day?: due?.dayString ?? ""
        case nil: ""
        }
    }

    private static func name(for priority: TaskPriority) -> String {
        switch priority {
        case .none: "none"
        case .low: "low"
        case .medium: "medium"
        case .high: "high"
        case .urgent: "urgent"
        }
    }
}
