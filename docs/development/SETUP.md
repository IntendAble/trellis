# Development setup

1. macOS 14 or later with Xcode 16 or later (`xcodebuild -version`).
2. Install XcodeGen: `brew install xcodegen`.
3. Clone the repository and generate the project:
   ```sh
   xcodegen generate
   open Trellis.xcodeproj
   ```
4. Select the `Trellis` scheme and run. The app appears in the menu bar only (no Dock icon). Quit it from the popover's settings menu or with `killall Trellis`.

No Apple developer account is needed; builds are ad-hoc signed.

The generated `Trellis.xcodeproj` is committed so you can open it without XcodeGen, but any change to targets, files layout or build settings must be made in `project.yml` and regenerated.
