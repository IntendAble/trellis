import Foundation
@testable import Trellis

/// Records what the scheduler asks of the notification center. Main-actor only.
@MainActor
final class FakeNotificationCenter: NotificationCenterClient {
    var state: AuthorizationState = .allowed
    var pendingByID: [String: PendingReminder] = [:]
    var delivered: Set<String> = []
    /// Mimics a center that refuses requests until permission is granted.
    var failAddUnlessAllowed = false
    struct NotAllowed: Error {}
    private(set) var added: [String] = []
    private(set) var removed: [String] = []
    private(set) var removedDelivered: [String] = []
    private(set) var authorizationRequests = 0

    func resetLog() {
        added = []
        removed = []
        removedDelivered = []
    }

    func authorization() async -> AuthorizationState { state }

    func requestAuthorization() async -> Bool {
        authorizationRequests += 1
        state = .allowed
        return true
    }

    func pending() async -> [PendingReminder] {
        pendingByID.values.sorted { $0.id < $1.id }
    }

    func add(_ reminder: PendingReminder) async throws {
        if failAddUnlessAllowed, state != .allowed { throw NotAllowed() }
        added.append(reminder.id)
        pendingByID[reminder.id] = reminder
    }

    func removePending(_ ids: [String]) async {
        removed += ids
        for id in ids { pendingByID[id] = nil }
    }

    func deliveredIDs() async -> [String] { delivered.sorted() }

    func removeDelivered(_ ids: [String]) async {
        removedDelivered += ids
        delivered.subtract(ids)
    }
}
