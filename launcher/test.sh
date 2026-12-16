#!/bin/bash
# Builds and runs the launcher's tests. They do not start the game.
set -euo pipefail

project="$(cd "$(dirname "$0")/.." && pwd -P)"
out="$project/build/tests"
mkdir -p "$out"

# run_test <name> <source>: builds tests/<name>.swift with the source it tests
run_test() {
    xcrun swiftc -swift-version 6 -target arm64-apple-macos26.0 \
        -module-cache-path "$project/build/swift-cache" \
        -o "$out/$1" "$project/launcher/$2" "$project/launcher/tests/$1.swift"
    "$out/$1"
}
run_test preferences_test Preferences.swift
run_test log_report_test LogReport.swift
