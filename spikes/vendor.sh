#!/usr/bin/env bash
# Loads KaTeX and Mermaid in fixed versions into spikes/vendor/ and checks their SHA-256.
set -euo pipefail
cd "$(dirname "$0")"

KATEX=0.16.22
KATEX_SHA=e9e0d167db3175481cbadaff38e8d90b130f6a3ddb451a47e43c577fd511f365
MERMAID=11.12.0
MERMAID_SHA=07e37dfa97b337ccc85365d57eddf99b9706f09db3b59b260d0333b23b343c4b

tmp=$(mktemp -d "${TMPDIR:-/tmp}/folio-vendor.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

fetch() { # url sha file
    curl -fsSL -o "$3" "$1"
    echo "$2  $3" | shasum -a 256 -c - >/dev/null || { echo "SHA-256 mismatch: $1" >&2; exit 1; }
}

fetch "https://registry.npmjs.org/katex/-/katex-$KATEX.tgz" "$KATEX_SHA" "$tmp/katex.tgz"
fetch "https://cdn.jsdelivr.net/npm/mermaid@$MERMAID/dist/mermaid.min.js" "$MERMAID_SHA" "$tmp/mermaid.min.js"

rm -rf vendor
mkdir -p vendor/katex vendor/mermaid
tar -xzf "$tmp/katex.tgz" -C "$tmp" package/dist/katex.min.js package/dist/katex.min.css package/dist/fonts
cp -R "$tmp/package/dist/katex.min.js" "$tmp/package/dist/katex.min.css" "$tmp/package/dist/fonts" vendor/katex/
cp "$tmp/mermaid.min.js" vendor/mermaid/
echo "vendor: KaTeX $KATEX, Mermaid $MERMAID"
