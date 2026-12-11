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

/// The words in a Markdown export, in the app's language. The app passes them in; the domain holds no translations.
public struct MarkdownLabels: Sendable {
    /// The heading after "# ", given the formatted date.
    public var heading: @Sendable (String) -> String
    /// A due mark, given the formatted date (and time).
    public var due: @Sendable (String) -> String
    public var pinned: String
    public var hidden: String

    public init(heading: @escaping @Sendable (String) -> String, due: @escaping @Sendable (String) -> String,
                pinned: String, hidden: String) {
        self.heading = heading
        self.due = due
        self.pinned = pinned
        self.hidden = hidden
    }

    public static let english = MarkdownLabels(heading: { "Trellis — \($0)" }, due: { "due \($0)" },
                                               pinned: "pinned", hidden: "hidden")
}

/// The task list as a Markdown outline with GitHub task checkboxes.
public enum MarkdownExporter {
    public static func render(tree: TaskTree, catalog: CategoryCatalog, now: Date, calendar: Calendar, locale: Locale,
                              labels: MarkdownLabels = .english) -> String {
        func formatter(template: String) -> DateFormatter {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.setLocalizedDateFormatFromTemplate(template)
            return formatter
        }
        // Dates follow the locale's own order and month names; the time is added after a space, 24-hour.
        let dayFormat = formatter(template: "dMMMyyyy")
        let timeFormat = formatter(template: "HHmm")
        func moment(_ date: Date) -> String { "\(dayFormat.string(from: date)) \(timeFormat.string(from: date))" }
        var lines = ["# \(labels.heading(dayFormat.string(from: now)))", ""]
        walk(tree) { task, level in
            let indent = String(repeating: "  ", count: level - 1)
            var parts = [escaped(task.title)]
            if let mark = mark(for: task.priority) { parts.append(mark) }
            if let category = task.categoryID.flatMap(catalog.category) { parts.append(escaped(category.name)) }
            switch task.due {
            case .moment(let date)?:
                parts.append(labels.due(moment(date)))
            case let .day(year, month, day)?:
                // A calendar day: format it at noon in the same calendar, so no time zone moves it.
                if let date = calendar.dueDates.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) {
                    parts.append(labels.due(dayFormat.string(from: date)))
                }
            case nil:
                break
            }
            if task.isPinned { parts.append(labels.pinned) }
            if task.isHidden { parts.append(labels.hidden) }
            lines.append("\(indent)- [\(task.isCompleted ? "x" : " ")] \(parts.joined(separator: " · "))")
            if !task.notes.isEmpty {
                // Character-wise: "\r\n" is one line end, not two.
                for line in task.notes.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
                    lines.append("\(indent)  > \(line)")
                }
            }
        }
        if lines.last == "" { lines.removeLast() }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Inline Markdown in titles and names is shown literally.
    static func escaped(_ text: String) -> String {
        var result = ""
        for character in text {
            if "\\`*_[]<>".contains(character) { result.append("\\") }
            result.append(character)
        }
        return result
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
                neutralized(task.title),
                neutralized(tree.breadcrumb(for: task.id).joined(separator: " › ")),
                String(level),
                task.isCompleted ? "yes" : "no",
                task.completedAt.map(timestamp) ?? "",
                name(for: task.priority),
                neutralized(task.categoryID.flatMap(catalog.category)?.name ?? ""),
                due(task.due),
                neutralized(task.notes),
                task.isPinned ? "yes" : "no",
                task.isHidden ? "yes" : "no",
                timestamp(task.createdAt),
                timestamp(task.updatedAt),
            ]
            rows.append(fields.map(quoted).joined(separator: ","))
        }
        // A byte order mark so Excel reads UTF-8 (accents, emoji) instead of the legacy code page.
        return "\u{FEFF}" + rows.joined(separator: "\r\n") + "\r\n"
    }

    /// Spreadsheets run text starting with = + - @ (or tab/CR) as a formula; a leading ' keeps it text.
    private static func neutralized(_ field: String) -> String {
        guard let first = field.first, "=+-@\t\r".contains(first) else { return field }
        return "'" + field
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
