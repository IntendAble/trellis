# Building and testing

## Commands

```sh
xcodegen generate                                   # after changing project.yml
swift test --package-path Packages/TrellisCore      # domain + persistence tests
xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' test   # app + store tests
xcodebuild -project Trellis.xcodeproj -scheme Trellis -configuration Release build         # release build
```

Success: `swift test` reports no failures; `xcodebuild` ends with `** TEST SUCCEEDED **` / `** BUILD SUCCEEDED **`. Never mask the exit code (for example with `|| true`).

## Signing

The project uses ad-hoc signing (`CODE_SIGN_IDENTITY = "-"`). No team ID is required. CI passes `CODE_SIGNING_ALLOWED=NO`.

## Project layout

- `project.yml` — XcodeGen spec (source of truth for the Xcode project)
- `Trellis/` — app target (App, Presentation, Resources)
- `TrellisTests/` — hosted app tests
- `Packages/TrellisCore/` — `TrellisDomain`, `TrellisPersistence` and their tests

## Continuous integration

`.github/workflows/ci.yml` runs on every push to `main` and every pull request, on GitHub's `macos-latest` runner with the newest Xcode installed there. It:

1. installs XcodeGen and fails if the committed `Trellis.xcodeproj` differs from `xcodegen generate` output;
2. runs `swift test --package-path Packages/TrellisCore`;
3. runs the app tests with `CODE_SIGNING_ALLOWED=NO`.

The runner's Xcode may be older than a contributor's local Xcode; code must compile with the Swift 6.0 language mode features only.
