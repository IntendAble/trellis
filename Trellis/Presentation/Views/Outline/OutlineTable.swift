import AppKit
import SwiftUI
import TrellisDomain

/// The outline as an AppKit table (ADR 0011): rows are reused while scrolling and drawn without SwiftUI's
/// per-row work. Keyboard focus stays with `TaskListView`; the table never becomes first responder.
struct OutlineTable: NSViewRepresentable {
    let model: TaskListModel
    let snapshot: OutlineSnapshot
    /// Called with the height of all rows, so the popover can size the list.
    let onContentHeight: (CGFloat) -> Void

    func makeCoordinator() -> OutlineCoordinator {
        OutlineCoordinator(model: model)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let coordinator = context.coordinator
        let table = OutlineTableView()
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("main"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .plain
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.selectionHighlightStyle = .none
        table.gridStyleMask = []
        table.focusRingType = .none
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.allowsEmptySelection = true
        table.registerForDraggedTypes([.string])
        table.setDraggingSourceOperationMask(.move, forLocal: true)
        table.draggingDestinationFeedbackStyle = .none
        table.dataSource = coordinator
        table.delegate = coordinator
        table.coordinator = coordinator
        let menu = NSMenu()
        menu.delegate = coordinator
        table.menu = menu

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: Tokens.space1, left: 0, bottom: Tokens.space1, right: 0)
        coordinator.table = table
        coordinator.onContentHeight = onContentHeight
        scroll.contentView.postsBoundsChangedNotifications = true
        coordinator.observeScrolling(of: scroll.contentView)
        coordinator.apply(snapshot)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.onContentHeight = onContentHeight
        context.coordinator.apply(snapshot)
    }
}

// MARK: - Table

/// Draws the lattice behind the rows and routes clicks to the model; never takes keyboard focus.
final class OutlineTableView: NSTableView {
    weak var coordinator: OutlineCoordinator?

    override var acceptsFirstResponder: Bool { false }

    /// The row under the pointer, or -1.
    private var hoveredRow = -1

    /// The accent insertion line while dragging, indented to the level the row would land at.
    private let dropLine: NSView = {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.cornerRadius = 1
        view.isHidden = true
        return view
    }()

    /// Shows the line at `y` starting at `x`, or hides it (nil).
    func showDropLine(x: CGFloat, y: CGFloat, color: NSColor) {
        if dropLine.superview == nil { addSubview(dropLine) }
        dropLine.layer?.backgroundColor = color.cgColor
        dropLine.frame = NSRect(x: x, y: y - 1, width: max(bounds.width - x - Tokens.space3, 0), height: 2)
        dropLine.isHidden = false
        // Above the row views.
        addSubview(dropLine, positioned: .above, relativeTo: nil)
    }

    func hideDropLine() { dropLine.isHidden = true }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        super.draggingExited(sender)
        hideDropLine()
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        super.draggingEnded(sender)
        hideDropLine()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                       owner: self))
    }

    override func mouseMoved(with event: NSEvent) { updateHover() }
    override func mouseEntered(with event: NSEvent) { updateHover() }
    override func mouseExited(with event: NSEvent) { setHoveredRow(-1) }

    /// Finds the row under the pointer again: after it moves, after scrolling (rows slide under a still pointer)
    /// and after a reload. `force` re-applies hover to a row whose cell was just configured again.
    func updateHover(force: Bool = false) {
        guard let window else { return }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let inside = visibleRect.contains(point) && window.isKeyWindow
        let row = inside ? row(at: point) : -1
        if force {
            // Rows may have moved: clear every visible cell, then hover the one under the pointer.
            hoveredRow = -1
            enumerateAvailableRowViews { _, index in
                if index != row { self.cell(at: index)?.setHovered(false) }
            }
        }
        setHoveredRow(row)
    }

    private func setHoveredRow(_ row: Int) {
        guard row != hoveredRow else { return }
        cell(at: hoveredRow)?.setHovered(false)
        hoveredRow = row
        cell(at: row)?.setHovered(true)
    }

    private func cell(at row: Int) -> TaskCellView? {
        guard row >= 0, row < numberOfRows else { return nil }
        return view(atColumn: 0, row: row, makeIfNecessary: false) as? TaskCellView
    }

    override func setFrameSize(_ newSize: NSSize) {
        let widthChanged = abs(newSize.width - frame.width) > 0.5
        super.setFrameSize(newSize)
        // Row heights depend on the width (titles wrap to two lines).
        if widthChanged { coordinator?.widthChanged() }
    }

    override func mouseDown(with event: NSEvent) {
        let row = row(at: convert(event.locationInWindow, from: nil))
        coordinator?.rowClicked(row, clickCount: event.clickCount)
        // Lets the table track the drag (pasteboardWriterForRow); selection is refused in the delegate.
        super.mouseDown(with: event)
    }

    override func drawBackground(inClipRect clipRect: NSRect) {
        super.drawBackground(inClipRect: clipRect)
        coordinator?.drawLattice(in: self)
    }
}

/// Paints the model's selection (the table's own selection is off).
final class OutlineRowView: NSTableRowView {
    var isModelSelected = false { didSet { if oldValue != isModelSelected { needsDisplay = true } } }
    var accent: NSColor = .controlAccentColor

    override func drawBackground(in dirtyRect: NSRect) {
        guard isModelSelected else { return }
        accent.withAlphaComponent(0.16).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: Tokens.space1, dy: 0),
                     xRadius: Tokens.selectionRadius, yRadius: Tokens.selectionRadius).fill()
    }

    override func drawSelection(in dirtyRect: NSRect) {}
}

// MARK: - Coordinator

@MainActor
final class OutlineCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate, NSPopoverDelegate {
    let model: TaskListModel
    weak var table: OutlineTableView?
    var onContentHeight: (CGFloat) -> Void = { _ in }

    private var snapshot = OutlineSnapshot()
    private var items: [OutlineItem] { snapshot.items }
    /// Table row of each entry in `snapshot.rows`.
    private var tableRowForRow: [Int] = []
    private var segments: [LatticeSegment] = []
    /// Hosting views for SwiftUI rows, kept while their item is shown so typed text and focus survive reloads.
    private var hosted: [String: NSHostingView<HostedRow>] = [:]
    private var hostedHeights: [String: CGFloat] = [:]
    private var draggingID: UUID?
    private var reportedHeight: CGFloat = -1
    private var duePopover: NSPopover?
    private var duePopoverID: UUID?

    private var scrollObserver: NSObjectProtocol?

    init(model: TaskListModel) {
        self.model = model
    }

    /// Rows slide under a still pointer while scrolling; the hovered row follows.
    func observeScrolling(of clip: NSClipView) {
        scrollObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification, object: clip, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.table?.updateHover() }
        }
    }

    // MARK: Updates

    func apply(_ new: OutlineSnapshot) {
        guard let table else { return }
        let old = snapshot
        snapshot = new
        tableRowForRow = Array(repeating: 0, count: new.rows.count)
        for (index, item) in new.items.enumerated() {
            if let rowIndex = item.rowIndex, rowIndex < tableRowForRow.count { tableRowForRow[rowIndex] = index }
        }
        segments = LatticeLayout.segments(for: new.rows)

        let keys = Set(new.items.map(\.key))
        for key in hosted.keys where !keys.contains(key) {
            hosted[key] = nil
            hostedHeights[key] = nil
        }

        let lookChanged = old.theme != new.theme || old.style != new.style
        let oldKeys = old.items.map(\.key)
        let newKeys = new.items.map(\.key)
        if !lookChanged, let diff = OutlineDiff.changes(from: oldKeys, to: newKeys) {
            // Rows that stay but show something new.
            let oldByKey = Dictionary(uniqueKeysWithValues: zip(oldKeys, old.items))
            let changed = IndexSet(new.items.indices.filter { index in
                oldByKey[newKeys[index]].map { $0 != new.items[index] } ?? false
            })
            if diff.removed.isEmpty, diff.inserted.isEmpty {
                if !changed.isEmpty {
                    table.reloadData(forRowIndexes: changed, columnIndexes: [0])
                    table.noteHeightOfRows(withIndexesChanged: changed)
                }
            } else {
                animateRows(diff, changed: changed, in: table)
            }
        } else {
            table.reloadData()
        }
        table.enumerateAvailableRowViews { rowView, row in
            (rowView as? OutlineRowView)?.isModelSelected = self.isSelected(row)
        }
        table.needsDisplay = true
        reportHeight()
        // Reloaded cells start unhovered.
        table.updateHover(force: true)

        if new.selection != old.selection || new.scrollRequest != old.scrollRequest, let id = new.selection,
           let row = tableRow(of: id) {
            table.scrollRowToVisible(row)
        }
        if let draftRow = new.items.firstIndex(where: { if case .draft = $0 { true } else { false } }),
           !old.items.contains(where: { if case .draft = $0 { true } else { false } }) {
            table.scrollRowToVisible(draftRow)
        }
        if new.dueEditorID != duePopoverID {
            // After the reload, so the row's due button exists to point at.
            DispatchQueue.main.async { [weak self] in self?.syncDuePopover() }
        }
    }

    /// Rows fade in and out while the rows around them slide (0.2 s); with Reduce Motion they change at once (BC-A11Y-1).
    private func animateRows(_ diff: OutlineDiff.Changes, changed: IndexSet, in table: NSTableView) {
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let animation: NSTableView.AnimationOptions = reduceMotion ? [] : .effectFade
        NSAnimationContext.runAnimationGroup { context in
            context.duration = reduceMotion ? 0 : 0.2
            context.allowsImplicitAnimation = !reduceMotion
            table.beginUpdates()
            table.removeRows(at: diff.removed, withAnimation: animation)
            table.insertRows(at: diff.inserted, withAnimation: animation)
            table.endUpdates()
        } completionHandler: { [weak table] in
            // The lattice is drawn at the rows' final places; redraw it once they've slid there.
            MainActor.assumeIsolated { table?.needsDisplay = true }
        }
        if !changed.isEmpty {
            table.reloadData(forRowIndexes: changed, columnIndexes: [0])
            table.noteHeightOfRows(withIndexesChanged: changed)
        }
    }

    func widthChanged() {
        guard let table, table.numberOfRows > 0 else { return }
        table.noteHeightOfRows(withIndexesChanged: IndexSet(integersIn: 0..<table.numberOfRows))
        table.needsDisplay = true
        reportHeight()
    }

    private func reportHeight() {
        guard let table else { return }
        let rows = table.numberOfRows
        let height = (rows > 0 ? table.rect(ofRow: rows - 1).maxY : 0) + Tokens.space1 * 2
        guard abs(height - reportedHeight) > 0.5 else { return }
        reportedHeight = height
        // Not during SwiftUI's update of this view. On the run loop rather than the main queue, so it also runs
        // while a caller spins the run loop from a main-queue job (window captures in tests).
        RunLoop.main.perform(inModes: [.common]) { [weak self] in MainActor.assumeIsolated { self?.onContentHeight(height) } }
    }

    private func tableRow(of id: UUID) -> Int? {
        guard let index = snapshot.rows.firstIndex(where: { $0.id == id }), index < tableRowForRow.count else { return nil }
        return tableRowForRow[index]
    }

    private func isSelected(_ row: Int) -> Bool {
        guard row >= 0, row < items.count, let selection = snapshot.selection else { return false }
        switch items[row] {
        case .task(let model): return model.row.id == selection
        case .editing(let id, _): return id == selection
        default: return false
        }
    }

    // MARK: Data source and delegate

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        // Before the table is laid out its width is 0 or a placeholder; measure at the popover's width then.
        let width = tableView.bounds.width >= Tokens.popoverWidth / 2 ? tableView.bounds.width : Tokens.popoverWidth
        switch items[row] {
        case .task(let model):
            return TaskCellView.height(for: model, width: width, theme: snapshot.theme)
        case let item:
            return hostedHeights[item.key] ?? estimatedHeight(item)
        }
    }

    private func estimatedHeight(_ item: OutlineItem) -> CGFloat {
        switch item {
        case .tags: 26
        case .notes: 110
        default: snapshot.theme.rowHeight
        }
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let view = OutlineRowView()
        view.accent = NSColor(snapshot.theme.accent)
        view.isModelSelected = isSelected(row)
        return view
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let item = items[row]
        if case .task(let cellModel) = item {
            let cell = tableView.makeView(withIdentifier: TaskCellView.identifier, owner: nil) as? TaskCellView ?? TaskCellView()
            cell.actions = actions
            cell.configure(cellModel, theme: snapshot.theme, style: snapshot.style)
            return cell
        }
        return hostingView(for: item)
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }

    private func hostingView(for item: OutlineItem) -> NSView {
        let key = item.key
        let root = HostedRow(item: item, model: model, theme: snapshot.theme, style: snapshot.style) { [weak self] height in
            self?.hostedHeightChanged(key, height)
        }
        if let existing = hosted[key] {
            existing.rootView = root
            existing.removeFromSuperview()
            return existing
        }
        let view = NSHostingView(rootView: root)
        view.sizingOptions = []
        hosted[key] = view
        return view
    }

    private func hostedHeightChanged(_ key: String, _ height: CGFloat) {
        let height = max(ceil(height), 1)
        guard hostedHeights[key] != height else { return }
        hostedHeights[key] = height
        guard let table, let row = items.firstIndex(where: { $0.key == key }) else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            table.noteHeightOfRows(withIndexesChanged: [row])
        }
        table.needsDisplay = true
        reportHeight()
    }

    private var actions: TaskCellActions {
        TaskCellActions(
            onDisclosure: { [model] id in model.toggleExpanded(id) },
            onToggle: { [model] id in model.toggleCompleted(id) },
            onToggleNotes: { [model] id in model.toggleNotesEditor(id) },
            onEditDue: { [model] id in model.openDueEditor(id) },
            onCategoryButton: { [weak self] id, anchor in self?.showCategoryMenu(for: id, from: anchor) },
            accessibilityActions: { [weak self] row in self?.accessibilityActions(for: row) ?? [] }
        )
    }

    /// The context menu's commands as VoiceOver actions, only those enabled in the menu (BC-A11Y).
    private func accessibilityActions(for row: VisibleRow) -> [NSAccessibilityCustomAction] {
        let id = row.id
        let model = model
        func action(_ name: String, _ run: @escaping @MainActor () -> Void) -> NSAccessibilityCustomAction {
            NSAccessibilityCustomAction(name: name) {
                MainActor.assumeIsolated { run() }
                return true
            }
        }
        var actions = [
            action(String(localized: "Edit")) { model.beginEditingTitle(id) },
            action(String(localized: "Notes")) { model.toggleNotesEditor(id) },
        ]
        if !row.isContextOnly {
            actions.append(action(String(localized: "Due date")) { model.openDueEditor(id) })
            actions.append(action(row.task.isPinned ? String(localized: "Unpin") : String(localized: "Pin")) {
                model.setPinned(id, !row.task.isPinned)
            })
            actions.append(action(String(localized: "Hide")) { model.hide(id) })
        }
        if model.store.tree.canAddChild(to: id) {
            actions.append(action(String(localized: "Add subtask")) { model.beginSubtaskDraft(under: id) })
        }
        if model.canIndent(id) { actions.append(action(String(localized: "Indent")) { model.indent(id) }) }
        if model.canOutdent(id) { actions.append(action(String(localized: "Outdent")) { model.outdent(id) }) }
        actions.append(action(String(localized: "Delete")) { model.requestDelete(id) })
        return actions
    }

    // MARK: Clicks

    func rowClicked(_ row: Int, clickCount: Int) {
        guard row >= 0, row < items.count else { return }
        let id: UUID
        let isContextOnly: Bool
        switch items[row] {
        case .task(let cellModel):
            id = cellModel.row.id
            isContextOnly = cellModel.row.isContextOnly
        default:
            return
        }
        if clickCount >= 2 {
            model.beginEditingTitle(id)
            return
        }
        guard !isContextOnly else { return }
        model.commitOpenEditors()
        model.select(id)
        // A click on a row gives the list keyboard focus, as it did when the rows were SwiftUI.
        model.listFocusRequest += 1
    }

    // MARK: Context menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let table, table.clickedRow >= 0, table.clickedRow < items.count,
              case .task(let cellModel) = items[table.clickedRow] else { return }
        let row = cellModel.row
        let id = row.id
        if !row.isContextOnly {
            // A right click selects its row, like a left click.
            model.commitOpenEditors()
            model.select(id)
        }
        let tree = model.store.tree
        menu.addItem(item(String(localized: "Add subtask"), enabled: tree.canAddChild(to: id)) { [model] in
            model.beginSubtaskDraft(under: id)
        })
        menu.addItem(item(String(localized: "Edit")) { [model] in model.beginEditingTitle(id) })
        menu.addItem(item(String(localized: "Notes")) { [model] in model.toggleNotesEditor(id) })

        let priority = NSMenuItem(title: String(localized: "Priority"), action: nil, keyEquivalent: "")
        let priorityMenu = NSMenu()
        for level in PriorityMenuContent.order {
            let entry = item(PriorityMenuContent.title(for: level)) { [model] in model.setPriority(id, level) }
            entry.state = row.task.priority == level ? .on : .off
            priorityMenu.addItem(entry)
        }
        priority.submenu = priorityMenu
        priority.isEnabled = !row.isContextOnly
        menu.addItem(priority)

        let category = NSMenuItem(title: String(localized: "Category"), action: nil, keyEquivalent: "")
        category.submenu = categoryMenu(for: id, current: row.task.categoryID)
        category.isEnabled = !row.isContextOnly
        menu.addItem(category)

        menu.addItem(item(String(localized: "Due date…"), enabled: !row.isContextOnly) { [model] in model.openDueEditor(id) })
        let pinTitle = row.task.isPinned ? String(localized: "Unpin", comment: "Command: unpin this task (verb)")
                                         : String(localized: "Pin", comment: "Command: pin this task to the top (verb)")
        menu.addItem(item(pinTitle, enabled: !row.isContextOnly) { [model] in model.setPinned(id, !row.task.isPinned) })
        menu.addItem(item(String(localized: "Hide", comment: "Command: hide this task (verb), not the state “hidden”"),
                          enabled: !row.isContextOnly) { [model] in model.hide(id) })
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Indent"), enabled: model.canIndent(id)) { [model] in model.indent(id) })
        menu.addItem(item(String(localized: "Outdent"), enabled: model.canOutdent(id)) { [model] in model.outdent(id) })
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Delete…")) { [model] in model.requestDelete(id) })
    }

    private func categoryMenu(for id: UUID, current: UUID?) -> NSMenu {
        let menu = NSMenu()
        let categories = model.categories
        let selected = CategoryMenuContent.selection(current: current, categories: categories)
        for choice in CategoryMenuContent.items(categories: categories) {
            let entry = item(choice.title) { [model] in model.setCategory(id, choice.id) }
            if let color = choice.color { entry.image = MenuDotImage.image(for: color) }
            entry.state = choice.id == selected ? .on : .off
            menu.addItem(entry)
        }
        return menu
    }

    private func showCategoryMenu(for id: UUID, from anchor: NSView) {
        guard let task = model.store.tree.task(id) else { return }
        model.commitOpenEditors()
        model.select(id)
        let menu = categoryMenu(for: id, current: task.categoryID)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.maxY + 2), in: anchor)
    }

    private func item(_ title: String, enabled: Bool = true, action: @escaping @MainActor () -> Void) -> NSMenuItem {
        let entry = ClosureMenuItem(title: title, action: action)
        entry.isEnabled = enabled
        return entry
    }

    // MARK: Drag and drop

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        guard model.allowsStructuralEdits, case .task(let cellModel) = items[row] else { return nil }
        draggingID = cellModel.row.id
        return cellModel.row.id.uuidString as NSString
    }

    func tableView(_ tableView: NSTableView, draggingSession session: NSDraggingSession,
                   willBeginAt screenPoint: NSPoint, forRowIndexes rowIndexes: IndexSet) {
        guard let row = rowIndexes.first, case .task(let cellModel) = items[row] else { return }
        // The task's title in a small rounded label, like the SwiftUI preview it replaces.
        let image = Self.dragImage(title: cellModel.row.task.title)
        session.enumerateDraggingItems(options: [], for: tableView, classes: [NSString.self, NSPasteboardItem.self],
                                       searchOptions: [:]) { item, _, _ in
            let origin = NSPoint(x: item.draggingFrame.minX + Tokens.titleX(forDepth: cellModel.row.depth) - Tokens.space2,
                                 y: item.draggingFrame.midY - image.size.height / 2)
            item.setDraggingFrame(NSRect(origin: origin, size: image.size), contents: image)
        }
    }

    func tableView(_ tableView: NSTableView, draggingSession session: NSDraggingSession,
                   endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        draggingID = nil
        self.table?.hideDropLine()
    }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int,
                   proposedDropOperation dropOperation: NSTableView.DropOperation) -> NSDragOperation {
        tableView.setDropRow(row, dropOperation: .above)
        guard let target = dropTarget(info, row: row), let table else {
            self.table?.hideDropLine()
            return []
        }
        let depth = target.parentID.map { model.store.tree.depth(of: $0) + 1 } ?? 1
        let x = Tokens.rowLeading + Tokens.inset(forDepth: depth) + Tokens.disclosureWidth
        let y = row < table.numberOfRows ? table.rect(ofRow: row).minY
                                         : (row > 0 ? table.rect(ofRow: row - 1).maxY : 0)
        table.showDropLine(x: x, y: y, color: NSColor(snapshot.theme.accent))
        return .move
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int,
                   dropOperation: NSTableView.DropOperation) -> Bool {
        table?.hideDropLine()
        guard let id = draggingID, let target = dropTarget(info, row: row) else { return false }
        model.move(id, to: target)
        return true
    }

    private static func dragImage(title: String) -> NSImage {
        let text = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
            .foregroundColor: NSColor.labelColor,
        ])
        let textSize = text.size()
        let width = min(ceil(textSize.width), 260) + Tokens.space2 * 2
        let size = NSSize(width: width, height: ceil(textSize.height) + Tokens.space1 * 2)
        return NSImage(size: size, flipped: false) { rect in
            NSColor.windowBackgroundColor.withAlphaComponent(0.92).setFill()
            NSBezierPath(roundedRect: rect, xRadius: Tokens.selectionRadius, yRadius: Tokens.selectionRadius).fill()
            NSColor.separatorColor.setStroke()
            NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: Tokens.selectionRadius,
                         yRadius: Tokens.selectionRadius).stroke()
            let textRect = NSRect(x: Tokens.space2, y: Tokens.space1, width: rect.width - Tokens.space2 * 2,
                                  height: ceil(textSize.height))
            text.draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
            return true
        }
    }

    private func dropTarget(_ info: NSDraggingInfo, row: Int) -> DropTarget? {
        guard let id = draggingID, let table, model.allowsStructuralEdits else { return nil }
        // The gap among task rows (drafts, notes and suggestions aren't tasks).
        let gap = items.prefix(row).count { $0.rowIndex != nil }
        let x = table.convert(info.draggingLocation, from: nil).x
        let depth = 1 + Int(max(0, x - Tokens.rowLeading) / Tokens.indent)
        return model.store.tree.dropTarget(moving: id, rows: snapshot.rows, insertionIndex: gap, proposedDepth: depth)
    }

    // MARK: Lattice

    /// Hierarchy guides (UI_DESIGN_SYSTEM §3): a guide under each expanded parent, a branch into each direct child,
    /// growth colour for the parent's progress and for completed children.
    func drawLattice(in table: NSTableView) {
        let increased = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let guideColor = increased ? NSColor.labelColor.withAlphaComponent(0.5) : NSColor.tertiaryLabelColor
        let growthColor = NSColor(snapshot.theme.growth)
        let growthWidth: CGFloat = increased ? 2 : 1.5
        for segment in segments {
            guard segment.parentRow < tableRowForRow.count, let lastBranch = segment.branches.last,
                  lastBranch.row < tableRowForRow.count else { continue }
            let parent = table.rect(ofRow: tableRowForRow[segment.parentRow])
            let x = Tokens.guideX(forParentDepth: segment.depth)
            let branchEnd = x + Tokens.indent - Tokens.disclosureWidth / 2 - 3
            let top = parent.maxY - 5
            let bottom = table.rect(ofRow: tableRowForRow[lastBranch.row]).midY
            let showGrowth = !segment.isContext

            let guide = NSBezierPath()
            guide.move(to: NSPoint(x: x, y: top))
            guide.line(to: NSPoint(x: x, y: bottom))
            let green = NSBezierPath()
            for branch in segment.branches where branch.row < tableRowForRow.count {
                let y = table.rect(ofRow: tableRowForRow[branch.row]).midY
                let path = showGrowth && branch.isComplete ? green : guide
                path.move(to: NSPoint(x: x, y: y))
                path.line(to: NSPoint(x: branchEnd, y: y))
            }
            guideColor.setStroke()
            guide.lineWidth = 1
            guide.stroke()

            guard showGrowth else { continue }
            growthColor.setStroke()
            if segment.fraction > 0 {
                let growth = NSBezierPath()
                growth.move(to: NSPoint(x: x, y: top))
                growth.line(to: NSPoint(x: x, y: top + (bottom - top) * segment.fraction))
                growth.lineWidth = growthWidth
                growth.lineCapStyle = .round
                growth.stroke()
            }
            green.lineWidth = growthWidth
            green.lineCapStyle = .round
            green.stroke()
        }
    }

    // MARK: Due date popover

    private func syncDuePopover() {
        let target = snapshot.dueEditorID
        guard target != duePopoverID else { return }
        if let duePopover {
            duePopoverID = nil
            duePopover.close()
            self.duePopover = nil
        }
        guard let id = target, let table, let row = tableRow(of: id) else { return }
        table.scrollRowToVisible(row)
        let anchor = (table.view(atColumn: 0, row: row, makeIfNecessary: true) as? TaskCellView)?.dueAnchor
            ?? table.rowView(atRow: row, makeIfNecessary: true)
        guard let anchor else { return }
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        let editor = DuePopover(
            initial: model.dueDraft(for: id),
            calendar: model.calendar,
            now: model.store.currentDate(),
            hasDate: model.store.tree.task(id)?.due != nil,
            onDone: { [model] result in model.finishDueEditor(id, result: result) },
            dismiss: { [weak popover] in popover?.close() }
        )
        popover.contentViewController = NSHostingController(rootView: editor.environment(\.theme, snapshot.theme))
        duePopover = popover
        duePopoverID = id
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
    }

    func popoverDidClose(_ notification: Notification) {
        guard let popover = notification.object as? NSPopover, popover === duePopover else { return }
        let id = duePopoverID
        duePopover = nil
        duePopoverID = nil
        if let id, model.dueEditorID == id { model.dueEditorID = nil }
    }
}

/// A menu item that runs a closure.
@MainActor
private final class ClosureMenuItem: NSMenuItem {
    private let handler: @MainActor () -> Void

    init(title: String, action: @escaping @MainActor () -> Void) {
        handler = action
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func run() { handler() }
}
