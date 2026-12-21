import AppKit
import Carbon.HIToolbox

/// A key combination that opens or closes the popover from any app (BC-KEY-2). Needs ⌘, ⌥ or ⌃ so it never
/// swallows plain typing; ⇧ may be added.
struct GlobalShortcut: Codable, Equatable, Sendable {
    /// Hardware key code (`NSEvent.keyCode`).
    let keyCode: UInt16
    let command: Bool
    let option: Bool
    let control: Bool
    let shift: Bool
    /// The key's label when it was recorded, e.g. "T"; special keys use fixed symbols.
    let key: String

    /// Nil when there's no ⌘, ⌥ or ⌃, or the key is a modifier on its own.
    init?(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, characters: String?) {
        let flags = modifiers.intersection(.deviceIndependentFlagsMask)
        let command = flags.contains(.command), option = flags.contains(.option), control = flags.contains(.control)
        guard command || option || control else { return nil }
        guard let key = Self.symbol(for: keyCode) ?? Self.label(characters), !key.isEmpty else { return nil }
        self.keyCode = keyCode
        self.command = command
        self.option = option
        self.control = control
        self.shift = flags.contains(.shift)
        self.key = key
    }

    /// Mac order: ⌃⌥⇧⌘ then the key.
    var displayString: String {
        (control ? "⌃" : "") + (option ? "⌥" : "") + (shift ? "⇧" : "") + (command ? "⌘" : "") + key
    }

    /// Modifier mask for `RegisterEventHotKey`.
    var carbonModifiers: UInt32 {
        var mask = 0
        if command { mask |= cmdKey }
        if option { mask |= optionKey }
        if control { mask |= controlKey }
        if shift { mask |= shiftKey }
        return UInt32(mask)
    }

    static func load(_ defaults: UserDefaults) -> GlobalShortcut? {
        defaults.data(forKey: SettingsKeys.globalShortcut).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }

    func save(_ defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(self), forKey: SettingsKeys.globalShortcut)
    }

    private static func label(_ characters: String?) -> String? {
        guard let text = characters?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
              text.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else { return nil }
        return text.uppercased()
    }

    private static func symbol(for keyCode: UInt16) -> String? {
        switch Int(keyCode) {
        case kVK_Space: String(localized: "Space", comment: "Key name (space bar)")
        case kVK_Return: "↩"
        case kVK_Tab: "⇥"
        case kVK_Delete: "⌫"
        case kVK_ForwardDelete: "⌦"
        case kVK_Escape: "⎋"
        case kVK_LeftArrow: "←"
        case kVK_RightArrow: "→"
        case kVK_UpArrow: "↑"
        case kVK_DownArrow: "↓"
        case kVK_Home: "↖"
        case kVK_End: "↘"
        case kVK_PageUp: "⇞"
        case kVK_PageDown: "⇟"
        case kVK_F1: "F1"
        case kVK_F2: "F2"
        case kVK_F3: "F3"
        case kVK_F4: "F4"
        case kVK_F5: "F5"
        case kVK_F6: "F6"
        case kVK_F7: "F7"
        case kVK_F8: "F8"
        case kVK_F9: "F9"
        case kVK_F10: "F10"
        case kVK_F11: "F11"
        case kVK_F12: "F12"
        case kVK_Command, kVK_RightCommand, kVK_Option, kVK_RightOption, kVK_Control, kVK_RightControl,
             kVK_Shift, kVK_RightShift, kVK_CapsLock, kVK_Function: ""
        default: nil
        }
    }
}
