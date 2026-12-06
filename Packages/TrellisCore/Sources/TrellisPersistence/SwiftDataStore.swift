import Foundation
import SwiftData
import TrellisDomain
import OSLog

private let logger = Logger(subsystem: "app.trellis", category: "SwiftDataStore")

/// SwiftData implementation of the repositories. Each write is one `save()`; on failure the
/// context is rolled back so no partial change survives.
@ModelActor
public actor SwiftDataStore: TaskRepository, CategoryRepository {
    // MARK: Tasks

    public func fetchTasks() async throws -> [TaskItem] {
        let records = try modelContext.fetch(FetchDescriptor<TaskRecord>())
        let invalid = records.filter(\.hasInvalidDue)
        if !invalid.isEmpty {
            // Store what the fields already read as (the time wins over a stray day; an impossible day is
            // dropped), so the repair isn't repeated on every launch. The record itself is never removed.
            do {
                try transaction { invalid.forEach { $0.repairDue() } }
                logger.notice("Repaired invalid due fields on \(invalid.count, privacy: .public) task(s)")
            } catch {
                logger.error("Saving due repairs failed: \(String(describing: type(of: error)), privacy: .public)")
            }
        }
        return records.map(\.item)
    }

    public func apply(_ changes: TaskChangeSet) async throws {
        guard !changes.isEmpty else { return }
        try transaction {
            try writeTasks(changes.upserts)
            try deleteTasks(changes.deletions)
        }
    }

    // MARK: Categories

    public func fetchCategories() async throws -> [TrellisDomain.Category] {
        try modelContext.fetch(FetchDescriptor<CategoryRecord>()).map(\.category)
    }

    public func apply(_ changes: CategoryChangeSet) async throws {
        guard !changes.isEmpty else { return }
        try transaction {
            try writeCategories(changes.upserts)
            try deleteCategories(changes.deletions)
        }
    }

    public func deleteCategory(_ id: UUID, updatingTasks tasks: [TaskItem]) async throws {
        try transaction {
            try deleteCategories([id])
            try writeTasks(tasks)
        }
    }

    public func apply(categories: CategoryChangeSet, tasks: TaskChangeSet) async throws {
        guard !categories.isEmpty || !tasks.isEmpty else { return }
        try transaction {
            try writeCategories(categories.upserts)
            try writeTasks(tasks.upserts)
            try deleteTasks(tasks.deletions)
            try deleteCategories(categories.deletions)
        }
    }

    // MARK: - Private

    private func transaction(_ work: () throws -> Void) throws {
        do {
            try work()
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    private func writeTasks(_ items: [TaskItem]) throws {
        guard !items.isEmpty else { return }
        let ids = Set(items.map(\.id))
        let existing = try modelContext.fetch(FetchDescriptor<TaskRecord>(predicate: #Predicate { ids.contains($0.id) }))
        let byID = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for item in items {
            if let record = byID[item.id] {
                record.update(from: item)
            } else {
                modelContext.insert(TaskRecord(item))
            }
        }
    }

    private func deleteTasks(_ ids: Set<UUID>) throws {
        guard !ids.isEmpty else { return }
        for record in try modelContext.fetch(FetchDescriptor<TaskRecord>(predicate: #Predicate { ids.contains($0.id) })) {
            modelContext.delete(record)
        }
    }

    private func writeCategories(_ categories: [TrellisDomain.Category]) throws {
        guard !categories.isEmpty else { return }
        let ids = Set(categories.map(\.id))
        let existing = try modelContext.fetch(FetchDescriptor<CategoryRecord>(predicate: #Predicate { ids.contains($0.id) }))
        let byID = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for category in categories {
            if let record = byID[category.id] {
                record.update(from: category)
            } else {
                modelContext.insert(CategoryRecord(category))
            }
        }
    }

    private func deleteCategories(_ ids: Set<UUID>) throws {
        guard !ids.isEmpty else { return }
        for record in try modelContext.fetch(FetchDescriptor<CategoryRecord>(predicate: #Predicate { ids.contains($0.id) })) {
            modelContext.delete(record)
        }
    }
}
