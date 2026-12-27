# Contributing to Trellis

Thanks for your interest in Trellis. This guide covers how to propose changes.

## Before you start

- Read [docs/BEHAVIOR_CONTRACTS.md](docs/BEHAVIOR_CONTRACTS.md). It is the source of truth for how Trellis behaves. A change in behavior must update the matching contract, and the pull request must explain why.
- Check [docs/ROADMAP.md](docs/ROADMAP.md). Features outside the MVP scope (sync, accounts, backends, AI features, and others listed there) are not accepted without prior discussion in an issue.
- Every new dependency needs a written justification. Trellis has no third-party runtime dependencies today.

## Prerequisites

- macOS 14 or later, Xcode 16 or later
- XcodeGen: `brew install xcodegen`

## Workflow

1. Fork and branch from `develop` (the default branch). Use descriptive branch names such as `feature/task-hierarchy` or `fix/progress-after-move`.
2. Run `xcodegen generate` after changing `project.yml`, and commit the regenerated `Trellis.xcodeproj`.
3. Write tests first for domain and store logic. Keep business logic out of SwiftUI views.
4. Run the full test suite:
   ```sh
   swift test --package-path Packages/TrellisCore
   xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' test
   ```
5. Update documentation alongside code: behavior contracts, data model, README feature status, CHANGELOG (`Unreleased`).
6. Use [Conventional Commits](https://www.conventionalcommits.org/) (`feat:`, `fix:`, `docs:`, `test:`, `build:`, `ci:`, `chore:`). Keep commits focused; do not mix unrelated changes.
7. Open a pull request into `develop` using the template. CI doesn't run on its own, so step 4 is yours to run (or Actions → CI → Run workflow on your branch).

### Branches

| Branch | Holds |
|---|---|
| `develop` (default) | Finished work waiting for the next release; feature and fix branches merge here |
| `main` | Released or about-to-be-released code; changes only by pull request from `develop` (or a hotfix branch) |
| `feature/…`, `fix/…`, `docs/…`, `chore/…` | One change each, branched from `develop` |
| `hotfix/…` | An urgent fix to a release, branched from `main`, merged to `main` and then into `develop` |

CI runs on no branch by itself: start it by hand (Actions → CI → Run workflow). The Release workflow runs it before
every build.

Releases are tags on `main` (see below).

### Merging pull requests

| Pull request | Merge button | Why |
|---|---|---|
| Feature or fix branch → `develop` | **Squash and merge** | One commit per change on `develop`. Make the squash title a Conventional Commit. |
| `develop` → `main` | **Create a merge commit** | Keeps `main` and `develop` sharing the same commits; a squash would leave them diverged and the next release pull request would conflict. |
| `hotfix/…` → `main` | **Create a merge commit** | Same reason; then merge `main` into `develop`. |

Don't use **Rebase and merge**: it rewrites commits. Delete the branch after merging.

## Code style

- Swift 6 language mode with strict concurrency; no warnings.
- 4-space indentation (see `.editorconfig`).
- Value types for domain models; dependency injection over singletons.
- User-visible text goes through `Localizable.xcstrings`, in sentence case. Add a `comment:` when the meaning isn't obvious.
- Never log task titles, notes or category names.

## Translations

Translators don't need Swift: see [docs/TRANSLATING.md](docs/TRANSLATING.md). If you change or add user-visible text,
run `scripts/sync-strings.sh` and commit `Trellis/Resources/Localizable.xcstrings`. Every string needs all 18 languages
(a test checks); you may leave the new translations to a maintainer, who drafts them (marked "needs review") before
merging.

## Releases

Maintainers release by tagging `main` (`vX.Y.Z`, Semantic Versioning); GitHub Actions builds the Apple silicon and
Intel disk images and publishes the release. Contributors don't change version numbers. See
[docs/development/RELEASING.md](docs/development/RELEASING.md).

## Reporting bugs and requesting features

Use the issue templates. For security problems, follow [SECURITY.md](SECURITY.md) instead.
