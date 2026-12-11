#!/usr/bin/env bash
# Builds build/Folio.app (release, arm64, ad hoc signed). Extra arguments go to swift build, e.g. --disable-sandbox.
set -euo pipefail
cd "$(dirname "$0")/.."
export SDKROOT="${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
app=build/Folio.app

swift build -c release --arch arm64 "$@"
bin=$(swift build -c release --arch arm64 --show-bin-path "$@")/Folio

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/"
cp App/Info.plist "$app/Contents/"
cp -R App/*.lproj "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist" >/dev/null
codesign --force --options runtime --sign - "$app"
codesign --verify --deep --strict "$app"
echo "built $app"
