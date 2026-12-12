import Foundation
import Observation

/// Settings → General → "Open Trellis" (BC-KEY-2): the saved global shortcut and its registration.
@MainActor
@Observable
final class GlobalShortcutModel {
    private(set) var shortcut: GlobalShortcut?
    /// Shown under the recorder when macOS refused a shortcut.
    private(set) var errorMessage: String?
    /// While recording, the saved shortcut is released so pressing it again can be recorded.
    private(set) var isRecording = false

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let registrar: HotKeyRegistering

    init(defaults: UserDefaults, registrar: HotKeyRegistering, onPress: @escaping @MainActor () -> Void) {
        self.defaults = defaults
        self.registrar = registrar
        registrar.onPress = onPress
        shortcut = GlobalShortcut.load(defaults)
    }

    /// Registers the saved shortcut at launch. A refusal keeps it saved and explains in Settings.
    func start() {
        guard let shortcut else { return }
        if !registrar.register(shortcut) {
            errorMessage = Self.inUseMessage(shortcut)
        }
    }

    /// Saves and registers `new`. If macOS refuses it, the previous shortcut stays in effect.
    func set(_ new: GlobalShortcut) {
        isRecording = false
        if registrar.register(new) {
            shortcut = new
            new.save(defaults)
            errorMessage = nil
        } else {
            errorMessage = Self.inUseMessage(new)
            if let shortcut { _ = registrar.register(shortcut) }
        }
    }

    func clear() {
        isRecording = false
        registrar.unregister()
        shortcut = nil
        defaults.removeObject(forKey: SettingsKeys.globalShortcut)
        errorMessage = nil
    }

    func beginRecording() {
        guard !isRecording else { return }
        isRecording = true
        registrar.unregister()
    }

    /// Ends recording without a change (Escape, clicking away, closing Settings).
    func cancelRecording() {
        guard isRecording else { return }
        isRecording = false
        if let shortcut, !registrar.register(shortcut) {
            errorMessage = Self.inUseMessage(shortcut)
        }
    }

    private static func inUseMessage(_ shortcut: GlobalShortcut) -> String {
        String(localized: "\(shortcut.displayString) is used by another app. Choose another shortcut.",
               comment: "The argument is a key combination such as ⌃⌥T")
    }
}
