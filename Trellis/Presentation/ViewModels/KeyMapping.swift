import SwiftUI

/// Turns raw key presses into list commands. macOS delivers some keys as characters SwiftUI doesn't
/// name: Shift+Tab arrives as back-tab (U+0019) and the backspace key as DEL (U+007F).
enum KeyMapping {
    static func command(key: KeyEquivalent, characters: String, modifiers: EventModifiers) -> TaskListModel.KeyCommand? {
        if characters == "\u{19}" || key.character == "\u{19}" { return .shiftTab }
        if characters == "\u{7F}" || key.character == "\u{7F}" { return .delete }
        switch key {
        case .upArrow: return modifiers.contains(.shift) ? .moveUp : .up
        case .downArrow: return modifiers.contains(.shift) ? .moveDown : .down
        case .leftArrow: return .left
        case .rightArrow: return .right
        case .space: return .space
        case .tab: return modifiers.contains(.shift) ? .shiftTab : .tab
        case .return: return .returnKey
        case .delete, .deleteForward: return .delete
        case .escape: return .escape
        default: return nil
        }
    }
}
