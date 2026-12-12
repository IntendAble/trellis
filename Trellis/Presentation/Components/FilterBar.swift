import SwiftUI
import TrellisDomain

/// Category chips and the filter and sort menu (BC-FILTER-*, BC-SORT-1).
struct FilterBar: View {
    @Environment(\.theme) private var theme
    let model: TaskListModel

    var body: some View {
        HStack(spacing: Tokens.space2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.space1) {
                    chip(Text("All"), symbol: nil, color: nil, filter: .all)
                    ForEach(model.categories) { category in
                        chip(Text(category.name), symbol: category.symbolName, color: category.color.color,
                             filter: .category(category.id))
                    }
                    chip(Text("No category"), symbol: nil, color: nil, filter: .uncategorized)
                }
                .padding(.horizontal, Tokens.space3)
            }
            // Fade the trailing edge so a clipped chip reads as "scroll for more".
            .mask {
                HStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: Tokens.space4)
                }
            }
            menu
                .padding(.trailing, Tokens.space3)
        }
        .padding(.bottom, Tokens.space2)
    }

    private func chip(_ title: Text, symbol: String?, color: Color?, filter: CategoryFilter) -> some View {
        let isSelected = model.activeFilters.category == filter
        return Button { model.setCategoryFilter(filter) } label: {
            HStack(spacing: 3) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.caption2)
                        .foregroundStyle(isSelected ? AnyShapeStyle(theme.accent) : AnyShapeStyle(color ?? .secondary))
                }
                title
            }
            .font(.callout)
            .foregroundStyle(isSelected ? AnyShapeStyle(theme.accent) : AnyShapeStyle(.secondary))
            .padding(.horizontal, Tokens.space2)
            .padding(.vertical, 3)
            .background {
                Capsule().fill(isSelected ? theme.accent.opacity(0.15) : Color.clear)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Filled while a priority, completion or due filter is on (the chips show the category filter).
    private var menuIsActive: Bool {
        model.filters.minimumPriority != nil || model.filters.completion != .any || model.filters.dueOnly
    }

    private var menu: some View {
        Menu {
            Picker("Priority", selection: Binding(get: { model.filters.minimumPriority },
                                                  set: { model.setMinimumPriority($0) })) {
                Text("Any priority").tag(TaskPriority?.none)
                Text("Low and above").tag(TaskPriority?.some(.low))
                Text("Medium and above").tag(TaskPriority?.some(.medium))
                Text("High and above").tag(TaskPriority?.some(.high))
                Text("Urgent only").tag(TaskPriority?.some(.urgent))
            }
            Picker("Show", selection: Binding(get: { model.filters.completion }, set: { model.setCompletionFilter($0) })) {
                Text("All tasks").tag(CompletionFilter.any)
                Text("Open tasks").tag(CompletionFilter.open)
                Text("Completed tasks").tag(CompletionFilter.completed)
            }
            Toggle("Due today and overdue", isOn: Binding(get: { model.filters.dueOnly }, set: { model.setDueOnly($0) }))
            Divider()
            Picker("Sort by", selection: Binding(get: { model.sort }, set: { model.setSort($0) })) {
                ForEach(TaskSort.allCases, id: \.self) { sort in
                    Text(Self.title(for: sort)).tag(sort)
                }
            }
            if model.hasActiveFilters {
                Divider()
                Button("Clear filters") { model.clearFilters() }
            }
        } label: {
            Image(systemName: menuIsActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                .foregroundStyle(menuIsActive || model.sort != .custom ? AnyShapeStyle(theme.accent) : AnyShapeStyle(.secondary))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(Text("Filter and sort"))
        .accessibilityLabel(Text("Filter and sort"))
    }

    static func title(for sort: TaskSort) -> String {
        switch sort {
        case .custom: String(localized: "Custom order")
        case .priority: String(localized: "Priority")
        case .dueDate: String(localized: "Due date")
        case .created: String(localized: "Date created")
        case .updated: String(localized: "Date updated")
        case .alphabetical: String(localized: "Title")
        }
    }
}
