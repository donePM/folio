#!/usr/bin/env bash
# Builds build/Folio.app (release, arm64, ad hoc signed). Extra arguments go to swift build, e.g. --disable-sandbox.
set -euo pipefail
cd "$(dirname "$0")/.."
export SDKROOT="${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
app=build/Folio.app

scripts/vendor.sh # no-op when web/vendor/ matches the pinned versions
# --force-resolved-versions: SwiftTreeSitter can only be required as branch main (Neon), so only Package.resolved pins it.
swift build -c release --arch arm64 --force-resolved-versions "$@"
bin=$(swift build -c release --arch arm64 --force-resolved-versions --show-bin-path "$@")
appex=$app/Contents/PlugIns/FolioQuickLook.appex

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/Folio" "$app/Contents/MacOS/"
cp App/Info.plist "$app/Contents/"
cp -R App/*.lproj "$app/Contents/Resources/"
cp -R web "$app/Contents/Resources/"
scripts/icon.sh "$app/Contents/Resources"
# Grammar query bundles for the editor's highlighting (FR-1.10); LanguageConfiguration looks them up in Bundle.main.
cp -R "$bin"/TreeSitterMarkdown_*.bundle "$bin"/TreeSitterYAML_*.bundle "$app/Contents/Resources/"
# Quick Look extension: SwiftPM builds it as the executable FolioQuickLook (entry _NSExtensionMain, see Package.swift).
mkdir -p "$appex/Contents/MacOS" "$appex/Contents/Resources"
cp "$bin/FolioQuickLook" "$appex/Contents/MacOS/"
cp App/QuickLook-Info.plist "$appex/Contents/Info.plist"
cp -R App/*.lproj web "$appex/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist" "$appex/Contents/Info.plist" >/dev/null
# Inside out: the extension first (sandboxed), then the app, whose seal covers the signed extension.
codesign --force --options runtime --entitlements App/QuickLook.entitlements --sign - "$appex"
codesign --force --options runtime --sign - "$app"
codesign --verify --deep --strict "$app"
echo "built $app"
