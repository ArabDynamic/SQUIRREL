#!/usr/bin/env bash
# Local packaging only. Never publishes or registers a second copy of the app.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build dist
work="$(mktemp -d "$PWD/.build/release.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
SQUIRREL_OUTPUT_DIR="$work" ./build.sh
app="$work/SQUIRREL.app"
version="$(tr -d '[:space:]' < VERSION)"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")" = "${version%%-*}"
archive="SQUIRREL-$version-macOS-arm64.zip"
ditto -c -k --norsrc --keepParent "$app" "$work/$archive"
ditto -x -k "$work/$archive" "$work/check"
restored="$work/check/SQUIRREL.app"
codesign --verify --strict --deep "$restored"
cmp LICENSE "$restored/Contents/Resources/LICENSE"
for binary in MacOS/SQUIRREL Helpers/squirrel; do
    test "$(lipo -archs "$restored/Contents/$binary")" = arm64
done
"$restored/Contents/Helpers/squirrel" --inspect README.md
"$restored/Contents/MacOS/SQUIRREL" --selftest
(
    cd "$work"
    shasum -a 256 "$archive" > SHA256SUMS.txt
    shasum -a 256 -c SHA256SUMS.txt
)
mv "$work/$archive" "$work/SHA256SUMS.txt" dist/
echo "Ready in dist/ · $archive and SHA256SUMS.txt"
