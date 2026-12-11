#!/usr/bin/env bash
# Writes the app icon into the given Resources folder: Assets.car via actool, else Folio.icns as fallback.
set -euo pipefail
cd "$(dirname "$0")/.."
res=${1:?usage: scripts/icon.sh <Resources>}
mkdir -p "$res"

if actool=$(xcrun --find actool 2>/dev/null); then
    "$actool" --compile "$res" --app-icon Folio --include-all-app-icons --platform macosx \
        --minimum-deployment-target 26.0 --output-partial-info-plist "${TMPDIR:-/tmp}/folio-icon.plist" design/Folio.icon >/dev/null
    echo "icon: Assets.car (actool)"
else
    # shortcut: Fallback ohne Glas-Effekt und Varianten, ersetzen, sobald actool (Xcode) im Build verfügbar ist
    tmp=$(mktemp -d "${TMPDIR:-/tmp}/folio-icon.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    swift -module-cache-path "$tmp/cache" scripts/render-icon.swift design/Folio.icon/Assets "$res/Folio.icns"
    echo "icon: Folio.icns (fallback, no actool)"
fi
