#!/bin/sh
# Fills Trellis/Resources/Localizable.xcstrings from the strings in the app's code, and deletes strings the code no
# longer uses. The committed catalog is the source of truth; CI runs this and fails if the catalog changes.
#
#   scripts/sync-strings.sh                 build into build/strings, then sync
#   scripts/sync-strings.sh <DerivedData>   reuse an existing build's DerivedData (CI reuses the test build)
set -eu
cd "$(dirname "$0")/.."
CATALOG=Trellis/Resources/Localizable.xcstrings

if [ $# -ge 1 ]; then
    DERIVED=$1
else
    DERIVED=build/strings
    xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' -derivedDataPath "$DERIVED" \
        CODE_SIGNING_ALLOWED=NO build -quiet
fi

# Only the app target's strings: test code isn't shipped.
LIST=$(mktemp)
trap 'rm -f "$LIST"' EXIT
find "$DERIVED/Build/Intermediates.noindex/Trellis.build" -path '*/Trellis.build/Objects-normal/*' \
    -name '*.stringsdata' > "$LIST"
if [ ! -s "$LIST" ]; then
    echo "No .stringsdata under $DERIVED (build the Trellis scheme first)." >&2
    exit 1
fi

set --
while IFS= read -r file; do set -- "$@" --stringsdata "$file"; done < "$LIST"
xcrun xcstringstool sync "$CATALOG" "$@"
python3 scripts/catalog_tool.py prune "$CATALOG"
echo "Synced $CATALOG"
