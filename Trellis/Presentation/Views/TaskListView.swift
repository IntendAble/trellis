import AppKit
import SwiftUI
import TrellisDomain

/// The outline: rows, draft row, inline notes, lattice guides, keyboard control.
struct TaskListView: View {
    @Environment(\.theme) private var theme
    @Bindable var model: TaskListModel
    let maxHeight: CGFloat

    /// The single owner of keyboard focus in the list (see `TaskListModel.focusTarget`).
    @FocusState private var focus: TaskListModel.FocusTarget?
    @State private var rowFrames: [Int: CGRect] = [:]
    @State private var contentHeight: CGFloat = Tokens.rowHeight
    @State private var draggingID: UUID?
    /// Origin of the row stack in window coordinates (top-left), for mapping right clicks to rows.
    @State private var listOrigin: CGPoint = .zero
    @State private var rightClickMonitor: Any?
    @State private var dropIndicator: DropIndicator?
    /// Where rows draw the category colour (Settings → General). The store's defaults are injected above.
    @AppStorage(SettingsKeys.categoryIndicator) private var categoryStyleRaw = CategoryIndicatorStyle.trailingDot.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let rows = model.rows
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        if model.draftRowIndex == index { draftRow }
                        rowView(row, index: index)
                            .id(row.id)
                            .transition(.opacity)
                        if model.editingTitleID == row.id { tagSuggestions(depth: row.depth) }
                        if model.notesEditorID == row.id {
                            VStack(alignment: .leading, spacing: 0) {
                                NotesEditor(
                                    text: Binding(get: { model.notesText }, set: { model.updateNotes($0) }),
                                    focus: $focus,
                                    taskID: row.id,
                                    onClose: { model.closeNotesEditor() }
                                )
                                TaskDetailsBar(
                                    task: row.task,
                                    category: model.category(for: row.task),
                                    categories: model.categories,
                                    onPriority: { model.setPriority(row.id, $0) },
                                    onCategory: { model.setCategory(row.id, $0) },
                                    onPin: { model.setPinned(row.id, !row.task.isPinned) },
                                    onHide: { model.hide(row.id) },
                                    isContextOnly: row.isContextOnly
                                )
                            }
                            .padding(.leading, Tokens.titleX(forDepth: row.depth))
                        }
                    }
                    if model.draftRowIndex == rows.count { draftRow }
                    Color.clear.frame(height: 0).id(ListAnchor.end)
                }
                // Rows fade in and out while the others slide (expand, collapse, Hide mode, delete). Reduce Motion: instant.
                .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: rows.map(\.id))
                .padding(.vertical, Tokens.space1)
                .coordinateSpace(name: ListSpace.name)
                .overlay(alignment: .topLeading) {
                    LatticeOverlay(
                        segments: LatticeLayout.segments(for: rows),
                        rowFrames: rowFrames
                    )
                }
                .overlay(alignment: .topLeading) {
                    if let dropIndicator {
                        Capsule()
                            .fill(theme.accent)
                            .frame(width: Tokens.popoverWidth - dropIndicator.x - Tokens.space3, height: 2)
                            .offset(x: dropIndicator.x, y: dropIndicator.y - 1)
                            .allowsHitTesting(false)
                    }
                }
                .onDrop(of: [.text], delegate: OutlineDropDelegate(
                    model: model,
                    rows: rows,
                    rowFrames: rowFrames,
                    draggingID: $draggingID,
                    indicator: $dropIndicator
                ))
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { height in
                    contentHeight = height
                }
                .onGeometryChange(for: CGPoint.self) { proxy in
                    proxy.frame(in: .global).origin
                } action: { origin in
                    listOrigin = origin
                }
            }
            .frame(height: min(contentHeight, maxHeight))
            .onChange(of: model.selection) { _, selection in
                guard let selection else { return }
                proxy.scrollTo(selection)
            }
            .onChange(of: model.scrollRequest, initial: true) { _, _ in
                guard let selection = model.selection else { return }
                DispatchQueue.main.async { proxy.scrollTo(selection) }
            }
            .onChange(of: model.draft == nil) { _, noDraft in
                if !noDraft, model.draftRowIndex == rows.count { proxy.scrollTo(ListAnchor.end) }
            }
        }
        .focusable()
        .focused($focus, equals: .list)
        .focusEffectDisabled()
        .onKeyPress(phases: .down, action: handleKeyPress)
        .onChange(of: model.focusTarget, initial: true) { _, target in
            applyFocus(target)
        }
        .onChange(of: model.listFocusRequest) { _, _ in
            applyFocus(model.focusTarget)
        }
        .onAppear(perform: installRightClickSelection)
        .onDisappear(perform: removeRightClickSelection)
        .onChange(of: focus) { _, newFocus in
            // Focus moved to the list while something was being typed (row click, Tab out):
            // keep the typed text and close the editor, so no editor is left open without focus.
            if newFocus == .list, model.focusTarget != .list { model.commitOpenEditors() }
        }
    }

    // MARK: - Rows

    private func rowView(_ row: VisibleRow, index: Int) -> some View {
        TaskRowView(
            row: row,
            isSelected: model.selection == row.id,
            isEditing: model.editingTitleID == row.id,
            titleText: Binding(get: { model.editingTitleText }, set: { model.updateEditingTitle($0) }),
            focus: $focus,
            onToggle: { model.toggleCompleted(row.id) },
            onCommitTitle: { model.commitTitle(row.id, $0) },
            onCancelEdit: { model.cancelEditingTitle() },
            onDisclosure: { model.toggleExpanded(row.id) },
            onTabInTitle: { model.acceptFirstTagSuggestion() },
            onSelect: {
                guard !row.isContextOnly else { return }
                model.commitOpenEditors()
                model.select(row.id)
            },
            onEdit: { model.beginEditingTitle(row.id) },
            isNotesOpen: model.notesEditorID == row.id,
            onToggleNotes: { model.toggleNotesEditor(row.id) },
            category: model.category(for: row.task),
            due: model.dueDisplay(for: row.task),
            isDueEditorOpen: model.dueEditorID == row.id,
            onEditDue: { model.openDueEditor(row.id) },
            dueEditor: { AnyView(dueEditor(for: row)) },
            onDueEditorDismissed: { if model.dueEditorID == row.id { model.dueEditorID = nil } },
            categoryStyle: CategoryIndicatorStyle(rawValue: categoryStyleRaw) ?? .trailingDot,
            categories: model.categories,
            onCategory: { model.setCategory(row.id, $0) }
        )
        // onGeometryChange reports every change, including position-only moves; the GeometryReader +
        // preference pattern did not, which left stale frames (and a wrong lattice) after loading at launch.
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named(ListSpace.name))
        } action: { frame in
            rowFrames[index] = frame
        }
        .contextMenu { contextMenu(for: row) }
        .accessibilityActions { accessibilityActions(for: row) }
        .onDrag {
            draggingID = row.id
            return NSItemProvider(object: row.id.uuidString as NSString)
        } preview: {
            Text(row.task.title)
                .font(.body)
                .padding(.horizontal, Tokens.space2)
                .padding(.vertical, Tokens.space1)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Tokens.selectionRadius))
        }
    }

    @ViewBuilder
    private var draftRow: some View {
        if let draft = model.draft {
            DraftRowView(
                depth: draft.parentID.map { model.store.tree.depth(of: $0) + 1 } ?? 1,
                text: Binding(get: { model.draft?.text ?? "" }, set: { model.updateDraft($0) }),
                focus: $focus,
                draftID: draft.id,
                onCommit: { model.commitDraft() },
                onCancel: { model.finishDraft() },
                onTab: { model.acceptFirstTagSuggestion() }
            )
            tagSuggestions(depth: draft.parentID.map { model.store.tree.depth(of: $0) + 1 } ?? 1)
        }
    }

    /// Category chips for a `#tag` being typed in the draft or the title being edited.
    @ViewBuilder
    private func tagSuggestions(depth: Int) -> some View {
        let suggestions = model.tagSuggestions
        if !suggestions.isEmpty {
            TagSuggestionsRow(depth: depth, suggestions: suggestions) { model.acceptTagSuggestion($0) }
        }
    }

    private func dueEditor(for row: VisibleRow) -> some View {
        DuePopover(
            initial: model.dueDraft(for: row.id),
            calendar: model.calendar,
            now: model.store.currentDate(),
            hasDate: row.task.due != nil,
            onDone: { model.finishDueEditor(row.id, result: $0) },
            dismiss: { if model.dueEditorID == row.id { model.dueEditorID = nil } }
        )
    }

    @ViewBuilder
    private func contextMenu(for row: VisibleRow) -> some View {
        Button("Add subtask") { model.beginSubtaskDraft(under: row.id) }
            .disabled(!model.store.tree.canAddChild(to: row.id))
        Button("Edit") { model.beginEditingTitle(row.id) }
        Button("Notes") { model.toggleNotesEditor(row.id) }
        Menu("Priority") {
            PriorityMenuContent(current: row.task.priority) { model.setPriority(row.id, $0) }
        }
        .disabled(row.isContextOnly)
        Menu("Category") {
            CategoryMenuContent(categories: model.categories, current: row.task.categoryID) { model.setCategory(row.id, $0) }
        }
        .disabled(row.isContextOnly)
        Button("Due date…") { model.openDueEditor(row.id) }
            .disabled(row.isContextOnly)
        Button(row.task.isPinned ? String(localized: "Unpin", comment: "Command: unpin this task (verb)")
                                  : String(localized: "Pin", comment: "Command: pin this task to the top (verb)")) { model.setPinned(row.id, !row.task.isPinned) }
            .disabled(row.isContextOnly)
        Button(String(localized: "Hide", comment: "Command: hide this task (verb), not the state “hidden”")) { model.hide(row.id) }
            .disabled(row.isContextOnly)
        Divider()
        Button("Indent") { model.indent(row.id) }
            .disabled(!model.canIndent(row.id))
        Button("Outdent") { model.outdent(row.id) }
            .disabled(!model.canOutdent(row.id))
        Divider()
        Button("Delete…", role: .destructive) { model.requestDelete(row.id) }
    }

    /// VoiceOver's Actions rotor offers the context menu's commands (UI_DESIGN_SYSTEM §5, Task row).
    @ViewBuilder
    private func accessibilityActions(for row: VisibleRow) -> some View {
        Button("Edit") { model.beginEditingTitle(row.id) }
        Button("Notes") { model.toggleNotesEditor(row.id) }
        if !row.isContextOnly {
            Button("Due date") { model.openDueEditor(row.id) }
            Button(row.task.isPinned ? "Unpin" : "Pin") { model.setPinned(row.id, !row.task.isPinned) }
            Button("Hide") { model.hide(row.id) }
        }
        if model.store.tree.canAddChild(to: row.id) {
            Button("Add subtask") { model.beginSubtaskDraft(under: row.id) }
        }
        if model.canIndent(row.id) { Button("Indent") { model.indent(row.id) } }
        if model.canOutdent(row.id) { Button("Outdent") { model.outdent(row.id) } }
        Button("Delete") { model.requestDelete(row.id) }
    }

    // MARK: - Right click

    /// SwiftUI's context menu doesn't select its row. Watch right mouse downs, select the row under the
    /// pointer, and pass the event on so the menu still opens.
    private func installRightClickSelection() {
        guard rightClickMonitor == nil else { return }
        rightClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown) { event in
            MainActor.assumeIsolated { selectRow(at: event) }
            return event
        }
    }

    private func removeRightClickSelection() {
        if let rightClickMonitor { NSEvent.removeMonitor(rightClickMonitor) }
        rightClickMonitor = nil
    }

    private func selectRow(at event: NSEvent) {
        guard let height = event.window?.contentView?.bounds.height else { return }
        let point = CGPoint(
            x: event.locationInWindow.x - listOrigin.x,
            y: height - event.locationInWindow.y - listOrigin.y
        )
        let rows = model.rows
        guard let index = rowFrames.first(where: { $0.key < rows.count && $0.value.contains(point) })?.key,
              !rows[index].isContextOnly else { return }
        model.commitOpenEditors()
        model.select(rows[index].id)
    }

    // MARK: - Focus

    /// Applies the model's focus target on the next run-loop turn. A field asked to take focus in the same
    /// update that inserts it isn't in the window yet, and AppKit would silently drop the request.
    private func applyFocus(_ target: TaskListModel.FocusTarget) {
        DispatchQueue.main.async {
            // While the search field has focus the list doesn't take it back (it reappears when a search ends);
            // drafts and editors still do.
            if target == .list, model.isSearchFieldFocused { return }
            if focus != target { focus = target }
        }
    }

    // MARK: - Keyboard

    private func handleKeyPress(_ press: KeyPress) -> KeyPress.Result {
        guard let command = KeyMapping.command(key: press.key, characters: press.characters, modifiers: press.modifiers) else {
            return .ignored
        }
        // Key presses from a focused text field bubble up to this handler too, so row keys
        // (Return, Space, arrows…) act only when the list itself has focus.
        return model.handle(command, textFieldFocused: focus != .list) ? .handled : .ignored
    }
}

/// Where the insertion line is drawn while dragging.
struct DropIndicator: Equatable {
    let x: CGFloat
    let y: CGFloat
}

/// Turns pointer positions into outline drop targets using the domain resolver (TaskTree.dropTarget).
private struct OutlineDropDelegate: DropDelegate {
    let model: TaskListModel
    let rows: [VisibleRow]
    let rowFrames: [Int: CGRect]
    @Binding var draggingID: UUID?
    @Binding var indicator: DropIndicator?

    func validateDrop(info: DropInfo) -> Bool {
        draggingID != nil && model.allowsStructuralEdits
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard let resolved = resolve(info) else {
            indicator = nil
            return DropProposal(operation: .forbidden)
        }
        indicator = resolved.indicator
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        indicator = nil
    }

    func performDrop(info: DropInfo) -> Bool {
        defer {
            indicator = nil
            draggingID = nil
        }
        guard let id = draggingID, let resolved = resolve(info) else { return false }
        model.move(id, to: resolved.target)
        return true
    }

    private func resolve(_ info: DropInfo) -> (target: DropTarget, indicator: DropIndicator)? {
        guard let id = draggingID, model.allowsStructuralEdits else { return nil }
        let location = info.location
        let gap = DropGeometry.gap(forY: location.y, frames: rowFrames, rowCount: rows.count)
        let proposedDepth = 1 + Int(max(0, location.x - Tokens.rowLeading) / Tokens.indent)
        guard let target = model.store.tree.dropTarget(
            moving: id, rows: rows, insertionIndex: gap, proposedDepth: proposedDepth
        ) else { return nil }

        let depth = target.parentID.map { model.store.tree.depth(of: $0) + 1 } ?? 1
        let y = DropGeometry.indicatorY(gap: gap, frames: rowFrames)
        let x = Tokens.rowLeading + Tokens.inset(forDepth: depth) + Tokens.disclosureWidth
        return (target, DropIndicator(x: x, y: y))
    }
}

private enum ListAnchor {
    static let end = "TaskList.end"
}

private enum ListSpace {
    static let name = "TaskList"
}

