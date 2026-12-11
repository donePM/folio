#!/usr/bin/env bash
# Loads (when web/vendor/VERSIONS is missing or outdated) KaTeX, Mermaid, highlight.js and morphdom in fixed versions into web/vendor/ and checks their SHA-256.
set -euo pipefail
cd "$(dirname "$0")/../web"

KATEX=0.16.22
KATEX_SHA=e9e0d167db3175481cbadaff38e8d90b130f6a3ddb451a47e43c577fd511f365
MERMAID=11.12.0
MERMAID_SHA=07e37dfa97b337ccc85365d57eddf99b9706f09db3b59b260d0333b23b343c4b
HLJS=11.12.0
HLJS_SHA=8ab71eb09c51f501e5e25157d9cff100e46cc29bcbfc744d0b746d451fca7f53
HLJS_LIGHT_SHA=3a9a5def8b9c311e5ae43abde85c63133185eed4f0d9f67fea4b00a8308cf066
HLJS_DARK_SHA=9f208d022102b1d0c7aebfecd8e42ca7997d5de636649d2b31ea63093d809019
MORPHDOM=2.7.8
MORPHDOM_SHA=1bea1e3733860f75e851bf53e2cd97af8bd24d88e70f15cc643f4a737cd2fe2a

# The stamp records what web/vendor/ holds; a changed version or SHA above loads everything again.
stamp="katex $KATEX $KATEX_SHA
mermaid $MERMAID $MERMAID_SHA
highlight.js $HLJS $HLJS_SHA $HLJS_LIGHT_SHA $HLJS_DARK_SHA
morphdom $MORPHDOM $MORPHDOM_SHA"
[ "$(cat vendor/VERSIONS 2>/dev/null)" = "$stamp" ] && exit 0

tmp=$(mktemp -d "${TMPDIR:-/tmp}/folio-vendor.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

fetch() { # url sha file
    curl -fsSL -o "$3" "$1"
    echo "$2  $3" | shasum -a 256 -c - >/dev/null || { echo "SHA-256 mismatch: $1" >&2; exit 1; }
}

cdn=https://cdn.jsdelivr.net/npm
fetch "https://registry.npmjs.org/katex/-/katex-$KATEX.tgz" "$KATEX_SHA" "$tmp/katex.tgz"
fetch "$cdn/mermaid@$MERMAID/dist/mermaid.min.js" "$MERMAID_SHA" "$tmp/mermaid.min.js"
fetch "$cdn/@highlightjs/cdn-assets@$HLJS/highlight.min.js" "$HLJS_SHA" "$tmp/highlight.min.js"
fetch "$cdn/@highlightjs/cdn-assets@$HLJS/styles/github.min.css" "$HLJS_LIGHT_SHA" "$tmp/github.min.css"
fetch "$cdn/@highlightjs/cdn-assets@$HLJS/styles/github-dark.min.css" "$HLJS_DARK_SHA" "$tmp/github-dark.min.css"
fetch "$cdn/morphdom@$MORPHDOM/dist/morphdom-umd.min.js" "$MORPHDOM_SHA" "$tmp/morphdom-umd.min.js"

rm -rf vendor
mkdir -p vendor/katex vendor/mermaid vendor/highlight vendor/morphdom
tar -xzf "$tmp/katex.tgz" -C "$tmp" package/dist/katex.min.js package/dist/katex.min.css package/dist/fonts
cp -R "$tmp/package/dist/katex.min.js" "$tmp/package/dist/katex.min.css" "$tmp/package/dist/fonts" vendor/katex/
cp "$tmp/mermaid.min.js" vendor/mermaid/
cp "$tmp/highlight.min.js" "$tmp/github.min.css" "$tmp/github-dark.min.css" vendor/highlight/
cp "$tmp/morphdom-umd.min.js" vendor/morphdom/
echo "$stamp" > vendor/VERSIONS
echo "vendor: KaTeX $KATEX, Mermaid $MERMAID, highlight.js $HLJS, morphdom $MORPHDOM"
