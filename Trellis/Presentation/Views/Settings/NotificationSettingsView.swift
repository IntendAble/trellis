import AppKit
import SwiftUI
import TrellisDomain

/// Settings → Notifications: reminder rules shared by every task with a due date.
struct NotificationSettingsView: View {
    @Bindable var model: NotificationSettingsModel

    var body: some View {
        Form {
            Section {
                Toggle("Reminders", isOn: $model.prefs.rules.isEnabled)
                ForEach(0..<NotificationPreferences.slotCount, id: \.self) { slot in
                    Picker("Reminder \(slot + 1)", selection: $model.prefs.rules.offsets[slot]) {
                        ForEach(NotificationSettingsModel.offsetChoices, id: \.self) { offset in
                            Text(NotificationSettingsModel.title(for: offset)).tag(offset)
                        }
                    }
                    .disabled(!model.prefs.rules.isEnabled)
                }
                DatePicker("Date-only tasks remind at",
                           selection: Binding(get: { model.dateOnlyTime() }, set: { model.setDateOnlyTime($0) }),
                           displayedComponents: .hourAndMinute)
                    .disabled(!model.prefs.rules.isEnabled)
            }
            Section {
                HStack {
                    Picker("Sound", selection: $model.prefs.sound) {
                        ForEach(ReminderSound.allCases, id: \.self) { sound in
                            Text(NotificationSettingsModel.title(for: sound)).tag(sound)
                        }
                    }
                    Button {
                        Self.play(model.prefs.sound)
                    } label: {
                        Image(systemName: "play.fill")
                    }
                    .buttonStyle(.borderless)
                    .disabled(model.prefs.sound == .none)
                    .help(Text("Play sound"))
                    .accessibilityLabel(Text("Play sound"))
                }
                Toggle("Show task titles in notifications", isOn: $model.prefs.showTitles)
                Text("Notifications can appear on the lock screen. When titles are off, they say “A task is due”.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .disabled(!model.prefs.rules.isEnabled)
            Section {
                permissionRow
            }
        }
        .formStyle(.grouped)
        .task {
            model.reload()
            await model.refreshAuthorization()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.refreshAuthorization() }
        }
    }

    @ViewBuilder
    private var permissionRow: some View {
        switch model.authorization {
        case .allowed?:
            LabeledContent("Permission", value: String(localized: "Allowed"))
        case .denied?:
            LabeledContent("Permission") {
                HStack {
                    Text("Not allowed")
                    Button("Open System Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
        case .notDetermined?:
            LabeledContent("Permission", value: String(localized: "Trellis asks the first time you set a due date."))
        case nil:
            LabeledContent("Permission", value: String(localized: "Unavailable"))
        }
    }

    private static func play(_ sound: ReminderSound) {
        if let name = sound.fileName,
           let url = Bundle.main.url(forResource: (name as NSString).deletingPathExtension, withExtension: "wav") {
            NSSound(contentsOf: url, byReference: true)?.play()
        } else if sound == .standard {
            NSSound.beep()
        }
    }
}
