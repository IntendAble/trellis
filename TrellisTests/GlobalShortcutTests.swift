import AppKit
import Carbon.HIToolbox
import XCTest
@testable import Trellis

@MainActor
final class GlobalShortcutTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let name = "GlobalShortcutTests.\(UUID().uuidString)"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: name) }
        return UserDefaults(suiteName: name)!
    }

    private func shortcut(_ keyCode: Int = kVK_ANSI_T, _ flags: NSEvent.ModifierFlags = [.control, .option],
                          _ characters: String? = "t") -> GlobalShortcut? {
        GlobalShortcut(keyCode: UInt16(keyCode), modifiers: flags, characters: characters)
    }

    // MARK: GlobalShortcut

    func test_shortcut_needsCommandOptionOrControl() {
        XCTAssertNil(shortcut(kVK_ANSI_T, []))
        XCTAssertNil(shortcut(kVK_ANSI_T, [.shift]))
        XCTAssertNotNil(shortcut(kVK_ANSI_T, [.command]))
        XCTAssertNotNil(shortcut(kVK_ANSI_T, [.option]))
        XCTAssertNotNil(shortcut(kVK_ANSI_T, [.control]))
    }

    func test_shortcut_modifierKeyAloneIsRejected() {
        XCTAssertNil(shortcut(kVK_Command, [.command], ""))
        XCTAssertNil(shortcut(kVK_Option, [.option, .command], nil))
    }

    func test_shortcut_displayString_usesMacOrder() {
        XCTAssertEqual(shortcut(kVK_ANSI_T, [.command, .shift, .option, .control])?.displayString, "⌃⌥⇧⌘T")
        XCTAssertEqual(shortcut(kVK_Space, [.option], " ")?.displayString, "⌥" + String(localized: "Space"))
        XCTAssertEqual(shortcut(kVK_F5, [.command], nil)?.displayString, "⌘F5")
    }

    func test_shortcut_carbonModifiers() {
        XCTAssertEqual(shortcut(kVK_ANSI_T, [.command, .shift])?.carbonModifiers, UInt32(cmdKey | shiftKey))
        XCTAssertEqual(shortcut(kVK_ANSI_T, [.control, .option])?.carbonModifiers, UInt32(controlKey | optionKey))
    }

    func test_shortcut_savesAndLoads_ignoresGarbage() throws {
        let store = defaults()
        XCTAssertNil(GlobalShortcut.load(store))
        let saved = try XCTUnwrap(shortcut())
        saved.save(store)
        XCTAssertEqual(GlobalShortcut.load(store), saved)
        store.set(Data("nope".utf8), forKey: SettingsKeys.globalShortcut)
        XCTAssertNil(GlobalShortcut.load(store))
    }

    // MARK: GlobalShortcutModel

    func test_model_startRegistersSavedShortcut_pressTogglesPopover() throws {
        let store = defaults()
        let saved = try XCTUnwrap(shortcut())
        saved.save(store)
        let registrar = FakeRegistrar()
        var presses = 0
        let model = GlobalShortcutModel(defaults: store, registrar: registrar, onPress: { presses += 1 })
        model.start()
        XCTAssertEqual(registrar.registered, saved)
        registrar.onPress?()
        XCTAssertEqual(presses, 1)
    }

    func test_model_startWithNothingSaved_registersNothing() {
        let registrar = FakeRegistrar()
        GlobalShortcutModel(defaults: defaults(), registrar: registrar, onPress: {}).start()
        XCTAssertNil(registrar.registered)
        XCTAssertEqual(registrar.registerCalls, 0)
    }

    func test_model_set_savesAndRegisters() throws {
        let store = defaults()
        let registrar = FakeRegistrar()
        let model = GlobalShortcutModel(defaults: store, registrar: registrar, onPress: {})
        let new = try XCTUnwrap(shortcut())
        model.beginRecording()
        model.set(new)
        XCTAssertEqual(model.shortcut, new)
        XCTAssertFalse(model.isRecording)
        XCTAssertEqual(registrar.registered, new)
        XCTAssertEqual(GlobalShortcut.load(store), new)
        XCTAssertNil(model.errorMessage)
    }

    func test_model_setRefused_keepsPreviousAndExplains() throws {
        let store = defaults()
        let old = try XCTUnwrap(shortcut())
        old.save(store)
        let registrar = FakeRegistrar()
        let model = GlobalShortcutModel(defaults: store, registrar: registrar, onPress: {})
        model.start()
        let taken = try XCTUnwrap(shortcut(kVK_Space, [.command], " "))
        registrar.refused = [taken]
        model.set(taken)
        XCTAssertEqual(model.shortcut, old)
        XCTAssertEqual(registrar.registered, old, "the previous shortcut keeps working")
        XCTAssertEqual(GlobalShortcut.load(store), old)
        let message = try XCTUnwrap(model.errorMessage)
        XCTAssertTrue(message.contains(taken.displayString), message)
    }

    func test_model_startRefused_keepsShortcutSaved_explains() throws {
        let store = defaults()
        let saved = try XCTUnwrap(shortcut())
        saved.save(store)
        let registrar = FakeRegistrar()
        registrar.refused = [saved]
        let model = GlobalShortcutModel(defaults: store, registrar: registrar, onPress: {})
        model.start()
        XCTAssertEqual(model.shortcut, saved)
        XCTAssertNotNil(model.errorMessage)
    }

    func test_model_clear_unregistersAndForgets() throws {
        let store = defaults()
        try XCTUnwrap(shortcut()).save(store)
        let registrar = FakeRegistrar()
        let model = GlobalShortcutModel(defaults: store, registrar: registrar, onPress: {})
        model.start()
        model.clear()
        XCTAssertNil(model.shortcut)
        XCTAssertNil(registrar.registered)
        XCTAssertNil(store.data(forKey: SettingsKeys.globalShortcut))
    }

    func test_model_recording_releasesShortcut_cancelRestoresIt() throws {
        let store = defaults()
        let saved = try XCTUnwrap(shortcut())
        saved.save(store)
        let registrar = FakeRegistrar()
        let model = GlobalShortcutModel(defaults: store, registrar: registrar, onPress: {})
        model.start()
        model.beginRecording()
        XCTAssertTrue(model.isRecording)
        XCTAssertNil(registrar.registered, "pressing the current shortcut reaches the recorder")
        model.cancelRecording()
        XCTAssertFalse(model.isRecording)
        XCTAssertEqual(registrar.registered, saved)
    }
}

@MainActor
private final class FakeRegistrar: HotKeyRegistering {
    var onPress: (@MainActor () -> Void)?
    var registered: GlobalShortcut?
    var refused: [GlobalShortcut] = []
    var registerCalls = 0

    func register(_ shortcut: GlobalShortcut) -> Bool {
        registerCalls += 1
        registered = nil
        guard !refused.contains(shortcut) else { return false }
        registered = shortcut
        return true
    }

    func unregister() { registered = nil }
}
