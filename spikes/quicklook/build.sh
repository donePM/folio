#!/usr/bin/env bash
# Spikes S3–S5: builds build/QuickLookSpike.app with Contents/PlugIns/QuickLookSpike.appex (swiftc, ad hoc signed),
# registers the extension, and writes build/QuickLookSpike.zip with the local cask build/folio-spike.rb.
# --exception: sign the extension with sandbox-exception.entitlements (S4 variant).
set -euo pipefail
cd "$(dirname "$0")"
export SDKROOT="${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
entitlements=sandbox.entitlements
[ "${1:-}" = --exception ] && entitlements=sandbox-exception.entitlements
out=$(mkdir -p ../../build && cd ../../build && pwd)
app=$out/QuickLookSpike.app
appex=$app/Contents/PlugIns/QuickLookSpike.appex
target=$(uname -m)-apple-macos26.0
swiftc() { command swiftc -module-cache-path "$out/ModuleCache" "$@"; }  # stays inside build/, also in a sandbox

[ -f ../vendor/katex/katex.min.js ] || ../vendor.sh
# S4 fixture: 32×32 red PNG next to spikes/fixtures/image.md.
mkdir -p ../fixtures/img
base64 -d > ../fixtures/img/a.png <<<'iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKklEQVR42mM4pqFBU8QwasGoBaMWjFowasGoBaMWjFowasGoBaMWDBULAI9XWD3v+PkEAAAAAElFTkSuQmCC'

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$appex/Contents/MacOS" "$appex/Contents/Resources/web"
# The host app only carries the extension; it prints a hint and exits.
echo 'print("QuickLookSpike: host of the Quick Look extension; press space on a .md file in the Finder.")' |
    swiftc -sdk "$SDKROOT" -target "$target" -O - -o "$app/Contents/MacOS/QuickLookSpike"
swiftc -sdk "$SDKROOT" -target "$target" -O -swift-version 5 -parse-as-library -application-extension \
    -module-name QuickLookSpike -Xlinker -e -Xlinker _NSExtensionMain -framework QuickLookUI \
    PreviewViewController.swift -o "$appex/Contents/MacOS/QuickLookSpike"
cp -R ../template ../vendor "$appex/Contents/Resources/web/"

plist() { # file, extra keys
    cat > "$1" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>QuickLookSpike</string>
    <key>CFBundleShortVersionString</key><string>0.0.1</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
$2
</dict>
</plist>
PLIST
    plutil -lint "$1" >/dev/null
}
plist "$app/Contents/Info.plist" '
    <key>CFBundleIdentifier</key><string>app.folio.spike.quicklook</string>
    <key>CFBundleName</key><string>QuickLookSpike</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>UTImportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key><string>net.daringfireball.markdown</string>
            <key>UTTypeDescription</key><string>Markdown</string>
            <key>UTTypeConformsTo</key><array><string>public.plain-text</string></array>
            <key>UTTypeTagSpecification</key>
            <dict><key>public.filename-extension</key><array><string>md</string><string>markdown</string></array></dict>
        </dict>
    </array>'
plist "$appex/Contents/Info.plist" '
    <key>CFBundleIdentifier</key><string>app.folio.spike.quicklook.preview</string>
    <key>CFBundleName</key><string>QuickLookSpike</string>
    <key>CFBundlePackageType</key><string>XPC!</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionPointIdentifier</key><string>com.apple.quicklook.preview</string>
        <key>NSExtensionPrincipalClass</key><string>QuickLookSpike.PreviewViewController</string>
        <key>NSExtensionAttributes</key>
        <dict>
            <key>QLSupportedContentTypes</key><array><string>net.daringfireball.markdown</string></array>
            <key>QLSupportsSearchableItems</key><false/>
        </dict>
    </dict>'

codesign --force --sign - --entitlements "$entitlements" "$appex"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
echo "signed $app with $entitlements"

ditto -c -k --keepParent "$app" "$out/QuickLookSpike.zip"
cat > "$out/folio-spike.rb" <<RUBY
# S5: local cask for the spike; install from a local tap, see docs/spikes/S0-5.md.
cask "folio-spike" do
  version "0.0.1"
  sha256 "$(shasum -a 256 "$out/QuickLookSpike.zip" | cut -d' ' -f1)"

  url "file://$out/QuickLookSpike.zip"
  name "Folio Quick Look Spike"
  desc "Ad hoc signed Quick Look extension for Markdown"
  homepage "https://github.com/donePM/folio"

  app "QuickLookSpike.app"
end
RUBY
echo "wrote $out/QuickLookSpike.zip and $out/folio-spike.rb"

# Registration needs Launch Services; inside a sandbox it fails, so only warn.
pluginkit -a "$appex" || echo "warning: pluginkit -a failed" >&2
qlmanage -r >/dev/null || echo "warning: qlmanage -r failed" >&2
pluginkit -m -v -i app.folio.spike.quicklook.preview || true
