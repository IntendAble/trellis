import AppKit
import SwiftUI

/// Settings → General → Accent colour (BC-SET-1). Colours selection, checkboxes, progress and the lattice's growth.
/// System (the default) keeps the Mac's accent colour for selection and Trellis green for progress.
enum AccentTheme: String, CaseIterable, Sendable {
    case system, green, blue, purple, pink, orange, graphite

    static func load(_ defaults: UserDefaults) -> AccentTheme {
        defaults.string(forKey: SettingsKeys.accentTheme).flatMap(Self.init(rawValue:)) ?? .system
    }

    var title: String {
        switch self {
        case .system: String(localized: "System")
        case .green: String(localized: "Green", comment: "Accent colour")
        case .blue: String(localized: "Blue", comment: "Accent colour")
        case .purple: String(localized: "Purple", comment: "Accent colour")
        case .pink: String(localized: "Pink", comment: "Accent colour")
        case .orange: String(localized: "Orange", comment: "Accent colour")
        case .graphite: String(localized: "Graphite", comment: "Accent colour")
        }
    }

    /// Selection, checked checkboxes, open-editor icons and active filters.
    var accent: Color {
        switch self {
        case .system: Color.accentColor
        default: Self.dynamic(light: lightHex, dark: darkHex)
        }
    }

    /// Progress rings, the lattice's completed branches, the header icon and the walkthrough.
    var growth: Color {
        switch self {
        case .system: Color("Growth")
        default: accent
        }
    }

    /// Light and dark values; green is the Growth asset's. Each keeps at least 3:1 against the popover background.
    private var lightHex: UInt32 {
        switch self {
        case .system, .green: 0x3F7D58
        case .blue: 0x2F6FB5
        case .purple: 0x7A4FB0
        case .pink: 0xB04A7A
        case .orange: 0xB0601C
        case .graphite: 0x5E6268
        }
    }

    private var darkHex: UInt32 {
        switch self {
        case .system, .green: 0x6FBF8E
        case .blue: 0x6FA8E8
        case .purple: 0xB392E6
        case .pink: 0xE890B8
        case .orange: 0xF0A060
        case .graphite: 0xA3A8AF
        }
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return color(isDark ? dark : light)
        })
    }

    private static func color(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// Settings → General → Row density (BC-SET-1). Only the row height changes; text size, indent and columns stay.
enum RowDensity: String, CaseIterable, Sendable {
    case compact, standard, roomy

    static func load(_ defaults: UserDefaults) -> RowDensity {
        defaults.string(forKey: SettingsKeys.rowDensity).flatMap(Self.init(rawValue:)) ?? .standard
    }

    var title: String {
        switch self {
        case .compact: String(localized: "Compact", comment: "Row density")
        case .standard: String(localized: "Standard", comment: "Row density")
        case .roomy: String(localized: "Roomy", comment: "Row density")
        }
    }

    var rowHeight: CGFloat {
        switch self {
        case .compact: 24
        case .standard: Tokens.rowHeight
        case .roomy: 34
        }
    }
}

/// The look chosen in Settings → General, handed to popover views through the environment.
struct Theme: Equatable, Sendable {
    var accentTheme: AccentTheme = .system
    var density: RowDensity = .standard

    var accent: Color { accentTheme.accent }
    var growth: Color { accentTheme.growth }
    var rowHeight: CGFloat { density.rowHeight }

    static func load(_ defaults: UserDefaults) -> Theme {
        Theme(accentTheme: .load(defaults), density: .load(defaults))
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme()
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}
