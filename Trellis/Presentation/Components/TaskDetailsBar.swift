import SwiftUI
import TrellisDomain

/// Priority and category of the task whose notes are open, shown under the notes box.
struct TaskDetailsBar: View {
    let task: TaskItem
    let category: TrellisDomain.Category?
    let categories: [TrellisDomain.Category]
    let onPriority: (TaskPriority) -> Void
    let onCategory: (UUID?) -> Void
    var onPin: () -> Void = {}
    var onHide: () -> Void = {}
    /// Context-only rows can't be pinned or hidden (BC-PIN-1, BC-HIDE-1).
    var isContextOnly = false

    var body: some View {
        // Two lines: the menus fill the first at deep levels, so Pin and Hide get their own.
        VStack(alignment: .leading, spacing: Tokens.space1) {
            attributes
            HStack(spacing: Tokens.space3) {
                Button(task.isPinned ? "Unpin" : "Pin", systemImage: task.isPinned ? "pin.slash" : "pin", action: onPin)
                Button("Hide", systemImage: "eye.slash", action: onHide)
            }
            .buttonStyle(.borderless)
            .labelStyle(.titleAndIcon)
            .disabled(isContextOnly)
        }
        .menuStyle(.borderlessButton)
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.trailing, Tokens.space3)
        .padding(.bottom, Tokens.space1)
    }

    private var attributes: some View {
        HStack(spacing: Tokens.space3) {
            Menu {
                PriorityMenuContent(current: task.priority, onPick: onPriority)
            } label: {
                Text("Priority: \(PriorityMenuContent.title(for: task.priority))")
            }
            .fixedSize()

            HStack(spacing: Tokens.space1) {
                if let category {
                    CategoryDot(color: category.color)
                }
                Menu {
                    CategoryMenuContent(categories: categories, current: task.categoryID, onPick: onCategory)
                } label: {
                    Text("Category: \(category?.name ?? String(localized: "No category"))")
                }
                .fixedSize()
            }
            Spacer(minLength: 0)
        }
    }
}
