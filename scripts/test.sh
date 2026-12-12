#!/usr/bin/env bash
# Runs the tests. SwiftPM sometimes loses the swift-testing macro plugin;
# then the build cache is cleared and the tests run again, up to three times.
set -uo pipefail
cd "$(dirname "$0")/.."
export SDKROOT="${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"

run() { swift test "$@" 2>&1 | tee .test.log | grep -E "^(✔|✘|Test run)|error: " ; }

for attempt in 1 2 3; do
    run "$@"
    if grep -q "Test run with" .test.log || ! grep -q "TestingMacros" .test.log; then break; fi
    echo "→ macro plugin missing, rebuilding ($attempt/3) …"
    rm -rf .build
done
grep -q "Test run with .* passed" .test.log
status=$?
rm -f .test.log
exit $status
