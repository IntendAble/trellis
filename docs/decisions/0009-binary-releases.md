# 0009. Downloadable builds from tagged versions

- Status: Accepted
- Date: 2026-12-11

## Context

Trellis was planned as a source-only release: people build it themselves. The product owner asked on 2026-12-11 for
CI/CD that publishes Apple silicon and Intel builds when a version is tagged, with versioning documented. A paid Apple
Developer account (needed for notarization) isn't available; notarization stays out of scope.

## Decision

- **Releases are started by hand.** Actions → Release → Run workflow on `main` with **Publish** runs
  `.github/workflows/release.yml`: version check, the full CI workflow, two builds, then it tags `vX.Y.Z` and creates a
  GitHub Release. Nothing is published from other branches. The `release/*` branch model is dropped. (Amended
  2026-12-27: pushing a tag no longer starts a release, and CI no longer runs on pull requests or pushes; both run only
  when started by hand, to spend runner minutes only when wanted.)
- **Two disk images**, `Trellis-X.Y.Z-apple-silicon.dmg` (arm64) and `Trellis-X.Y.Z-intel.dmg` (x86_64), each with a
  SHA-256 file. Separate images were asked for; a universal app would be one download at about twice the size.
- **Ad-hoc signed, not notarized.** Gatekeeper warns on first open; the release notes and README explain Open Anyway.
- **One version source.** `MARKETING_VERSION` in `project.yml`; the tag and a dated CHANGELOG section must match it or
  the release stops. The build number is the commit count. Semantic Versioning; details in
  [RELEASING.md](../development/RELEASING.md).

## Consequences

- People can install Trellis without Xcode, at the cost of one Gatekeeper step.
- The release workflow only reads the repository and writes the release; it holds no secrets beyond GitHub's own token.
- Adding notarization later changes only the Build job and needs repository secrets plus a new ADR.
- The Intel build isn't tested on Intel hardware by CI.
