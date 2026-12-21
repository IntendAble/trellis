import Carbon.HIToolbox

/// Registers one system-wide key combination. Abstracted so `GlobalShortcutModel` can be tested without Carbon.
@MainActor
protocol HotKeyRegistering: AnyObject {
    /// Called on the main thread each time the registered combination is pressed.
    var onPress: (@MainActor () -> Void)? { get set }
    /// Replaces any earlier registration. False when macOS refuses it (another app holds the combination).
    func register(_ shortcut: GlobalShortcut) -> Bool
    func unregister()
}

/// `RegisterEventHotKey`: works from any app without Accessibility or Input Monitoring permission, and only ever
/// sees the registered combination, never other keystrokes.
@MainActor
final class CarbonHotKeyRegistrar: HotKeyRegistering {
    var onPress: (@MainActor () -> Void)?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private static let signature: OSType = 0x5452_4C53 // "TRLS"

    func register(_ shortcut: GlobalShortcut) -> Bool {
        unregister()
        installHandlerIfNeeded()
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: Self.signature, id: 1)
        let status = RegisterEventHotKey(UInt32(shortcut.keyCode), shortcut.carbonModifiers, id,
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else { return false }
        hotKey = ref
        return true
    }

    func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
    }

    private func installHandlerIfNeeded() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            // Carbon delivers hot key events on the main thread's run loop.
            MainActor.assumeIsolated {
                Unmanaged<CarbonHotKeyRegistrar>.fromOpaque(context).takeUnretainedValue().onPress?()
            }
            return noErr
        }, 1, &spec, context, &handler)
    }
}
