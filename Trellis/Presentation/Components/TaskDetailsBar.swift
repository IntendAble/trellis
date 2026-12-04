import SwiftUI
import TrellisDomain

/// Priority and category of the task whose notes are open, shown under the notes box.
struct TaskDetailsBar: View {
    let task: TaskItem
    let category: TrellisDomain.Category?
    let categories: [TrellisDomain.Category]
    let onPriority: (TaskPriority) -> Void
    let onCategory: (UUID?) -> Void

    var body: some View {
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
        .menuStyle(.borderlessButton)
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.trailing, Tokens.space3)
        .padding(.bottom, Tokens.space1)
    }
}
