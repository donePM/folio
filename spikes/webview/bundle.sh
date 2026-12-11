#!/usr/bin/env bash
# Builds build/WebViewSpike.app (release, .md document type, ad hoc signed) and the 100-KB fixtures in build/.
# Extra arguments go to swift build, e.g. --disable-sandbox.
set -euo pipefail
cd "$(dirname "$0")"
export SDKROOT="${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
out=../../build
app=$out/WebViewSpike.app

[ -f ../vendor/katex/katex.min.js ] || ../vendor.sh
swift build -c release "$@"
bin=$(swift build -c release --show-bin-path "$@")/WebViewSpike

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/web"
cp "$bin" "$app/Contents/MacOS/"
cp -R ../template ../vendor "$app/Contents/Resources/web/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>app.folio.spike.webview</string>
    <key>CFBundleName</key><string>WebViewSpike</string>
    <key>CFBundleExecutable</key><string>WebViewSpike</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.0.1</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key><string>Markdown</string>
            <key>CFBundleTypeRole</key><string>Viewer</string>
            <key>LSHandlerRank</key><string>Alternate</string>
            <key>LSItemContentTypes</key><array><string>net.daringfireball.markdown</string></array>
        </dict>
    </array>
    <key>UTImportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key><string>net.daringfireball.markdown</string>
            <key>UTTypeDescription</key><string>Markdown</string>
            <key>UTTypeConformsTo</key><array><string>public.plain-text</string></array>
            <key>UTTypeTagSpecification</key>
            <dict><key>public.filename-extension</key><array><string>md</string><string>markdown</string></array></dict>
        </dict>
    </array>
</dict>
</plist>
PLIST
plutil -lint "$app/Contents/Info.plist" >/dev/null
codesign --force --sign - "$app"

# 100-KB fixture without Mermaid (NFR-1); a copy for the second window, since an open document only gets focused.
chunk='## Abschnitt

Folio zeigt Markdown-Dateien schnell an. Dieser Absatz ist Fülltext für die Messung des Kaltstarts, mit **fett**, *kursiv* und `Code`.

- Punkt eins
- Punkt zwei mit etwas mehr Text, damit die Zeile umbricht und das Layout zu tun hat

```swift
let greeting = "Hallo, Folio"
print(greeting)
```

'
: > "$out/fixture-100k.md"
while [ "$(wc -c < "$out/fixture-100k.md")" -lt 102400 ]; do printf '%s' "$chunk" >> "$out/fixture-100k.md"; done
cp "$out/fixture-100k.md" "$out/fixture-100k-b.md"
echo "built $app and $out/fixture-100k{,-b}.md"
