# Building and testing

## Commands

```sh
xcodegen generate                                   # after changing project.yml
swift test --package-path Packages/TrellisCore      # domain + persistence tests
xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' test   # app + store tests
xcodebuild -project Trellis.xcodeproj -scheme Trellis -configuration Release build         # release build
python3 -m unittest discover -s scripts -p 'test_*.py'          # script tests
scripts/build-release.sh arm64                                   # disk image (arm64 or x86_64) in build/release/
```

Success: `swift test` reports no failures; `xcodebuild` ends with `** TEST SUCCEEDED **` / `** BUILD SUCCEEDED **`. Never mask the exit code (for example with `|| true`).

## Signing

The project uses ad-hoc signing (`CODE_SIGN_IDENTITY = "-"`). No team ID is required. CI tests pass `CODE_SIGNING_ALLOWED=NO`; release disk images are ad-hoc signed and not notarized ([RELEASING.md](RELEASING.md)).

## Project layout

- `project.yml` — XcodeGen spec (source of truth for the Xcode project)
- `Trellis/` — app target (App, Presentation, Resources)
- `TrellisTests/` — hosted app tests
- `Packages/TrellisCore/` — `TrellisDomain`, `TrellisPersistence` and their tests

## Continuous integration

`.github/workflows/ci.yml` runs only when started by hand (Actions → CI → Run workflow) and as part of every release; no pull request or push starts it (see [RELEASING.md](RELEASING.md#branches)). It runs on GitHub's `macos-latest` runner with the newest Xcode installed there. It:

1. installs XcodeGen and fails if the committed `Trellis.xcodeproj` differs from `xcodegen generate` output;
2. runs `swift test --package-path Packages/TrellisCore`;
3. runs the app tests with `CODE_SIGNING_ALLOWED=NO`;
4. runs the script tests and fails if `scripts/sync-strings.sh` would change the string catalog.

`.github/workflows/release.yml` runs when started by hand: it checks the version, runs the CI workflow above, builds the Apple silicon and Intel disk images and, with **Publish** ticked on `main`, tags the commit and publishes a GitHub Release. See [RELEASING.md](RELEASING.md).

The runner's Xcode may be older than a contributor's local Xcode; code must compile with the Swift 6.0 language mode features only.
