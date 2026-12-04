import Foundation
import OSLog
import TrellisPersistence

private let logger = Logger(subsystem: "app.trellis", category: "Bootstrap")

/// Composition root: builds storage and the store, or reports why it couldn't.
enum AppBootstrap {
    case ready(TaskStore)
    case failed(message: String, storeURL: URL)

    /// The store when ready; nil after a launch failure.
    var store: TaskStore? {
        if case .ready(let store) = self { return store }
        return nil
    }

    /// Never deletes, moves or recreates an existing store file.
    @MainActor
    static func make(
        storeURL: URL = PersistenceStack.defaultStoreURL,
        defaults: UserDefaults = .standard
    ) -> AppBootstrap {
        do {
            let container = try PersistenceStack.makeContainer(storeURL: storeURL)
            let repository = SwiftDataStore(modelContainer: container)
            return .ready(TaskStore(tasks: repository, categories: repository, defaults: defaults))
        } catch {
            logger.error("Opening the store failed: \(String(describing: type(of: error)), privacy: .public)")
            return .failed(message: String(localized: "Trellis couldn't open your task data."), storeURL: storeURL)
        }
    }

    /// True when the app is hosting unit tests. The test host shares the app's bundle id, so it must never touch
    /// real data or the real pending notifications.
    static var isTestHost: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// The bootstrap for the running app. Hosted unit tests get a throwaway store so they never touch real data.
    @MainActor
    static func forCurrentProcess() -> AppBootstrap {
        guard isTestHost else { return make() }
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("TrellisTestHost-\(UUID().uuidString)")
            .appendingPathComponent("Trellis.store")
        return make(storeURL: scratch, defaults: UserDefaults(suiteName: "app.trellis.testhost") ?? .standard)
    }
}
