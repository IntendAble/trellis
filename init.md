# Project: Trellis — Native macOS Menu Bar Task Manager

## 1. Your Role

Act as a senior macOS software architect, Swift engineer, product designer, and open-source maintainer.

Your responsibility is to help design and build **Trellis**, a polished, lightweight, native macOS task manager that lives entirely in the macOS menu bar.

This is not just a coding task. Treat it as a complete software product: establish requirements, define architecture, document decisions, design the experience, implement incrementally, and maintain high engineering standards.

Use the available skills and tools where appropriate:
- Use **Superpowers** for brainstorming, planning, test-driven development, and code review workflows.
- Use **frontend-design** for creating a polished, thoughtfully designed native macOS interface.
- Inspect available skills before using them. Do not claim to have used a skill if it is unavailable.

---

# 2. Product Overview

**Product name:** Trellis

**Tagline:** A little structure for everything on your mind.

Trellis is a lightweight, native macOS menu bar task manager designed to help users organize their thoughts and tasks without interrupting their workflow.

It should feel like a natural part of macOS: fast, minimal, elegant, and always accessible.

The application should be accessed through a menu bar icon. Clicking the icon opens a compact SwiftUI popover containing the task management interface.

### Core product principles

1. Native macOS experience.
2. Minimal, distraction-free interface.
3. Fast access without opening a conventional application window.
4. Local-first data storage.
5. Hierarchical task organization.
6. Privacy-conscious task management.
7. Clean, maintainable, well-tested architecture.
8. Open-source development with clear documentation.

---

# 3. Scope and Constraints

The initial release is an entirely local macOS application.

### Explicitly in scope
- Native SwiftUI interface.
- macOS menu bar integration.
- Local persistence.
- Hierarchical tasks.
- Categories and priorities.
- Pinning and hiding tasks.
- Protected/private tasks.
- Search, filtering, and sorting.
- Application settings.
- Keyboard shortcuts.
- Automated tests.
- Open-source documentation.

### Explicitly out of scope for the MVP

Do not implement these unless explicitly approved:

- iCloud or CloudKit synchronization.
- Custom authentication or user accounts.
- Remote APIs or backend services.
- Multi-device synchronization.
- App Store distribution.
- Apple notarization.
- Subscription or payment functionality.
- Team collaboration.
- AI-powered task management.

Keep the architecture extensible enough to accommodate future features, but do not build infrastructure for features that are not part of the MVP.

---

# 4. Technology Stack

Use the following technologies:

| Area | Technology |
|---|---|
| Language | Swift 6 |
| UI | SwiftUI |
| Platform integration | AppKit where necessary |
| Application lifecycle | MenuBarExtra |
| Local persistence | SwiftData |
| Authentication | LocalAuthentication |
| Encryption | CryptoKit |
| Key management | macOS Keychain |
| Testing | XCTest |
| IDE | Xcode |

### Deployment target

Target macOS 14 Sonoma or later unless a specific technical requirement justifies a different minimum version.

Prefer native Apple frameworks. Avoid unnecessary third-party dependencies.

---

# 5. Application Experience

Trellis must behave primarily as a menu bar utility.

### Application behavior

- Display a custom Trellis icon in the macOS menu bar.
- Clicking the icon opens a compact SwiftUI popover.
- Do not display a conventional main application window.
- Avoid a Dock icon during normal operation.
- Avoid appearing as a conventional application in the application switcher.
- Provide an appropriate settings experience without introducing an unnecessary main window.
- Ensure the application behaves correctly when the popover is dismissed and reopened.

Investigate the appropriate combination of `MenuBarExtra`, `LSUIElement`, and AppKit lifecycle configuration.

Do not assume these settings work together without testing the actual application lifecycle.

### Popover design

Target an initial width of approximately 340–380 points.

The interface should feel like a high-quality native macOS utility.

It should include:

- Header with Trellis branding.
- Search.
- Pinned tasks section.
- Category navigation or filtering.
- Main task list.
- Task creation controls.
- Contextual task actions.
- Access to settings.
- Hidden tasks area.
- Protected tasks access.

Keep the interface compact. Avoid unnecessary panels, excessive borders, and complicated navigation.

---

# 6. Core Feature Requirements

## 6.1 Hierarchical Tasks

Users must be able to create tasks with nested subtasks.

Support a maximum hierarchy depth of four levels:

- Level 1: Main task.
- Level 2: Subtask.
- Level 3: Nested subtask.
- Level 4: Final nested subtask.

A fifth level must never be allowed.

### Required behavior

- Create tasks.
- Edit task titles.
- Add and edit notes.
- Delete tasks.
- Create subtasks.
- Expand and collapse task branches.
- Reorder tasks.
- Indent and outdent tasks.
- Drag and drop tasks where appropriate.
- Display parent-child relationships clearly.

### Hierarchy rules

- Prevent circular parent-child relationships.
- Prevent a task from becoming its own parent.
- Prevent hierarchy changes that exceed four levels.
- Preserve the identity of tasks when moving them.
- Deleting a parent must have an explicitly defined child-handling strategy.
- All hierarchy changes must be persisted safely.

Do not silently discard child tasks when deleting a parent.

Define and document the deletion confirmation and behavior before implementation.

## 6.2 Task Completion and Progress

Every task has an independent completion state.

Important behavior:

- Completing a parent must not automatically complete its children.
- Reopening a parent must not automatically reopen completed children.
- Child completion must contribute to the parent's progress.
- Parent progress should reflect completed descendants.
- Progress must be recalculated consistently after hierarchy changes.

Define the exact progress calculation in `BEHAVIOR_CONTRACTS.md`.

Use a consistent rule for tasks with no children.

## 6.3 Categories

Provide user-managed task categories.

Suggested initial categories:

- Personal
- Work
- Projects
- Learning
- Ideas

These are suggested defaults, not mandatory permanent categories.

Users must be able to:

- Create categories.
- Rename categories.
- Change category icons.
- Change category colors.
- Reorder categories.
- Delete categories.

### Category deletion

Deleting a category must not delete its associated tasks.

Instead, remove the category assignment from affected tasks.

Every task should be independently categorizable, including nested tasks.

Do not automatically inherit a parent's category unless explicitly defined as a separate display behavior.

## 6.4 Priority

Support five priority levels:

| Priority | Meaning |
|---|---|
| None | No priority assigned |
| Low | Low importance |
| Medium | Normal importance |
| High | Important |
| Urgent | Requires immediate attention |

No priority should be assigned by default.

Users should be able to:

- Assign or change priority.
- Filter tasks by priority.
- Sort tasks by priority.
- See priority indicators without excessive visual noise.

Define the sorting order explicitly.

## 6.5 Pinned Tasks

Users can pin important tasks.

Provide a dedicated pinned section.

### Required behavior

- Pin and unpin tasks.
- Pinned tasks remain accessible independently of their original category.
- Do not duplicate task records when pinning.
- A pinned nested task must retain its original identity and hierarchy.
- Show the original parent hierarchy as a breadcrumb when appropriate.
- Changes made to a pinned task must update the original task.

Pinned tasks are a separate view of existing tasks, not duplicated entities.

## 6.6 Hidden Tasks

Users can hide tasks they do not currently want to see.

Provide a dedicated hidden-items area.

### Required behavior

- Hide individual tasks.
- Restore hidden tasks.
- Permanently delete tasks through an explicit action.
- Hidden tasks should not appear in normal task lists.
- Hiding a parent must hide its entire subtree from normal views.
- Restoring a parent must restore the subtree's previous visibility state.

Define how independently hidden descendants behave when their parent is restored.

Avoid accidental data loss.

## 6.7 Protected Tasks

Some tasks may contain private information.

Users must be able to mark tasks as protected.

Protected tasks should require device-owner authentication before their contents can be accessed.

Use:

- `LocalAuthentication` for authentication.
- Touch ID when available.
- The system-supported fallback authentication mechanism where available.
- CryptoKit for encryption.
- Keychain for encryption key management.

### Security requirements

- Protected task content must not merely be hidden behind a UI lock.
- Sensitive data must be encrypted at rest.
- Encryption keys must be managed securely.
- Authentication must be required before decrypting protected content.
- Protected content must not accidentally appear in search results, previews, notifications, or logs.
- Automatically relock protected content when the protected view is dismissed or the configured timeout expires.
- Do not expose decrypted content unnecessarily in application state.

### Important implementation rules

Do not claim protected data is secure until the encryption design and key lifecycle have been tested.

Define:

- What data is encrypted.
- How encryption keys are generated.
- How keys are stored.
- How authentication gates decryption.
- What happens when authentication fails.
- What happens when the Keychain key is unavailable.
- What happens during application reinstall or data restoration.
- Whether recovery is possible.

Never silently delete encrypted data or generate a replacement key that makes existing data inaccessible.

Document limitations and recovery behavior clearly.

---

# 7. Search, Filtering, and Sorting

Implement useful task discovery.

### Search

Users should be able to search tasks by:

- Title.
- Notes, where appropriate and permitted.
- Category.
- Other relevant searchable metadata.

Protected task contents must not be exposed to unauthenticated search.

### Filters

Support filtering by:

- Category.
- Priority.
- Completion state.
- Pinned state.
- Hidden state where relevant.

### Sorting

Support sensible sorting options, including:

- Custom order.
- Creation date.
- Last updated.
- Priority.
- Alphabetical order.

Keep the default experience simple.

---

# 8. Keyboard Shortcuts

Provide native-feeling keyboard interactions.

Suggested shortcuts:

| Shortcut | Action |
|---|---|
| Cmd + N | Create a new task |
| Cmd + F | Focus search |
| Enter | Confirm or create, depending on context |
| Tab | Indent selected task |
| Shift + Tab | Outdent selected task |
| Space | Toggle completion when a task is focused |
| Escape | Dismiss popover or exit editing |
| Arrow Up / Down | Navigate tasks |

These are proposed shortcuts. Verify that they do not conflict with normal text editing or system behavior.

Provide sensible focus management and keyboard accessibility.

---

# 9. Settings

Provide a compact settings interface.

Potential settings:

- Appearance: System, Light, Dark.
- Launch at Login.
- Default sorting order.
- Automatic protected-task relock duration.
- Category management.
- Keyboard shortcut reference.
- About Trellis.
- Application version.

Do not add settings without a corresponding implemented feature.

Use the native macOS appearance wherever possible.

---

# 10. Architecture

Build a maintainable, modular architecture.

Use a layered design that separates presentation, domain logic, and infrastructure.

Suggested structure:

```text
Trellis/
├── App/
│   ├── TrellisApp.swift
│   ├── AppDelegate.swift
│   ├── AppDependencies.swift
│   └── MenuBar/
│
├── Presentation/
│   ├── Views/
│   ├── Components/
│   ├── ViewModels/
│   └── DesignSystem/
│
├── Domain/
│   ├── Models/
│   ├── Enums/
│   ├── Repositories/
│   ├── Services/
│   └── UseCases/
│
├── Infrastructure/
│   ├── Persistence/
│   ├── Repositories/
│   ├── Authentication/
│   ├── Encryption/
│   └── Keychain/
│
└── Resources/
```

Tests:

```text
Tests/
├── UnitTests/
│   ├── Domain/
│   ├── Services/
│   └── ViewModels/
│
└── IntegrationTests/
    ├── Persistence/
    ├── TaskHierarchy/
    └── ProtectedTasks/
```

Adapt the structure where appropriate, but preserve separation of responsibilities.

### Architecture principles

- Keep business logic outside SwiftUI views.
- Avoid putting all application logic in one view model.
- Avoid unnecessary singletons.
- Use dependency injection.
- Use repository abstractions.
- Keep persistence implementation details out of presentation code.
- Keep the domain independent of SwiftData where practical.
- Use value types where appropriate.
- Handle errors explicitly.
- Prefer simple, testable services.
- Avoid premature abstraction.

### Repository protocols

Use abstractions similar to:

```swift
protocol TaskRepository {
    func fetchTasks() async throws -> [TaskItem]
    func save(_ task: TaskItem) async throws
    func delete(_ taskID: UUID) async throws
}

protocol CategoryRepository {
    func fetchCategories() async throws -> [Category]
    func save(_ category: Category) async throws
    func delete(_ categoryID: UUID) async throws
}
```

Adjust the APIs to the actual requirements.

The goal is to make future storage changes possible without rewriting the entire application.

Do not implement CloudKit now.

---

# 11. Data Model

Design the data model before implementation.

A conceptual task model could include:

```swift
struct TaskItem: Identifiable {
    let id: UUID
    var parentID: UUID?

    var title: String
    var notes: String?

    var isCompleted: Bool
    var isPinned: Bool
    var isHidden: Bool
    var isProtected: Bool

    var priority: TaskPriority
    var categoryID: UUID?

    var sortOrder: Int

    var createdAt: Date
    var updatedAt: Date
}
```

A conceptual category model:

```swift
struct Category: Identifiable {
    let id: UUID

    var name: String
    var icon: String
    var color: String

    var sortOrder: Int

    var createdAt: Date
    var updatedAt: Date
}
```

These are conceptual examples, not final implementation instructions.

Review the models carefully before choosing SwiftData representations.

### Data modeling requirements

- Use stable UUID identifiers.
- Represent hierarchy using parent identifiers.
- Prevent invalid relationships.
- Keep category relationships consistent.
- Define how ordering works.
- Define deletion behavior.
- Define persistence migration strategy.
- Separate protected data where necessary to support encryption.

Do not blindly combine all fields into a single SwiftData model.

Document the final schema in `DATA_MODEL.md`.

---

# 12. UI and Design System

Trellis should look like a premium native macOS utility.

### Design direction

- Minimal.
- Refined.
- Compact.
- Functional.
- Native macOS interaction patterns.
- Clear visual hierarchy.
- Subtle animations.
- Thoughtful spacing.
- Consistent typography.
- Excellent dark-mode support.

Avoid:

- Generic dashboard layouts.
- Excessive cards.
- Heavy shadows.
- Unnecessary gradients.
- Oversized headers.
- Excessive color usage.
- Mobile-style navigation patterns.
- Overly complicated interfaces.

Use SF Symbols where appropriate.

Create reusable components for:

- Task rows.
- Nested task rows.
- Priority indicators.
- Category indicators.
- Pinned section.
- Search field.
- Empty states.
- Context menus.
- Task editor.
- Hidden items.
- Protected task authentication.
- Settings.

Design the interface around the actual menu bar popover dimensions.

Test the experience at realistic macOS sizes.

Document the design system in `UI_DESIGN_SYSTEM.md`.

---

# 13. Documentation Requirements

Documentation is a first-class deliverable.

Do not treat documentation as something to write after the application is complete.

Create and maintain the following:

```text
trellis/
├── README.md
├── LICENSE
├── CONTRIBUTING.md
├── CODE_OF_CONDUCT.md
├── SECURITY.md
├── CHANGELOG.md
├── .gitignore
├── .editorconfig
├── CLAUDE.md
│
├── docs/
│   ├── PRODUCT_REQUIREMENTS.md
│   ├── ARCHITECTURE.md
│   ├── DATA_MODEL.md
│   ├── BEHAVIOR_CONTRACTS.md
│   ├── UI_DESIGN_SYSTEM.md
│   ├── SECURITY.md
│   ├── TESTING.md
│   ├── ROADMAP.md
│   │
│   ├── decisions/
│   │   ├── 0001-native-swiftui.md
│   │   ├── 0002-local-first-storage.md
│   │   ├── 0003-task-hierarchy.md
│   │   └── 0004-repository-pattern.md
│   │
│   └── development/
│       ├── SETUP.md
│       ├── BUILDING.md
│       └── DEBUGGING.md
│
├── Sources/
└── Tests/
```

Adapt this structure to the actual Xcode project.

### README.md

Include:

- Project name and tagline.
- Product overview.
- Screenshots section.
- Features.
- Technology stack.
- Supported macOS version.
- Installation and development setup.
- Build and test instructions.
- Current project status.
- Roadmap reference.
- Contribution guidelines.
- License.

Never advertise a feature as implemented if it is only planned.

### CLAUDE.md

Create a project-specific guide for future Claude Code sessions.

It must explain:

- What Trellis is.
- Product goals.
- Technical stack.
- Architecture.
- Directory structure.
- Coding conventions.
- Naming conventions.
- Build commands.
- Test commands.
- Documentation requirements.
- Behavior contract requirements.
- Security constraints.
- Features explicitly outside MVP scope.

### PRODUCT_REQUIREMENTS.md

Document all functional and non-functional requirements.

### ARCHITECTURE.md

Document:

- Application lifecycle.
- Menu bar integration.
- Layer responsibilities.
- Data flow.
- Dependency injection.
- Persistence.
- Security boundaries.
- Error handling.

### DATA_MODEL.md

Document entities, relationships, constraints, and migration considerations.

### BEHAVIOR_CONTRACTS.md

This is one of the most important documents.

For each core feature, define:

1. Preconditions.
2. Expected behavior.
3. Edge cases.
4. Failure behavior.
5. Persistence expectations.
6. Relevant automated tests.

Cover task creation, hierarchy, completion, progress, categories, priority, pinning, hiding, protected tasks, search, sorting, and deletion.

This document must act as the source of truth for application behavior.

### SECURITY.md

Document the security model, encryption, Keychain usage, authentication, threat assumptions, limitations, and reporting process.

### TESTING.md

Document test strategy, test types, important test scenarios, and commands.

### ROADMAP.md

Separate MVP requirements from future possibilities.

Potential future roadmap items include:

- CloudKit synchronization.
- Additional export and import options.
- Reminders and notifications.
- More customization.
- Widgets.
- Additional macOS integrations.

These are future possibilities only.

---

# 14. Open-Source Standards

Treat Trellis as a real open-source project.

Provide:

- Clear README.
- Contribution guidelines.
- Code of conduct.
- Security reporting guidance.
- Changelog.
- Issue templates.
- Pull request template.
- GitHub Actions CI workflow.

Create a GitHub Actions workflow that builds and tests the project on an appropriate macOS runner.

Use an MIT license as the proposed default, but explain the implications and ask for confirmation before finalizing the license.

Do not include unnecessary dependencies.

Every dependency must have a clear justification.

---

# 15. Testing Requirements

Use XCTest.

Write tests for business logic before or alongside implementation.

Important test scenarios include:

### Task hierarchy

- Creating a root task.
- Creating nested tasks.
- Rejecting a fifth level.
- Preventing circular relationships.
- Moving tasks between parents.
- Reordering siblings.
- Preserving task identity.

### Completion

- Completing an individual task.
- Completing a parent independently of children.
- Reopening a parent.
- Calculating progress from descendants.
- Updating progress after hierarchy changes.

### Categories

- Creating categories.
- Renaming categories.
- Deleting categories.
- Clearing category assignments after deletion.
- Assigning different categories to parent and child tasks.

### Pinning

- Pinning and unpinning.
- Showing nested task breadcrumbs.
- Preserving the original task identity.
- Updating pinned task data.

### Hiding

- Hiding individual tasks.
- Hiding a parent subtree.
- Restoring hidden tasks.
- Preserving independently hidden descendants.

### Protected tasks

- Encryption and decryption.
- Authentication success.
- Authentication failure.
- Keychain failure.
- Missing encryption key.
- Automatic relocking.
- Preventing protected data exposure.

### Persistence

- Saving tasks.
- Fetching tasks.
- Updating tasks.
- Deleting tasks.
- Maintaining hierarchy after relaunch.
- Handling invalid relationships.
- Schema migration tests where applicable.

Do not rely only on UI tests.

The domain and security rules must be testable independently.

---

# 16. Git and Development Workflow

Use a clean Git workflow.

Keep `main` buildable.

Suggested feature branches:

```text
feature/menu-bar-foundation
feature/task-hierarchy
feature/categories-priority
feature/pinning-hiding
feature/private-tasks
feature/search-filtering
feature/settings
feature/documentation-ci
```

Use meaningful commits.

Do not combine unrelated features into one large commit.

Update documentation and tests with every relevant behavior change.

---

# 17. Development Process — Follow This Order

Do not immediately start generating the entire application.

Work in deliberate phases.

## Phase 1 — Repository Inspection and Planning

First:

1. Inspect the existing repository.
2. Identify existing files and project configuration.
3. Inspect available skills.
4. Identify technical constraints.
5. Review the requirements in this prompt.
6. Identify ambiguities and contradictions.
7. Produce an implementation plan.

Do not overwrite existing project work without understanding it.

## Phase 2 — Product and Technical Documentation

Before implementing core functionality, create:

- Product requirements.
- Architecture document.
- Data model.
- Behavior contracts.
- UI design system.
- Security design.
- Testing strategy.
- Roadmap.
- Initial ADRs.
- CLAUDE.md.

The documents must agree with one another.

Resolve design decisions before implementation.

Ask me only when a decision materially affects product behavior, data safety, or architecture and cannot reasonably be resolved with a documented recommendation.

## Phase 3 — Project Foundation

Set up:

- Xcode project.
- Swift configuration.
- macOS deployment target.
- Menu bar application lifecycle.
- SwiftData persistence foundation.
- Dependency injection.
- Directory structure.
- Test targets.
- Basic CI.

Build and test the foundation before moving forward.

## Phase 4 — Core Task Functionality

Implement incrementally:

1. Task creation and editing.
2. Task persistence.
3. Hierarchical relationships.
4. Expand and collapse.
5. Completion.
6. Parent progress.
7. Categories.
8. Priorities.
9. Pinning.
10. Hiding.
11. Search, filtering, and sorting.

Test each feature before proceeding.

## Phase 5 — Protected Tasks

Implement the security design only after it has been reviewed and documented.

Build and test encryption, Keychain management, authentication, protected content access, and automatic relocking.

Do not use a simple boolean authentication flag as a substitute for data encryption.

## Phase 6 — UI Refinement

Polish:

- Popover layout.
- Task rows.
- Hierarchy visualization.
- Animations.
- Empty states.
- Context menus.
- Keyboard navigation.
- Dark mode.
- Settings.

Ensure the application feels native to macOS.

## Phase 7 — Final Quality and Open-Source Preparation

- Run the full test suite.
- Fix compiler warnings where practical.
- Review architecture.
- Review security.
- Review persistence and migration behavior.
- Validate documentation.
- Verify CI.
- Update README and CHANGELOG.
- Ensure no unimplemented features are advertised.

---

# 18. Important Engineering Rules

Follow these rules throughout development:

1. Do not implement features outside the approved MVP without asking.
2. Do not introduce a backend.
3. Do not introduce cloud synchronization.
4. Do not introduce unnecessary dependencies.
5. Do not put business logic directly inside SwiftUI views.
6. Do not bypass repository abstractions without a documented reason.
7. Do not silently change the persistence schema.
8. Do not silently delete user data.
9. Do not weaken security to make implementation easier.
10. Do not claim a security feature works without tests.
11. Do not ignore edge cases.
12. Do not leave documentation outdated.
13. Do not write placeholder implementations and mark them complete.
14. Do not mark a feature complete just because the project compiles.
15. Do not modify behavior contracts without explaining why.

If an implementation decision conflicts with this prompt, explain the conflict and propose a solution before proceeding.

---

# 19. Definition of Done

A feature is complete only when:

- Requirements are implemented.
- Expected behavior matches the behavior contract.
- Edge cases are handled.
- Relevant automated tests pass.
- Persistence works correctly.
- UI is polished.
- Errors are handled.
- Documentation is updated.
- No unrelated functionality has been introduced.

A successful build alone is not sufficient.

---

# 20. Your First Assignment

Start by inspecting the repository and available skills.

Then:

1. Summarize the existing project state.
2. Identify any conflicts or missing decisions.
3. Propose the final architecture.
4. Propose the final data model.
5. Outline the complete implementation milestones.
6. Identify risks, especially around SwiftData, menu bar lifecycle, encryption, and protected task recovery.
7. Create the initial documentation structure.
8. Draft the behavior contracts.
9. Present the plan for approval before implementing the core application.

Do not generate the entire application in one pass.

I want Trellis to be a maintainable, polished, genuinely native macOS open-source product — not a quick prototype.

**Prioritize correctness, simplicity, security, maintainability, and user experience over speed.**