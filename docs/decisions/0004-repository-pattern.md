# 0004. Domain value types behind repository protocols

- Status: Accepted
- Date: 2026-11-19

## Context

Three approaches were considered: (1) plain Swift domain types with SwiftData behind a repository, (2) SwiftData `@Model` classes used directly in views via `@Query`, (3) no SwiftData, a JSON file.

## Decision

Approach 1. `TaskItem` and `Category` are `Sendable` structs in `TrellisDomain`. `TaskRepository` and `CategoryRepository` protocols live in the domain; `SwiftDataStore` in `TrellisPersistence` implements them. A `@MainActor @Observable TaskStore` holds state and drives views. Writes are expressed as change sets computed by diffing old and new state, so each user action is one transaction.

## Consequences

- Business rules are testable without SwiftData or UI.
- About 150 lines of mapping code between structs and records.
- Views do not get SwiftData's automatic live updates; the store publishes changes instead.
- Storage can change without touching views or rules.
