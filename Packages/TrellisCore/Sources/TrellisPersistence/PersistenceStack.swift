import Foundation
import SwiftData

/// Builds the SwiftData container. Never deletes or replaces an existing store.
public enum PersistenceStack {
    /// `~/Library/Application Support/Trellis/Trellis.store`
    public static var defaultStoreURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Trellis", isDirectory: true).appendingPathComponent("Trellis.store")
    }

    /// - Parameter storeURL: on-disk location, or nil for an in-memory store.
    public static func makeContainer(storeURL: URL?) throws -> ModelContainer {
        let schema = Schema(versionedSchema: TrellisSchemaV2.self)
        let configuration: ModelConfiguration
        if let storeURL {
            try FileManager.default.createDirectory(
                at: storeURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            configuration = ModelConfiguration(schema: schema, url: storeURL)
        } else {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        }
        return try ModelContainer(for: schema, migrationPlan: TrellisMigrationPlan.self, configurations: [configuration])
    }
}
