import AppKit
import SwiftUI
import TrellisDomain

/// One task in the outline. Stateless apart from the text being edited.
struct TaskRowView: View {
    @Environment(\.theme) private var theme
    let row: VisibleRow
    let isSelected: Bool
    let isEditing: Bool
    /// The title being typed while editing; owned by the model so it survives focus changes.
    @Binding var titleText: String
    /// Focus is owned by `TaskListView`; this row only declares which value means "my title field".
    let focus: FocusState<TaskListModel.FocusTarget?>.Binding
    let onToggle: () -> Void
    let onCommitTitle: (String) -> Void
    let onCancelEdit: () -> Void
    let onDisclosure: () -> Void
    /// Tab while renaming: completes a `#tag` suggestion. Returns false to let Tab do its usual job.
    var onTabInTitle: () -> Bool = { false }
    /// Single click on the row (not on its checkbox or disclosure button).
    var onSelect: () -> Void = {}
    /// Double click on the row.
    var onEdit: () -> Void = {}
    /// Whether this row's notes editor is open.
    var isNotesOpen = false
    /// Opens or closes the notes editor.
    var onToggleNotes: () -> Void = {}
    /// The task's category, if it has one that exists.
    var category: TrellisDomain.Category?
    /// The due date label, when the task has a date.
    var due: TaskListModel.DueDisplay?
    /// Whether this row's due date popover is open.
    var isDueEditorOpen = false
    /// Opens the due date popover.
    var onEditDue: () -> Void = {}
    /// The popover's content, built by the list (it owns the model).
    var dueEditor: () -> AnyView = { AnyView(EmptyView()) }
    /// The popover was dismissed (click outside, Escape).
    var onDueEditorDismissed: () -> Void = {}

    /// Where the category colour is drawn.
    var categoryStyle: CategoryIndicatorStyle = .trailingDot
    /// Categories for the dot's menu, in Settings order.
    var categories: [TrellisDomain.Category] = []
    /// A category (or nil for none) was picked from the dot's menu.
    var onCategory: (UUID?) -> Void = { _ in }

    @State private var isHovered = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var hasNotes: Bool { !row.task.notes.isEmpty }

    var body: some View {
        HStack(spacing: Tokens.rowGap) {
            disclosure
            checkbox
            title
            Spacer(minLength: Tokens.space1)
                .allowsHitTesting(false)
            PriorityMark(priority: row.task.priority)
                .allowsHitTesting(false)
            dueSlot
            if hasNotes {
                notesButton
            }
            if row.hasChildren, !row.isExpanded, let progress = row.progress {
                ProgressRing(progress: progress)
                    .allowsHitTesting(false)
            }
            categorySlot
        }
        .padding(.leading, Tokens.rowLeading + Tokens.inset(forDepth: row.depth))
        .padding(.trailing, Tokens.space3)
        .frame(minHeight: theme.rowHeight)
        .background {
            // Row clicks live on a layer *behind* the content, so the checkbox, disclosure and notes
            // buttons on top receive their own clicks. Title text and spacing don't take hits, so clicks
            // on them fall through to this layer.
            ZStack(alignment: .leading) {
                if categoryStyle == .leadingBar, let category {
                    Capsule()
                        .fill(category.color.color)
                        .opacity(categoryDimmed ? 0.5 : 1)
                        .frame(width: CategoryDot.barWidth)
                        .padding(.vertical, Tokens.space2)
                        .padding(.leading, Tokens.space1 + 1)
                        .accessibilityHidden(true)
                }
                if isSelected {
                    RoundedRectangle(cornerRadius: Tokens.selectionRadius)
                        .fill(theme.accent.opacity(0.16))
                        .padding(.horizontal, Tokens.space1)
                }
                // One tap gesture, using AppKit's click count: the first click selects at once,
                // the second click of a double click renames. Two competing tap gestures either
                // delayed selection or never recognized the double click.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if (NSApp.currentEvent?.clickCount ?? 1) >= 2 {
                            onEdit()
                        } else {
                            onSelect()
                        }
                    }
            }
        }
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(row.task.title))
        .accessibilityValue(Text(Self.accessibilityValue(task: row.task, progress: row.progress, depth: row.depth,
                                                         category: category, dueDescription: due?.spoken)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var disclosure: some View {
        if row.hasChildren {
            Button(action: onDisclosure) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(row.isExpanded ? 90 : 0))
                    .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: row.isExpanded)
                    .frame(width: Tokens.disclosureWidth, height: theme.rowHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(row.isExpanded ? Text("Collapse") : Text("Expand"))
        } else {
            Color.clear.frame(width: Tokens.disclosureWidth)
        }
    }

    private var checkbox: some View {
        Button(action: onToggle) {
            Image(systemName: row.task.isCompleted ? "checkmark.circle.fill" : "circle")
                .font(.system(size: Tokens.checkboxSize, weight: .regular))
                .foregroundStyle(checkboxStyle)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: Tokens.checkboxWidth)
        }
        .buttonStyle(.plain)
        .disabled(row.isContextOnly)
        .accessibilityLabel(row.task.isCompleted ? Text("Mark as not completed") : Text("Mark as completed"))
    }

    /// Accent when completed and grey when open, unless the checkbox carries the category colour.
    private var checkboxStyle: AnyShapeStyle {
        if categoryStyle == .checkbox, let category {
            return AnyShapeStyle(category.color.color.opacity(categoryDimmed && !row.task.isCompleted ? 0.5 : 1))
        }
        return row.task.isCompleted ? AnyShapeStyle(theme.accent) : AnyShapeStyle(.tertiary)
    }

    private var categoryDimmed: Bool { row.task.isCompleted || row.isContextOnly }

    @ViewBuilder
    private var title: some View {
        if isEditing {
            TextField("Title", text: $titleText)
                .textFieldStyle(.plain)
                .font(titleFont)
                .focused(focus, equals: .title(row.id))
                .onSubmit { onCommitTitle(titleText) }
                .onExitCommand(perform: onCancelEdit)
                .onKeyPress(.tab) { onTabInTitle() ? .handled : .ignored }
        } else {
            Text(row.task.title)
                .font(titleFont)
                .strikethrough(row.task.isCompleted, color: .secondary)
                .foregroundStyle(row.task.isCompleted || row.isContextOnly ? .secondary : .primary)
                .lineLimit(2)
                .truncationMode(.tail)
                .allowsHitTesting(false)
        }
    }

    /// The date label, or (no date) a calendar button while the row is hovered or selected. The slot always
    /// exists so the popover has an anchor when opened from the keyboard or the context menu.
    private var dueSlot: some View {
        Group {
            if let due {
                Button(action: onEditDue) {
                    DueLabel(display: due, isCompleted: row.task.isCompleted, isDimmed: row.isContextOnly)
                        .frame(height: theme.rowHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(row.isContextOnly)
                .help(Text("Change due date"))
            } else if showsAddDate {
                Button(action: onEditDue) {
                    Image(systemName: "calendar")
                        .font(.system(size: 11))
                        .foregroundStyle(isDueEditorOpen ? AnyShapeStyle(theme.accent) : AnyShapeStyle(.secondary))
                        .frame(width: 18, height: theme.rowHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(Text("Add due date"))
                .accessibilityLabel(Text("Add due date"))
            } else {
                Color.clear.frame(width: 0, height: theme.rowHeight)
            }
        }
        .popover(isPresented: Binding(get: { isDueEditorOpen }, set: { if !$0 { onDueEditorDismissed() } }),
                 arrowEdge: .bottom) {
            dueEditor()
        }
    }

    /// What the category column shows (BC-CAT-3): a dot that opens the category menu, an empty circle (no category)
    /// on hover or selection, or nothing.
    enum CategoryButtonState: Equatable { case hidden, staticDot, dot, empty }

    static func categoryButtonState(style: CategoryIndicatorStyle, hasCategory: Bool, isHovered: Bool,
                                    isSelected: Bool, isContextOnly: Bool, isEditing: Bool) -> CategoryButtonState {
        if isContextOnly || isEditing {
            return style == .trailingDot && hasCategory ? .staticDot : .hidden
        }
        let active = isHovered || isSelected
        if style == .trailingDot {
            return hasCategory ? .dot : (active ? .empty : .hidden)
        }
        return active ? (hasCategory ? .dot : .empty) : .hidden
    }

    private var categoryState: CategoryButtonState {
        Self.categoryButtonState(style: categoryStyle, hasCategory: category != nil, isHovered: isHovered,
                                 isSelected: isSelected, isContextOnly: row.isContextOnly, isEditing: isEditing)
    }

    /// In the "Dot at the right" style the column is always reserved so dates, marks and dots line up from row to row.
    @ViewBuilder
    private var categorySlot: some View {
        let state = categoryState
        if state != .hidden || categoryStyle == .trailingDot {
            Group {
                switch state {
                case .hidden:
                    Color.clear
                case .staticDot:
                    if let category {
                        CategoryDot(color: category.color)
                            .opacity(categoryDimmed ? 0.5 : 1)
                            .accessibilityHidden(true)
                    }
                case .dot, .empty:
                    categoryMenu(isEmpty: state == .empty)
                }
            }
            .frame(width: CategoryDot.columnWidth, height: theme.rowHeight)
        }
    }

    private func categoryMenu(isEmpty: Bool) -> some View {
        Menu {
            CategoryMenuContent(categories: categories, current: row.task.categoryID, onPick: onCategory)
        } label: {
            if let category, !isEmpty {
                Image(nsImage: MenuDotImage.rowDot(for: category.color))
            } else {
                Image(nsImage: MenuDotImage.rowRing)
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .opacity(!isEmpty && categoryDimmed ? 0.5 : 1)
        .frame(width: CategoryDot.columnWidth, height: theme.rowHeight)
        .contentShape(Rectangle())
        .help(isEmpty ? Text("Add category") : Text("Change category"))
        .accessibilityLabel(isEmpty ? Text("Add category") : Text("Change category"))
    }

    private var showsAddDate: Bool {
        guard !row.isContextOnly, !isEditing else { return false }
        return isHovered || isSelected || isDueEditorOpen
    }

    /// Shown only when a task has saved notes; opens or closes them. Add notes with ⌘I or the context menu.
    private var notesButton: some View {
        Button(action: onToggleNotes) {
            Image(systemName: "note.text")
                .font(.system(size: 11))
                .foregroundStyle(isNotesOpen ? AnyShapeStyle(theme.accent) : AnyShapeStyle(.secondary))
                .frame(width: 18, height: theme.rowHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isNotesOpen ? Text("Hide notes") : Text("Show notes"))
        .accessibilityLabel(isNotesOpen ? Text("Hide notes") : Text("Show notes"))
    }

    private var titleFont: Font {
        row.depth == 1 ? .body.weight(.medium) : .body
    }

    /// One task's state for VoiceOver. Own keys: the "Completed" filter option is plural in many languages.
    static func stateLabel(isCompleted: Bool) -> String {
        isCompleted
            ? String(localized: "Completed (task state)", defaultValue: "Completed",
                     comment: "VoiceOver: the state of one task (singular)")
            : String(localized: "Not completed (task state)", defaultValue: "Not completed",
                     comment: "VoiceOver: the state of one task (singular)")
    }

    static func accessibilityValue(
        task: TaskItem, progress: TaskProgress?, depth: Int, category: TrellisDomain.Category?, dueDescription: String? = nil
    ) -> String {
        var parts = [stateLabel(isCompleted: task.isCompleted)]
        if let priority = PriorityMark.label(for: task.priority) { parts.append(priority) }
        if let category { parts.append(category.name) }
        if let dueDescription { parts.append(dueDescription) }
        if let progress {
            parts.append(String(localized: "subtasks done: \(progress.completed) of \(progress.total), level \(depth)"))
        }
        return parts.joined(separator: ", ")
    }
}
