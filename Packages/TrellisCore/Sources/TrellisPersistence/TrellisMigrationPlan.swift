import SwiftData

/// Every schema version and the stages between them. Add a version + stage + migration test per change.
public enum TrellisMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] {
        [TrellisSchemaV1.self, TrellisSchemaV2.self]
    }

    public static var stages: [MigrationStage] {
        [.lightweight(fromVersion: TrellisSchemaV1.self, toVersion: TrellisSchemaV2.self)]
    }
}
