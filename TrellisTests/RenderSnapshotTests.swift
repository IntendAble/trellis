import AppKit
import SwiftUI
import XCTest
import TrellisDomain
@testable import Trellis

/// Renders components to PNGs for visual review (not pixel comparison).
/// Output: $TMPDIR/TrellisRenders/<name>-<light|dark>.png
@MainActor
final class RenderSnapshotTests: XCTestCase {
    @FocusState private var focus: TaskListModel.FocusTarget?

    static let outputDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("TrellisRenders")

    static func render<V: View>(_ name: String, _ view: V, scheme: ColorScheme) throws -> NSImage {
        let content = view
            .frame(width: Tokens.popoverWidth)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.colorScheme, scheme)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        let image = try XCTUnwrap(renderer.nsImage, "render \(name)")
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let rep = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation)))
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try png.write(to: outputDirectory.appendingPathComponent("\(name)-\(scheme == .dark ? "dark" : "light").png"))
        return image
    }

    static func sampleRows() throws -> [VisibleRow] {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var tree = TaskTree(tasks: [])
        let launch = try tree.create(title: "Launch website", parentID: nil, now: t0).id
        let copy = try tree.create(title: "Write copy", parentID: launch, now: t0).id
        let pages = try tree.create(title: "Build pages", parentID: launch, now: t0).id
        try tree.create(title: "Home", parentID: pages, now: t0)
        try tree.create(title: "Pick domain", parentID: launch, now: t0)
        let trip = try tree.create(title: "Plan trip", parentID: nil, now: t0).id
        let flights = try tree.create(title: "Book flights", parentID: trip, now: t0).id
        try tree.create(title: "Pack", parentID: trip, now: t0)
        try tree.create(title: "Call Sam", parentID: nil, now: t0)
        try tree.setCompleted(copy, true, now: t0)
        try tree.setCompleted(flights, true, now: t0)
        var query = TaskQuery()
        query.expanded = [launch]
        return tree.visibleRows(query)
    }

    func test_render_componentsInLightAndDark() throws {
        let rows = try Self.sampleRows()
        let selectedID = rows[3].id
        for scheme in [ColorScheme.light, .dark] {
            let list = VStack(spacing: 0) {
                ForEach(rows) { row in
                    TaskRowView(row: row, isSelected: row.id == selectedID, isEditing: false, titleText: .constant(""), focus: self.$focus,
                                onToggle: {}, onCommitTitle: { _ in }, onCancelEdit: {}, onDisclosure: {})
                }
                DraftRowView(depth: 1, text: .constant(""), focus: $focus, onCommit: {}, onCancel: {})
            }
            .overlay(alignment: .topLeading) {
                LatticeOverlay(segments: LatticeLayout.segments(for: rows),
                               rowFrames: Dictionary(uniqueKeysWithValues: rows.indices.map {
                                   ($0, CGRect(x: 0, y: CGFloat($0) * Tokens.rowHeight, width: Tokens.popoverWidth, height: Tokens.rowHeight))
                               }),
                               rowDepths: rows.map(\.depth))
            }
            .padding(.vertical, Tokens.space2)
            for (name, view) in [
                ("rows", AnyView(list)),
                ("empty", AnyView(EmptyStateView().padding(.vertical, 40))),
                ("delete-bar", AnyView(DeleteConfirmationBar(
                    pending: .init(id: UUID(), title: "Plan trip", descendantCount: 6), onConfirm: {}, onCancel: {}))),
                ("error-banner", AnyView(ErrorBanner(message: "Couldn't save your last change. Trellis reloaded your saved tasks.", onDismiss: {}))),
                ("notes", AnyView(NotesEditor(text: .constant("Ask Dana about the hero image."), focus: $focus, taskID: UUID(), onDone: {}))),
            ] {
                let image = try Self.render(name, view, scheme: scheme)
                XCTAssertGreaterThanOrEqual(image.size.width, Tokens.popoverWidth)
            }
        }
    }
}

@MainActor
final class PopoverRenderTests: XCTestCase {
    func test_render_popoverEmptyAndPopulated() async throws {
        let empty = await StoreFixture()
        let populated = await StoreFixture()
        let launch = await populated.add("Launch website")
        let copy = await populated.add("Write copy", under: launch)
        let pages = await populated.add("Build pages", under: launch)
        await populated.add("Home", under: pages)
        await populated.add("Pick domain", under: launch)
        let trip = await populated.add("Plan trip")
        await populated.add("Book flights", under: trip)
        await populated.add("Call Sam")
        populated.store.mutateTasks { tree, now in try tree.setCompleted(copy, true, now: now) }
        let model = populated.makeModel()
        model.setExpanded(launch, true)
        model.select(pages)

        for scheme in [ColorScheme.light, .dark] {
            for (name, fixture, listModel) in [("popover-empty", empty, empty.makeModel()), ("popover", populated, model)] {
                let view = MenuBarContent(bootstrap: .ready(fixture.store), listModel: listModel)
                let image = try RenderSnapshotTests.render(name, view, scheme: scheme)
                XCTAssertGreaterThanOrEqual(image.size.width, Tokens.popoverWidth)
            }
        }
    }
}
