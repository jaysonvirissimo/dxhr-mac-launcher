#!/bin/bash
# Builds and runs the launcher's tests. They do not start the game.
set -euo pipefail

project="$(cd "$(dirname "$0")/.." && pwd -P)"
out="$project/build/tests"
mkdir -p "$out"

xcrun swiftc -swift-version 6 -target arm64-apple-macos26.0 \
    -module-cache-path "$project/build/swift-cache" \
    -o "$out/preferences_test" \
    "$project/launcher/Preferences.swift" "$project/launcher/tests/preferences_test.swift"
"$out/preferences_test"
