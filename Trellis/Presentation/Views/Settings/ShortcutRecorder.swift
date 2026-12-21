import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Settings → General → "Open Trellis" (BC-KEY-2). Click, then press the combination; Escape cancels and Delete
/// clears. Keys are read only while recording, from this window's own events.
struct ShortcutRecorder: View {
    @Bindable var model: GlobalShortcutModel
    @State private var monitor: Any?
    @State private var needsModifier = false

    var body: some View {
        VStack(alignment: .trailing, spacing: Tokens.space1) {
            HStack(spacing: Tokens.space1) {
                Button {
                    model.isRecording ? stop() : start()
                } label: {
                    Text(label)
                        .monospacedDigit()
                        .frame(minWidth: 120)
                }
                .accessibilityHint(Text("Press a key combination with ⌘, ⌥ or ⌃. Escape cancels."))
                if model.shortcut != nil, !model.isRecording {
                    Button {
                        model.clear()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help(Text("Remove shortcut"))
                    .accessibilityLabel(Text("Remove shortcut"))
                }
            }
            if model.isRecording, needsModifier {
                Text("Include ⌘, ⌥ or ⌃.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .onDisappear { stop() }
    }

    private var label: String {
        if model.isRecording { return String(localized: "Type shortcut…") }
        return model.shortcut?.displayString ?? String(localized: "Record shortcut")
    }

    private func start() {
        needsModifier = false
        model.beginRecording()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handle(event)
            return nil
        }
    }

    private func stop() {
        removeMonitor()
        model.cancelRecording()
    }

    private func removeMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func handle(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if flags.isEmpty, Int(event.keyCode) == kVK_Escape {
            stop()
            return
        }
        if flags.isEmpty, [kVK_Delete, kVK_ForwardDelete].contains(Int(event.keyCode)) {
            removeMonitor()
            model.clear()
            return
        }
        guard let shortcut = GlobalShortcut(keyCode: event.keyCode, modifiers: event.modifierFlags,
                                            characters: event.characters(byApplyingModifiers: [])) else {
            needsModifier = true
            return
        }
        removeMonitor()
        model.set(shortcut)
    }
}
