import SwiftUI
import XCTest
@testable import Trellis

/// Raw key presses → list commands, including the macOS-specific characters SwiftUI doesn't name.
final class KeyMappingTests: XCTestCase {
    func test_keyMapping_shiftTabArrivesAsBacktabCharacter() {
        XCTAssertEqual(KeyMapping.command(key: KeyEquivalent("\u{19}"), characters: "\u{19}", modifiers: .shift), .shiftTab)
        XCTAssertEqual(KeyMapping.command(key: .tab, characters: "\t", modifiers: .shift), .shiftTab)
        XCTAssertEqual(KeyMapping.command(key: .tab, characters: "\t", modifiers: []), .tab)
    }

    func test_keyMapping_macBackspaceCharacterDeletes() {
        XCTAssertEqual(KeyMapping.command(key: KeyEquivalent("\u{7F}"), characters: "\u{7F}", modifiers: []), .delete)
        XCTAssertEqual(KeyMapping.command(key: .delete, characters: "", modifiers: []), .delete)
        XCTAssertEqual(KeyMapping.command(key: .deleteForward, characters: "", modifiers: []), .delete)
    }

    func test_keyMapping_unrelatedKeysIgnored() {
        XCTAssertNil(KeyMapping.command(key: KeyEquivalent("a"), characters: "a", modifiers: []))
    }
}

extension KeyMappingTests {
    func test_keyMapping_shiftArrowsMoveTask() {
        XCTAssertEqual(KeyMapping.command(key: .upArrow, characters: "", modifiers: .shift), .moveUp)
        XCTAssertEqual(KeyMapping.command(key: .downArrow, characters: "", modifiers: .shift), .moveDown)
        XCTAssertEqual(KeyMapping.command(key: .upArrow, characters: "", modifiers: []), .up)
    }
}
