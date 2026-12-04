import SwiftUI
import TrellisDomain

/// Grid of curated SF Symbols for a category's icon.
struct SymbolPicker: View {
    let selected: String
    let tint: Color
    let onPick: (String) -> Void

    private let columns = Array(repeating: GridItem(.fixed(28), spacing: Tokens.space1), count: 8)

    var body: some View {
        LazyVGrid(columns: columns, spacing: Tokens.space1) {
            ForEach(CategoriesSettingsModel.curatedSymbols, id: \.self) { name in
                Button { onPick(name) } label: {
                    Image(systemName: name)
                        .font(.system(size: 13))
                        .foregroundStyle(name == selected ? AnyShapeStyle(tint) : AnyShapeStyle(.secondary))
                        .frame(width: 28, height: 28)
                        .background {
                            if name == selected {
                                RoundedRectangle(cornerRadius: Tokens.selectionRadius).fill(tint.opacity(0.18))
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(name))
                .accessibilityAddTraits(name == selected ? .isSelected : [])
            }
        }
        .padding(Tokens.space2)
    }
}

/// The 12 category colours as Finder-style circles.
struct CategoryColorPicker: View {
    let selected: CategoryColor
    let onPick: (CategoryColor) -> Void

    var body: some View {
        HStack(spacing: Tokens.space1 + 2) {
            ForEach(CategoryColor.allCases, id: \.self) { color in
                Button { onPick(color) } label: {
                    ZStack {
                        CategoryDot(color: color, size: 16)
                        if color == selected {
                            Circle().strokeBorder(Color.primary.opacity(0.6), lineWidth: 2).frame(width: 22, height: 22)
                        }
                    }
                    .frame(width: 22, height: 22)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(Text(color.rawValue.capitalized))
                .accessibilityLabel(Text(color.rawValue.capitalized))
                .accessibilityAddTraits(color == selected ? .isSelected : [])
            }
        }
        .padding(Tokens.space2)
    }
}
