import SwiftUI
import TrellisDomain

/// The outline: rows, draft row, inline notes, lattice guides, keyboard control.
struct TaskListView: View {
    @Bindable var model: TaskListModel
    let maxHeight: CGFloat

    @FocusState private var listFocused: Bool
    @State private var rowFrames: [Int: CGRect] = [:]
    @State private var contentHeight: CGFloat = Tokens.rowHeight
    @State private var draggingID: UUID?
    @State private var dropIndicator: DropIndicator?

    var body: some View {
        let rows = model.rows
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        if model.draftRowIndex == index { draftRow }
                        rowView(row, index: index)
                            .id(row.id)
                        if model.notesEditorID == row.id {
                            NotesEditor(
                                text: Binding(get: { model.notesText }, set: { model.updateNotes($0) }),
                                onDone: { model.closeNotesEditor() }
                            )
                            .padding(.leading, Tokens.inset(forDepth: row.depth + 1))
                        }
                    }
                    if model.draftRowIndex == rows.count { draftRow }
                }
                .padding(.vertical, Tokens.space1)
                .coordinateSpace(name: ListSpace.name)
                .overlay(alignment: .topLeading) {
                    LatticeOverlay(
                        segments: LatticeLayout.segments(for: rows),
                        rowFrames: rowFrames,
                        rowDepths: rows.map(\.depth)
                    )
                }
                .overlay(alignment: .topLeading) {
                    if let dropIndicator {
                        Capsule()
                            .fill(Color.accentColor)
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
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(key: ContentHeightKey.self, value: geometry.size.height)
                    }
                }
            }
            .frame(height: min(contentHeight, maxHeight))
            .onPreferenceChange(RowFramesKey.self) { frames in
                MainActor.assumeIsolated { rowFrames = frames }
            }
            .onPreferenceChange(ContentHeightKey.self) { height in
                MainActor.assumeIsolated { contentHeight = height }
            }
            .onChange(of: model.selection) { _, selection in
                guard let selection else { return }
                proxy.scrollTo(selection)
            }
        }
        .focusable()
        .focused($listFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down, action: handleKeyPress)
        .onChange(of: model.isEditingText) { _, editing in
            if !editing { listFocused = true }
        }
        .onChange(of: listFocused) { _, focused in
            // Focus moved from a field to the list (a row click, Tab out): keep the typed text, close the editor.
            if focused, model.isEditingText { model.commitOpenEditors() }
        }
        .onAppear { listFocused = !model.isEditingText }
    }

    // MARK: - Rows

    private func rowView(_ row: VisibleRow, index: Int) -> some View {
        TaskRowView(
            row: row,
            isSelected: model.selection == row.id,
            isEditing: model.editingTitleID == row.id,
            titleText: Binding(get: { model.editingTitleText }, set: { model.updateEditingTitle($0) }),
            onToggle: { model.toggleCompleted(row.id) },
            onCommitTitle: { model.commitTitle(row.id, $0) },
            onCancelEdit: { model.cancelEditingTitle() },
            onDisclosure: { model.toggleExpanded(row.id) }
        )
        .background {
            GeometryReader { geometry in
                Color.clear.preference(key: RowFramesKey.self, value: [index: geometry.frame(in: .named(ListSpace.name))])
            }
        }
        .gesture(
            TapGesture(count: 2).onEnded { model.beginEditingTitle(row.id) }
                .exclusively(before: TapGesture().onEnded {
                    guard !row.isContextOnly else { return }
                    model.select(row.id)
                    listFocused = true
                })
        )
        .contextMenu { contextMenu(for: row) }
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
                onCommit: { model.commitDraft() },
                onCancel: { model.cancelDraft() }
            )
        }
    }

    @ViewBuilder
    private func contextMenu(for row: VisibleRow) -> some View {
        Button("Add subtask") { model.beginSubtaskDraft(under: row.id) }
            .disabled(!model.store.tree.canAddChild(to: row.id))
        Button("Edit") { model.beginEditingTitle(row.id) }
        Button("Notes") { model.toggleNotesEditor(row.id) }
        Divider()
        Button("Indent") { model.indent(row.id) }
            .disabled(!model.canIndent(row.id))
        Button("Outdent") { model.outdent(row.id) }
            .disabled(!model.canOutdent(row.id))
        Divider()
        Button("Delete…", role: .destructive) { model.requestDelete(row.id) }
    }

    // MARK: - Keyboard

    private func handleKeyPress(_ press: KeyPress) -> KeyPress.Result {
        let command: TaskListModel.KeyCommand?
        switch press.key {
        case .upArrow: command = .up
        case .downArrow: command = .down
        case .leftArrow: command = .left
        case .rightArrow: command = .right
        case .space: command = .space
        case .tab: command = press.modifiers.contains(.shift) ? .shiftTab : .tab
        case .return: command = .returnKey
        case .delete, .deleteForward: command = .delete
        case .escape: command = .escape
        default: command = nil
        }
        guard let command else { return .ignored }
        // This handler only runs while the list itself has focus, so no text field is focused.
        return model.handle(command, textFieldFocused: false) ? .handled : .ignored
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
        draggingID != nil && model.query.allowsStructuralEdits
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
        guard let id = draggingID, model.query.allowsStructuralEdits else { return nil }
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

private enum ListSpace {
    static let name = "TaskList"
}

private struct RowFramesKey: PreferenceKey {
    static let defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct ContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
