import AppKit
import SwiftUI
import TrellisDomain

/// Priority choices for the context menu and the details bar, Urgent first.
struct PriorityMenuContent: View {
    let current: TaskPriority
    let onPick: (TaskPriority) -> Void

    static let order: [TaskPriority] = [.urgent, .high, .medium, .low, .none]

    static func title(for priority: TaskPriority) -> String {
        switch priority {
        case .none: String(localized: "None", comment: "Priority: no priority")
        case .low: String(localized: "Low", comment: "Priority level")
        case .medium: String(localized: "Medium", comment: "Priority level")
        case .high: String(localized: "High", comment: "Priority level")
        case .urgent: String(localized: "Urgent", comment: "Priority level")
        }
    }

    var body: some View {
        Picker("Priority", selection: Binding(get: { current }, set: { onPick($0) })) {
            ForEach(Self.order, id: \.self) { priority in
                Text(Self.title(for: priority)).tag(priority)
            }
        }
        .pickerStyle(.inline)
        .labelsHidden()
    }
}

/// Category choices: "No category", then each category with its Finder-style colour dot.
struct CategoryMenuContent: View {
    let categories: [TrellisDomain.Category]
    let current: UUID?
    let onPick: (UUID?) -> Void

    struct Item: Equatable {
        let id: UUID?
        let title: String
        let color: CategoryColor?
    }

    static func items(categories: [TrellisDomain.Category]) -> [Item] {
        [Item(id: nil, title: String(localized: "No category"), color: nil)]
            + categories.map { Item(id: $0.id, title: $0.name, color: $0.color) }
    }

    /// The checked item: `current` when it still exists, otherwise "No category".
    static func selection(current: UUID?, categories: [TrellisDomain.Category]) -> UUID? {
        guard let current, categories.contains(where: { $0.id == current }) else { return nil }
        return current
    }

    var body: some View {
        Picker("Category", selection: Binding(
            get: { Self.selection(current: current, categories: categories) },
            set: { onPick($0) }
        )) {
            ForEach(Self.items(categories: categories), id: \.id) { item in
                if let color = item.color {
                    Label { Text(verbatim: item.title) } icon: { Image(nsImage: MenuDotImage.image(for: color)) }
                        .tag(item.id)
                } else {
                    Text(item.title).tag(item.id)
                }
            }
        }
        .pickerStyle(.inline)
        .labelsHidden()
    }
}

/// Coloured dots for menu items. Menus draw SF Symbols and SwiftUI shapes as monochrome templates,
/// so the dot is a non-template bitmap drawn once per colour.
@MainActor
enum MenuDotImage {
    private static var cache: [CategoryColor: NSImage] = [:]

    static func image(for color: CategoryColor) -> NSImage {
        if let cached = cache[color] { return cached }
        let size = NSSize(width: 10, height: 10)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor(color.color).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
        image.isTemplate = false
        cache[color] = image
        return image
    }

    private static var rowCache: [CategoryColor: NSImage] = [:]

    /// The row button's image: 16 × 16 pt, which is also its hit area (a borderless menu button is as big as its
    /// label), with the 7-pt mark centred.
    private static let rowImageSize = NSSize(width: 16, height: 16)
    private static let rowMarkRect = NSRect(x: 4.5, y: 4.5, width: 7, height: 7)

    /// A 7-pt dot for a row's category button. A borderless `Menu` draws only text and images in its label.
    static func rowDot(for color: CategoryColor) -> NSImage {
        if let cached = rowCache[color] { return cached }
        let image = NSImage(size: rowImageSize, flipped: false) { _ in
            NSColor(color.color).setFill()
            NSBezierPath(ovalIn: rowMarkRect).fill()
            return true
        }
        image.isTemplate = false
        rowCache[color] = image
        return image
    }

    /// An empty 7-pt circle for a row without a category; drawn per appearance.
    static let rowRing: NSImage = {
        let image = NSImage(size: rowImageSize, flipped: false) { _ in
            NSColor.tertiaryLabelColor.setStroke()
            let path = NSBezierPath(ovalIn: rowMarkRect.insetBy(dx: 0.5, dy: 0.5))
            path.lineWidth = 1
            path.stroke()
            return true
        }
        image.isTemplate = false
        return image
    }()
}
