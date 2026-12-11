#!/bin/sh
# Builds a Release Trellis.app for one architecture and packs it in a disk image.
#   scripts/build-release.sh arm64|x86_64 [output-dir]   (default output: build/release)
# Writes Trellis-<version>-apple-silicon.dmg or Trellis-<version>-intel.dmg plus a .sha256 file.
# The version comes from MARKETING_VERSION in project.yml; the build number is the commit count.
# Ad-hoc signed, not notarized (docs/development/RELEASING.md).
set -eu

arch=${1:?usage: scripts/build-release.sh arm64|x86_64 [output-dir]}
out=${2:-build/release}
case "$arch" in
    arm64) label=apple-silicon ;;
    x86_64) label=intel ;;
    *) echo "error: architecture must be arm64 or x86_64" >&2; exit 2 ;;
esac

cd "$(dirname "$0")/.."
version=$(sed -n 's/^ *MARKETING_VERSION: *"\{0,1\}\([^" ]*\).*/\1/p' project.yml | head -n 1)
build=$(git rev-list --count HEAD)
derived=build/release-dd/$arch
mkdir -p "$out"

xcodebuild -project Trellis.xcodeproj -scheme Trellis -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$derived" \
    ARCHS="$arch" ONLY_ACTIVE_ARCH=NO CURRENT_PROJECT_VERSION="$build" \
    CODE_SIGN_IDENTITY=- SWIFT_TREAT_WARNINGS_AS_ERRORS=YES \
    -quiet build

app=$derived/Build/Products/Release/Trellis.app
built=$(lipo -archs "$app/Contents/MacOS/Trellis")
[ "$built" = "$arch" ] || { echo "error: built for '$built', expected '$arch'" >&2; exit 1; }
shown=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
[ "$shown" = "$version" ] || { echo "error: app says $shown, project.yml says $version" >&2; exit 1; }

codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp -R "$app" "$stage/"
ln -s /Applications "$stage/Applications"
dmg=$out/Trellis-$version-$label.dmg
hdiutil create -volname "Trellis $version" -srcfolder "$stage" -format UDZO -fs HFS+ -ov "$dmg" >/dev/null
(cd "$out" && shasum -a 256 "$(basename "$dmg")" > "$(basename "$dmg").sha256")
echo "$dmg (build $build, $arch)"
