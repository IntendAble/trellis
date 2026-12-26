import AppKit
import SwiftUI
import TrellisDomain

/// What one ordinary row shows. Equal values draw the same, so the table reloads only rows whose value changed.
struct TaskCellModel: Equatable {
    let row: VisibleRow
    /// Index in `TaskListModel.rows` (the table also holds drafts, notes and suggestion rows).
    let rowIndex: Int
    let category: TrellisDomain.Category?
    let due: TaskListModel.DueDisplay?
    let isSelected: Bool
    let isNotesOpen: Bool
    let isDueEditorOpen: Bool
}

/// What a row's buttons do; set by the table's coordinator.
@MainActor
struct TaskCellActions {
    var onDisclosure: (UUID) -> Void = { _ in }
    var onToggle: (UUID) -> Void = { _ in }
    var onToggleNotes: (UUID) -> Void = { _ in }
    var onEditDue: (UUID) -> Void = { _ in }
    var onCategoryButton: (UUID, NSView) -> Void = { _, _ in }
    /// VoiceOver actions for a row, the commands its context menu offers (BC-A11Y).
    var accessibilityActions: (VisibleRow) -> [NSAccessibilityCustomAction] = { _ in [] }
}

/// One task in the outline, drawn with AppKit: disclosure, checkbox, title (up to two lines), priority, due date,
/// notes, progress ring and category. Mirrors `TaskRowView` (UI_DESIGN_SYSTEM §5), which still draws the row
/// being renamed. AppKit because a SwiftUI row per task made scrolling stall (ADR 0011).
final class TaskCellView: NSView {
    static let identifier = NSUserInterfaceItemIdentifier("TaskCell")

    private(set) var model: TaskCellModel?
    var actions = TaskCellActions()
    private var theme = Theme()
    private var style: CategoryIndicatorStyle = .trailingDot
    private var isHovered = false

    private let disclosure = TaskCellView.iconButton()
    private let checkbox = TaskCellView.iconButton()
    private let titleField = NSTextField(wrappingLabelWithString: "")
    private let priority = NSImageView()
    private let dueButton = NSButton(title: "", target: nil, action: nil)
    private let notesButton = TaskCellView.iconButton()
    private let ring = ProgressRingView()
    private let categoryButton = TaskCellView.iconButton()

    /// Where the due date popover points: the date, or the row when it has none.
    var dueAnchor: NSView { dueButton.isHidden ? self : dueButton }

    override init(frame: NSRect) {
        super.init(frame: frame)
        identifier = Self.identifier
        titleField.maximumNumberOfLines = 2
        titleField.lineBreakMode = .byTruncatingTail
        titleField.cell?.truncatesLastVisibleLine = true
        titleField.isSelectable = false
        dueButton.isBordered = false
        dueButton.setButtonType(.momentaryChange)
        priority.imageScaling = .scaleNone
        disclosure.target = self
        disclosure.action = #selector(disclosurePressed)
        checkbox.target = self
        checkbox.action = #selector(checkboxPressed)
        notesButton.target = self
        notesButton.action = #selector(notesPressed)
        dueButton.target = self
        dueButton.action = #selector(duePressed)
        categoryButton.target = self
        categoryButton.action = #selector(categoryPressed)
        for view in [disclosure, checkbox, titleField, priority, dueButton, notesButton, ring, categoryButton] as [NSView] {
            addSubview(view)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func prepareForReuse() {
        super.prepareForReuse()
        isHovered = false
    }

    /// Hover shows the calendar button and the empty category circle, like selection does. Set by the table, which
    /// tracks the one row under the pointer (per-cell tracking areas missed exits while scrolling).
    func setHovered(_ hovered: Bool) {
        guard hovered != isHovered, let model else { return }
        isHovered = hovered
        configure(model, theme: theme, style: style)
    }

    // MARK: - Content

    func configure(_ model: TaskCellModel, theme: Theme, style: CategoryIndicatorStyle) {
        self.model = model
        self.theme = theme
        self.style = style
        let row = model.row
        let task = row.task
        let accent = NSColor(theme.accent)

        disclosure.isHidden = !row.hasChildren
        disclosure.image = Self.symbol(row.isExpanded ? "chevron.down" : "chevron.right", size: 9, weight: .semibold)
        disclosure.contentTintColor = .secondaryLabelColor
        disclosure.setAccessibilityLabel(row.isExpanded ? String(localized: "Collapse") : String(localized: "Expand"))

        checkbox.image = Self.symbol(task.isCompleted ? "checkmark.circle.fill" : "circle", size: Tokens.checkboxSize)
        checkbox.contentTintColor = checkboxColor(model, accent: accent)
        checkbox.isEnabled = !row.isContextOnly
        checkbox.setAccessibilityLabel(task.isCompleted ? String(localized: "Mark as not completed")
                                                        : String(localized: "Mark as completed"))

        titleField.attributedStringValue = Self.title(row)

        if let symbol = PriorityMark.symbol(for: task.priority) {
            priority.isHidden = false
            priority.image = Self.symbol(symbol, size: 10, weight: .bold)
            priority.contentTintColor = switch task.priority {
            case .high: .systemOrange
            case .urgent: .systemRed
            default: .secondaryLabelColor
            }
            priority.setAccessibilityLabel(PriorityMark.label(for: task.priority))
        } else {
            priority.isHidden = true
        }

        if let due = model.due {
            dueButton.isHidden = false
            dueButton.image = nil
            dueButton.attributedTitle = NSAttributedString(string: due.text, attributes: [
                .font: Self.dueFont,
                .foregroundColor: Self.dueColor(status: due.status, isCompleted: task.isCompleted, isDimmed: row.isContextOnly),
            ])
            dueButton.isEnabled = !row.isContextOnly
            dueButton.toolTip = String(localized: "Change due date")
            dueButton.setAccessibilityLabel(due.spoken)
        } else if !row.isContextOnly, isHovered || model.isSelected || model.isDueEditorOpen {
            // No date: a calendar button while the row is hovered or selected.
            dueButton.isHidden = false
            dueButton.title = ""
            dueButton.image = Self.symbol("calendar", size: 11)
            dueButton.contentTintColor = model.isDueEditorOpen ? accent : .secondaryLabelColor
            dueButton.isEnabled = true
            dueButton.toolTip = String(localized: "Add due date")
            dueButton.setAccessibilityLabel(String(localized: "Add due date"))
        } else {
            dueButton.isHidden = true
        }

        notesButton.isHidden = task.notes.isEmpty
        notesButton.image = Self.symbol("note.text", size: 11)
        notesButton.contentTintColor = model.isNotesOpen ? accent : .secondaryLabelColor
        notesButton.toolTip = model.isNotesOpen ? String(localized: "Hide notes") : String(localized: "Show notes")
        notesButton.setAccessibilityLabel(notesButton.toolTip)

        if row.hasChildren, !row.isExpanded, let progress = row.progress {
            ring.isHidden = false
            ring.fraction = progress.fraction
            ring.growth = NSColor(theme.growth)
            ring.toolTip = String(localized: "Subtasks done: \(progress.completed) of \(progress.total)")
        } else {
            ring.isHidden = true
        }

        let state = categoryState(model)
        categoryButton.isHidden = state == .hidden
        switch state {
        case .dot, .staticDot:
            if let category = model.category { categoryButton.image = MenuDotImage.rowDot(for: category.color) }
        case .empty:
            categoryButton.image = MenuDotImage.rowRing
        case .hidden:
            break
        }
        categoryButton.isEnabled = state != .staticDot
        categoryButton.alphaValue = (state == .dot || state == .staticDot) && Self.isDimmed(row) ? 0.5 : 1
        categoryButton.toolTip = state == .empty ? String(localized: "Add category") : String(localized: "Change category")
        categoryButton.setAccessibilityLabel(categoryButton.toolTip)

        setAccessibilityCustomActions(actions.accessibilityActions(row))
        setAccessibilityElement(true)
        setAccessibilityRole(.cell)
        setAccessibilityLabel(task.title)
        setAccessibilityValue(TaskRowView.accessibilityValue(task: task, progress: row.progress, depth: row.depth,
                                                              category: model.category, dueDescription: model.due?.spoken))
        needsLayout = true
        needsDisplay = true
    }

    private func checkboxColor(_ model: TaskCellModel, accent: NSColor) -> NSColor {
        if style == .checkbox, let category = model.category {
            let color = NSColor(category.color.color)
            return Self.isDimmed(model.row) && !model.row.task.isCompleted ? color.withAlphaComponent(0.5) : color
        }
        return model.row.task.isCompleted ? accent : .tertiaryLabelColor
    }

    private func categoryState(_ model: TaskCellModel) -> TaskRowView.CategoryButtonState {
        TaskRowView.categoryButtonState(style: style, hasCategory: model.category != nil, isHovered: isHovered,
                                        isSelected: model.isSelected, isContextOnly: model.row.isContextOnly,
                                        isEditing: false)
    }

    // MARK: - Layout

    override func layout() {
        super.layout()
        guard let model else { return }
        let height = bounds.height
        var x = Tokens.rowLeading + Tokens.inset(forDepth: model.row.depth)
        disclosure.frame = NSRect(x: x, y: 0, width: Tokens.disclosureWidth, height: height)
        x += Tokens.disclosureWidth + Tokens.rowGap
        checkbox.frame = NSRect(x: x, y: 0, width: Tokens.checkboxWidth, height: height)
        x += Tokens.checkboxWidth + Tokens.rowGap

        var right = bounds.width - Tokens.space3
        func place(_ view: NSView, width: CGFloat) {
            right -= width
            view.frame = NSRect(x: right, y: 0, width: width, height: height)
            right -= Tokens.rowGap
        }
        if !categoryButton.isHidden || style == .trailingDot { place(categoryButton, width: CategoryDot.columnWidth) }
        if !ring.isHidden {
            right -= Tokens.ringSize
            ring.frame = NSRect(x: right, y: (height - Tokens.ringSize) / 2, width: Tokens.ringSize, height: Tokens.ringSize)
            right -= Tokens.rowGap
        }
        if !notesButton.isHidden { place(notesButton, width: 18) }
        place(dueButton, width: dueButton.isHidden ? 0 : (model.due == nil ? 18 : ceil(dueButton.attributedTitle.size().width) + 2))
        if !priority.isHidden { place(priority, width: PriorityMark.width) }

        let titleWidth = max(right - Tokens.space1 - x, 20)
        let titleHeight = Self.titleHeight(model.row, width: titleWidth)
        titleField.frame = NSRect(x: x, y: (height - titleHeight) / 2, width: titleWidth, height: titleHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let model, style == .leadingBar, let category = model.category else { return }
        // Leading bar style: a capsule at the row's left edge.
        let color = NSColor(category.color.color).withAlphaComponent(Self.isDimmed(model.row) ? 0.5 : 1)
        color.setFill()
        let bar = NSRect(x: Tokens.space1 + 1, y: Tokens.space2, width: CategoryDot.barWidth,
                         height: max(bounds.height - Tokens.space2 * 2, 4))
        NSBezierPath(roundedRect: bar, xRadius: CategoryDot.barWidth / 2, yRadius: CategoryDot.barWidth / 2).fill()
    }

    /// The row's height: the density's row height, or more for a title that wraps to two lines.
    static func height(for model: TaskCellModel, width: CGFloat, theme: Theme) -> CGFloat {
        // Room for the trailing columns, as `layout()` places them (an estimate is enough to pick 1 or 2 lines).
        let row = model.row
        var trailing = Tokens.space3 + CategoryDot.columnWidth + Tokens.rowGap
        if model.due != nil { trailing += 70 } else { trailing += 18 }
        if PriorityMark.symbol(for: row.task.priority) != nil { trailing += PriorityMark.width + Tokens.rowGap }
        if !row.task.notes.isEmpty { trailing += 18 + Tokens.rowGap }
        if row.hasChildren, !row.isExpanded { trailing += Tokens.ringSize + Tokens.rowGap }
        let titleWidth = max(width - Tokens.titleX(forDepth: row.depth) - trailing - Tokens.space1, 20)
        return max(theme.rowHeight, ceil(titleHeight(row, width: titleWidth)) + 6)
    }

    // MARK: - Actions

    @objc private func disclosurePressed() { if let id = model?.row.id { actions.onDisclosure(id) } }
    @objc private func checkboxPressed() { if let id = model?.row.id { actions.onToggle(id) } }
    @objc private func notesPressed() { if let id = model?.row.id { actions.onToggleNotes(id) } }
    @objc private func duePressed() { if let id = model?.row.id { actions.onEditDue(id) } }
    @objc private func categoryPressed() { if let id = model?.row.id { actions.onCategoryButton(id, categoryButton) } }

    // MARK: - Helpers

    private static let dueFont = NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize - 1, weight: .regular)

    static func isDimmed(_ row: VisibleRow) -> Bool { row.task.isCompleted || row.isContextOnly }

    static func dueColor(status: DueStatus, isCompleted: Bool, isDimmed: Bool) -> NSColor {
        if isCompleted || isDimmed { return .tertiaryLabelColor }
        return status == .overdue ? .systemRed : .secondaryLabelColor
    }

    private static func titleFont(depth: Int) -> NSFont {
        let size = NSFont.systemFontSize
        return depth == 1 ? .systemFont(ofSize: size, weight: .medium) : .systemFont(ofSize: size)
    }

    static func title(_ row: VisibleRow) -> NSAttributedString {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: titleFont(depth: row.depth),
            .foregroundColor: isDimmed(row) ? NSColor.secondaryLabelColor : NSColor.labelColor,
        ]
        if row.task.isCompleted {
            attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            attributes[.strikethroughColor] = NSColor.secondaryLabelColor
        }
        return NSAttributedString(string: row.task.title, attributes: attributes)
    }

    /// Height of the title, at most two lines.
    static func titleHeight(_ row: VisibleRow, width: CGFloat) -> CGFloat {
        let font = titleFont(depth: row.depth)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let rect = title(row).boundingRect(with: NSSize(width: width, height: 1000),
                                           options: [.usesLineFragmentOrigin, .usesFontLeading])
        return min(max(ceil(rect.height), lineHeight), lineHeight * 2) + 1
    }

    private static func iconButton() -> NSButton {
        let button = NSButton(title: "", target: nil, action: nil)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.setButtonType(.momentaryChange)
        button.imageScaling = .scaleNone
        return button
    }

    private static func symbol(_ name: String, size: CGFloat, weight: NSFont.Weight = .regular) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: weight))
    }
}

/// The small ring after a collapsed parent's title: lattice track, growth arc.
final class ProgressRingView: NSView {
    var fraction: Double = 0 { didSet { needsDisplay = true } }
    var growth: NSColor = .systemGreen { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 1, dy: 1)
        let track = NSBezierPath(ovalIn: rect)
        track.lineWidth = 2
        NSColor.tertiaryLabelColor.setStroke()
        track.stroke()
        guard fraction > 0 else { return }
        let arc = NSBezierPath()
        let center = NSPoint(x: rect.midX, y: rect.midY)
        // Clockwise from 12 o'clock (AppKit's y axis points up here).
        arc.appendArc(withCenter: center, radius: rect.width / 2, startAngle: 90, endAngle: 90 - 360 * fraction, clockwise: true)
        arc.lineWidth = 2
        arc.lineCapStyle = .round
        growth.setStroke()
        arc.stroke()
    }
}
