# Versioning and releases

## Version numbers

Trellis follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html): `MAJOR.MINOR.PATCH`.

- **PATCH** (0.1.0 → 0.1.1): bug fixes only; nothing a person has to learn.
- **MINOR** (0.1.x → 0.2.0): new features or changed behaviour (a behaviour contract changed), backward-compatible
  data.
- **MAJOR** (→ 1.0.0, then 2.0.0…): data or behaviour that isn't backward-compatible. While the version is 0.x, a MINOR
  release may also carry such a change; the CHANGELOG says so plainly.
- **Pre-releases**: `0.2.0-beta.1`, `0.2.0-rc.1`. GitHub marks them as pre-releases.

Where the numbers live:

| What | Where | Set by |
|---|---|---|
| Version shown to people (`CFBundleShortVersionString`) | `MARKETING_VERSION` in `project.yml` | You, in the release commit |
| Build number (`CFBundleVersion`) | `CURRENT_PROJECT_VERSION` | The release build: the commit count (`git rev-list --count HEAD`), so it always grows |
| Tag | `vX.Y.Z` on `main` | The Release workflow, when you run it with **Publish** |
| Notes | `## [X.Y.Z] - YYYY-MM-DD` in `CHANGELOG.md` | You, in the release commit |

A store schema change (`TrellisSchemaV3`…) is at least a MINOR release, and the notes say older versions can't open the
migrated data.

## Branches

Work lands on `develop` (the default branch) through pull requests. A release goes to `main` through a pull request
from `develop`. No pull request or push starts CI: run it by hand (Actions → CI → Run workflow, on any branch) when you
want it, and the Release workflow always runs it before building. Tags are cut on `main` only.
Urgent fixes to a release branch from `main` as `hotfix/…`, go to `main` by pull request, then `main` is merged into
`develop`.

## Cutting a release

1. On a branch from `develop` (for example `release/vX.Y.Z`), make the release commit and merge it into `develop`:
   - `project.yml`: set `MARKETING_VERSION` to the new version, then `xcodegen generate`.
   - `CHANGELOG.md`: rename `## [Unreleased]` to `## [X.Y.Z] - YYYY-MM-DD` (today's date) and add a new empty
     `## [Unreleased]` above it. Write for people using Trellis, not for developers.
   - README status line, if it names a version.
   - `git commit -m "chore(release): vX.Y.Z"`.
2. Check it locally: `python3 scripts/release_tool.py check-version vX.Y.Z` prints nothing and exits 0.
3. Run the tests locally (see [BUILDING.md](BUILDING.md)), or Actions → CI → Run workflow on `develop`. Open a pull
   request from `develop` to `main` titled "Release vX.Y.Z" and merge it (merge commit).
   Optional: Actions → Release → Run workflow on `main`, **Publish** unticked, for a dry run of the builds.
4. Actions → Release → Run workflow, branch `main`, tick **Publish**. It:
   1. checks `MARKETING_VERSION` and that the CHANGELOG has a dated section for it, and refuses a branch other than
      `main` or a version already released;
   2. runs the whole CI workflow (package, app and script tests, string catalog check);
   3. builds `Trellis-X.Y.Z-apple-silicon.dmg` (arm64) and `Trellis-X.Y.Z-intel.dmg` (x86_64) with
      `scripts/build-release.sh`, each with a `.sha256` file;
   4. tags the commit `vX.Y.Z` and creates the GitHub Release from the CHANGELOG section plus install help, with the
      four files attached.
5. `git fetch --tags` to get the new tag.
6. Bring `develop` level with `main`: `git checkout develop && git merge main && git push`.
7. Download one disk image, open it on a Mac and check the version in Settings → About.

Dry run without releasing: Actions → Release → Run workflow with **Publish** unticked (any branch). It checks the
version in `project.yml`, tests and builds both disk images (downloadable from the run as artifacts) but doesn't tag or
publish.

Building a disk image locally: `scripts/build-release.sh arm64` (or `x86_64`); output in `build/release/`.

## If a release goes wrong

- **The workflow failed before Publish:** nothing was tagged or released. Fix through a `hotfix/…` pull request to
  `main`, then run the Release workflow again.
- **A bad build was published:** don't replace files under an existing tag; people may have downloaded them. Fix and
  release the next PATCH version. Mark the bad release as a pre-release or edit its notes to point to the fix.

## Signing and Gatekeeper

Release builds are **ad-hoc signed and not notarized** ([ADR 0009](../decisions/0009-binary-releases.md)). The first
time someone opens a downloaded copy, macOS says it can't check Trellis for malicious software. They close the message,
open System Settings → Privacy & Security and click **Open Anyway** (once). The release notes say this.

Notarizing needs an Apple Developer ID certificate and Apple ID credentials stored as repository secrets; the Build
job is where `codesign --options runtime` with that identity and `xcrun notarytool submit --wait` plus `xcrun stapler
staple` would go. Not set up.

## Intel builds

The Intel disk image is cross-compiled on GitHub's Apple silicon runner and isn't run by the tests there. The build
script checks the binary's architecture and version; an Intel Mac smoke test (launch, add a task, quit, relaunch)
before announcing a release is worth the minute.
