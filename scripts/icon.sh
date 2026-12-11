#!/usr/bin/env bash
# Writes the app icon into the given Resources folder: Assets.car via actool, else Folio.icns as fallback.
set -euo pipefail
cd "$(dirname "$0")/.."
res=${1:?usage: scripts/icon.sh <Resources>}
mkdir -p "$res"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/folio-icon.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
target=$(plutil -extract LSMinimumSystemVersion raw App/Info.plist)

# actool can report errors on stdout with exit 0: only a written Assets.car counts.
if actool=$(xcrun --find actool 2>/dev/null) \
    && "$actool" --compile "$res" --app-icon Folio --include-all-app-icons --platform macosx \
        --minimum-deployment-target "$target" --output-partial-info-plist "$tmp/partial.plist" \
        design/Folio.icon >"$tmp/actool.log" 2>&1 \
    && test -s "$res/Assets.car"; then
    echo "icon: Assets.car (actool)"
else
    [ -n "${actool:-}" ] && { echo "icon: actool rejected design/Folio.icon, using fallback:"; cat "$tmp/actool.log"; } >&2
    # shortcut: Fallback ohne Glas-Effekt und Varianten, ersetzen, sobald actool (Xcode) im Build verfügbar ist
    swift -module-cache-path "$tmp/cache" scripts/render-icon.swift design/Folio.icon/Assets "$res/Folio.icns"
    test -s "$res/Folio.icns" || { echo "icon: no Assets.car and no Folio.icns written" >&2; exit 1; }
    echo "icon: Folio.icns (fallback, no actool)"
fi
