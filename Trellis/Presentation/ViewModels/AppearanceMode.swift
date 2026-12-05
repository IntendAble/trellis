import AppKit

/// Settings → General → Appearance.
enum AppearanceMode: String, CaseIterable, Sendable {
    case system, light, dark

    static func load(_ defaults: UserDefaults) -> AppearanceMode {
        defaults.string(forKey: SettingsKeys.appearance).flatMap(Self.init(rawValue:)) ?? .system
    }

    /// Nil follows the Mac's appearance.
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    var title: String {
        switch self {
        case .system: String(localized: "System")
        case .light: String(localized: "Light")
        case .dark: String(localized: "Dark")
        }
    }

    /// Applies to the popover and the Settings window.
    @MainActor
    func apply() {
        NSApp.appearance = nsAppearance
    }
}
