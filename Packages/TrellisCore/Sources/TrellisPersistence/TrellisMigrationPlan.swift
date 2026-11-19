import SwiftData

/// Every schema version and the stages between them. Add a version + stage + migration test per change.
public enum TrellisMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] {
        [TrellisSchemaV1.self]
    }

    public static var stages: [MigrationStage] {
        []
    }
}
