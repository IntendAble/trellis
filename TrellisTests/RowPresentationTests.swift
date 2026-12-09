import SwiftUI
import XCTest
import TrellisDomain
@testable import Trellis

@MainActor
final class RowPresentationTests: XCTestCase {
    func test_prioritySymbol_matchesDesignSystem() {
        XCTAssertNil(PriorityMark.symbol(for: .none))
        XCTAssertEqual(PriorityMark.symbol(for: .low), "arrow.down")
        XCTAssertEqual(PriorityMark.symbol(for: .medium), "minus")
        XCTAssertEqual(PriorityMark.symbol(for: .high), "exclamationmark")
        XCTAssertEqual(PriorityMark.symbol(for: .urgent), "exclamationmark.2")
    }

    func test_priorityLabel_namesLevel() {
        XCTAssertNil(PriorityMark.label(for: .none))
        XCTAssertEqual(PriorityMark.label(for: .low), "Low priority")
        XCTAssertEqual(PriorityMark.label(for: .urgent), "Urgent priority")
    }

    func test_categoryColor_mapsEveryCaseToSystemColor() {
        let expected: [CategoryColor: Color] = [
            .gray: .gray, .red: .red, .orange: .orange, .yellow: .yellow, .green: .green, .mint: .mint,
            .teal: .teal, .blue: .blue, .indigo: .indigo, .purple: .purple, .pink: .pink, .brown: .brown,
        ]
        XCTAssertEqual(expected.count, CategoryColor.allCases.count)
        for color in CategoryColor.allCases {
            XCTAssertEqual(color.color, expected[color], "\(color)")
        }
    }

    func test_accessibilityValue_includesPriorityAndCategory() {
        let now = Date(timeIntervalSince1970: 0)
        let work = TrellisDomain.Category(name: "Work", symbolName: "briefcase", color: .indigo, createdAt: now, updatedAt: now)
        let task = TaskItem(title: "T", priority: .high, categoryID: work.id, createdAt: now, updatedAt: now)
        XCTAssertEqual(
            TaskRowView.accessibilityValue(task: task, progress: nil, depth: 1, category: work),
            "Not completed, High priority, Work"
        )
        let plain = TaskItem(title: "P", isCompleted: true, createdAt: now, updatedAt: now)
        XCTAssertEqual(
            TaskRowView.accessibilityValue(task: plain, progress: TaskProgress(completed: 1, total: 3), depth: 2, category: nil),
            "Completed, subtasks done: 1 of 3, level 2"
        )
    }

    func test_accessibilityValue_includesDueAndOverdue() {
        let now = Date(timeIntervalSince1970: 0)
        let task = TaskItem(title: "T", createdAt: now, updatedAt: now)
        XCTAssertEqual(
            TaskRowView.accessibilityValue(task: task, progress: nil, depth: 1, category: nil,
                                           dueDescription: "due 5 December 2026, overdue"),
            "Not completed, due 5 December 2026, overdue"
        )
    }

    func test_categoryButtonState_coversStylesHoverAndContextOnly() {
        typealias S = TaskRowView.CategoryButtonState
        func state(_ style: CategoryIndicatorStyle, category: Bool, hovered: Bool = false, selected: Bool = false,
                   contextOnly: Bool = false, editing: Bool = false) -> S {
            TaskRowView.categoryButtonState(style: style, hasCategory: category, isHovered: hovered,
                                            isSelected: selected, isContextOnly: contextOnly, isEditing: editing)
        }
        XCTAssertEqual(state(.trailingDot, category: true), .dot)
        XCTAssertEqual(state(.trailingDot, category: false), .hidden)
        XCTAssertEqual(state(.trailingDot, category: false, hovered: true), .empty)
        XCTAssertEqual(state(.trailingDot, category: false, selected: true), .empty)
        XCTAssertEqual(state(.checkbox, category: true), .hidden)
        XCTAssertEqual(state(.checkbox, category: true, selected: true), .dot)
        XCTAssertEqual(state(.leadingBar, category: false, hovered: true), .empty)
        XCTAssertEqual(state(.leadingBar, category: true, hovered: true), .dot)
        XCTAssertEqual(state(.trailingDot, category: true, hovered: true, contextOnly: true), .staticDot)
        XCTAssertEqual(state(.trailingDot, category: false, hovered: true, contextOnly: true), .hidden)
        XCTAssertEqual(state(.trailingDot, category: true, editing: true), .staticDot)
        XCTAssertEqual(state(.checkbox, category: true, selected: true, editing: true), .hidden)
    }

    /// A borderless menu button is as big as its label image, so the image carries the 16-pt hit area (spec).
    func test_categoryButton_hitAreaIsAtLeast16pt() {
        XCTAssertGreaterThanOrEqual(CategoryDot.columnWidth, 16)
        for image in [MenuDotImage.rowDot(for: .blue), MenuDotImage.rowRing] {
            XCTAssertGreaterThanOrEqual(image.size.width, 16)
            XCTAssertGreaterThanOrEqual(image.size.height, 16)
        }
    }
}
