# 0002. Local-first storage with SwiftData

- Status: Accepted
- Date: 2026-11-19

## Context

Trellis is private and single-device for the MVP: no accounts, no sync, no backend. Options considered were SwiftData, Core Data, a Codable JSON file, and SQLite through a third-party wrapper.

## Decision

Store data locally with SwiftData in `~/Library/Application Support/Trellis/Trellis.store`, with a versioned schema and migration plan from the first release. SwiftData is used only as a storage engine behind repository protocols (ADR 0004); the app does not use `@Query` or SwiftData relationships.

## Consequences

- No third-party dependencies; Apple-supported storage with transactional saves.
- Known SwiftData issues on macOS 14 (predicates, relationships) are avoided by fetching all records and keeping logic in the domain.
- Whole data set loads into memory; fine at personal scale (thousands of tasks).
- A future sync engine or storage swap replaces one repository implementation.
- Rejected: Core Data (older and heavier, no gain), JSON file (hand-rolled atomic writes and versioning), SQLite wrappers (dependency).
