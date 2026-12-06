import Foundation
import Observation
import OSLog
import ServiceManagement

enum LoginItemStatus: Sendable {
    case notRegistered, enabled, requiresApproval, notFound
}

/// The app's login item. `SystemLoginItem` in the app; a fake in tests.
@MainActor
protocol LoginItemClient: AnyObject {
    var status: LoginItemStatus { get }
    func register() throws
    func unregister() throws
    func openSystemSettings()
}

@MainActor
final class SystemLoginItem: LoginItemClient {
    var status: LoginItemStatus {
        switch SMAppService.mainApp.status {
        case .enabled: .enabled
        case .requiresApproval: .requiresApproval
        case .notFound: .notFound
        case .notRegistered: .notRegistered
        @unknown default: .notRegistered
        }
    }

    func register() throws { try SMAppService.mainApp.register() }
    func unregister() throws { try SMAppService.mainApp.unregister() }
    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}

/// Settings → General → "Open at login". The switch shows what macOS reports, not a stored preference.
@MainActor
@Observable
final class LaunchAtLoginModel {
    @ObservationIgnored private let client: LoginItemClient
    private(set) var status: LoginItemStatus
    private(set) var errorMessage: String?

    private static let log = Logger(subsystem: "app.trellis", category: "login-item")

    init(client: LoginItemClient) {
        self.client = client
        status = client.status
    }

    /// On while registered, including while macOS waits for the user's approval.
    var isEnabled: Bool { status == .enabled || status == .requiresApproval }
    var needsApproval: Bool { status == .requiresApproval }

    func refresh() {
        status = client.status
    }

    func setEnabled(_ enabled: Bool) {
        errorMessage = nil
        do {
            if enabled { try client.register() } else { try client.unregister() }
        } catch {
            Self.log.error("Login item change failed: \(String(describing: type(of: error)), privacy: .public)")
            errorMessage = enabled
                ? String(localized: "Couldn't turn on Open at login. Add Trellis in System Settings → General → Login Items instead.")
                : String(localized: "Couldn't turn off Open at login. Remove Trellis in System Settings → General → Login Items instead.")
        }
        refresh()
    }

    func openSystemSettings() {
        client.openSystemSettings()
    }
}
