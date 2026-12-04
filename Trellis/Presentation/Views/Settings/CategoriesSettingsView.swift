import SwiftUI
import TrellisDomain

/// Settings → Categories (UI_DESIGN_SYSTEM §4): reorder by drag, colour, icon, inline rename, add and delete.
struct CategoriesSettingsView: View {
    @State var model: CategoriesSettingsModel
    @State private var selection: UUID?
    @State private var pendingDelete: TrellisDomain.Category?

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space2) {
            List(selection: $selection) {
                ForEach(model.categories) { category in
                    CategorySettingsRow(category: category, model: model)
                        .tag(category.id)
                }
                .onMove { model.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: false))

            HStack(spacing: 0) {
                Button {
                    selection = model.add()
                } label: {
                    Image(systemName: "plus").frame(width: 24, height: 20)
                }
                .help(Text("New category"))
                .accessibilityLabel(Text("New category"))
                Button {
                    pendingDelete = selection.flatMap { model.store.catalog.category($0) }
                } label: {
                    Image(systemName: "minus").frame(width: 24, height: 20)
                }
                .disabled(selection == nil)
                .help(Text("Delete category…"))
                .accessibilityLabel(Text("Delete category…"))
                Spacer()
            }
            .buttonStyle(.borderless)

            if let error = model.errorMessage {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
        .padding(Tokens.space4)
        .confirmationDialog(
            pendingDelete.map { Text("Delete \"\($0.name)\"?") } ?? Text(""),
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { category in
            Button("Delete", role: .destructive) {
                model.delete(category.id)
                selection = nil
            }
            Button("Cancel", role: .cancel) {}
        } message: { category in
            let count = model.assignedTaskCount(category.id)
            if count > 0 {
                Text("\(count) tasks will become uncategorized.")
            }
        }
    }
}

/// One category: colour, icon, and its name as an editable field.
private struct CategorySettingsRow: View {
    let category: TrellisDomain.Category
    let model: CategoriesSettingsModel
    @State private var name = ""
    @State private var showsColors = false
    @State private var showsSymbols = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        HStack(spacing: Tokens.space2) {
            Button { showsColors = true } label: {
                CategoryDot(color: category.color, size: 12)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Text("Color"))
            .accessibilityLabel(Text("Color: \(category.color.rawValue.capitalized)"))
            .popover(isPresented: $showsColors, arrowEdge: .bottom) {
                CategoryColorPicker(selected: category.color) { color in
                    model.setColor(category.id, color)
                    showsColors = false
                }
            }

            Button { showsSymbols = true } label: {
                Image(systemName: category.symbolName)
                    .foregroundStyle(category.color.color)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Text("Icon"))
            .accessibilityLabel(Text("Icon"))
            .popover(isPresented: $showsSymbols, arrowEdge: .bottom) {
                SymbolPicker(selected: category.symbolName, tint: category.color.color) { symbol in
                    model.setSymbol(category.id, symbol)
                    showsSymbols = false
                }
            }

            TextField("Name", text: $name)
                .textFieldStyle(.plain)
                .focused($nameFocused)
                .onSubmit(commit)
                .onChange(of: nameFocused) { _, focused in if !focused { commit() } }
        }
        .onAppear { name = category.name }
        .onChange(of: category.name) { _, stored in name = stored }
    }

    /// Saves the name, or puts the stored name back when it was refused.
    private func commit() {
        guard name != category.name else { return }
        if !model.rename(category.id, to: name) { name = category.name }
    }
}
