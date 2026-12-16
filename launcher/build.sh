#!/bin/bash
# Builds "build/DXHR Launcher.app": the Swift launcher with the mac32 runtime in it.
#
#   launcher/build.sh [--no-runtime-build]
#
# The runtime source is $MAC32_DIR, or the clone next to this repository
# (../mac32, for development), or a checkout in mac32/ of the commit that
# launcher/runtime.conf gives (made when it is absent). The runtime is built
# with Xcode 26.2, because newer versions do not link 32-bit code. The launcher
# itself is built with the default Xcode.
set -euo pipefail

build_runtime=1
for argument in "$@"; do
    case $argument in
    --no-runtime-build) build_runtime=0 ;;
    *) printf 'Usage: %s [--no-runtime-build]\n' "$0" >&2; exit 2 ;;
    esac
done

project="$(cd "$(dirname "$0")/.." && pwd -P)"
legacy_developer_dir="${MAC32_DEVELOPER_DIR:-/Applications/Xcode-26.2.app/Contents/Developer}"

# shellcheck source=runtime.conf
source "$project/launcher/runtime.conf"

if [[ -n "${MAC32_DIR:-}" ]]; then
    runtime="$MAC32_DIR"
elif [[ -f "$project/../mac32/Makefile" ]]; then
    runtime="$project/../mac32"
else
    runtime="$project/mac32"
    if [[ ! -d "$runtime" ]]; then
        git clone "$MAC32_REPOSITORY" "$runtime"
    fi
    if [[ "$(git -C "$runtime" rev-parse HEAD)" != "$MAC32_COMMIT" ]]; then
        if [[ -n "$(git -C "$runtime" status --porcelain --untracked-files=no)" ]]; then
            printf '%s has changes. Commit or remove them, then build again.\n' "$runtime" >&2
            exit 1
        fi
        git -C "$runtime" cat-file -e "$MAC32_COMMIT^{commit}" 2>/dev/null || git -C "$runtime" fetch origin
        git -C "$runtime" checkout --detach "$MAC32_COMMIT"
    fi
fi
if [[ ! -f "$runtime/Makefile" ]]; then
    printf 'No mac32 source at %s.\n' "$runtime" >&2
    exit 1
fi
runtime="$(cd "$runtime" && pwd -P)"
head="$(git -C "$runtime" rev-parse HEAD)"
commit="$(git -C "$runtime" rev-parse --short HEAD)"
if [[ -n "$(git -C "$runtime" status --porcelain --untracked-files=no)" ]]; then
    commit="$commit+changes"
fi
printf 'mac32 source: %s (%s)\n' "$runtime" "$commit"
if [[ "$head" != "$MAC32_COMMIT" ]]; then
    printf 'Note: launcher/runtime.conf gives %s. Change it when this runtime is the one to keep.\n' "${MAC32_COMMIT:0:7}"
fi

if [[ $build_runtime == 1 ]]; then
    # A build replaces the engine file. Do not do that below a game that runs.
    if pgrep -x mac32 >/dev/null; then
        printf 'A mac32 process is running. Quit the game, then build again.\n' >&2
        exit 1
    fi
    if [[ ! -d "$legacy_developer_dir" ]]; then
        printf 'Xcode 26.2 is necessary to build mac32 (%s is absent).\n' "$legacy_developer_dir" >&2
        printf 'Set MAC32_DEVELOPER_DIR, or use --no-runtime-build with a runtime that is built.\n' >&2
        exit 1
    fi
    llvm="${LLVM:-$HOME/Developer/mac32-deps/llvm-project}"
    if [[ ! -f "$runtime/guest/libmac32cxx2.dylib" && ! -d "$llvm" ]]; then
        printf 'The guest C++ libraries need the LLVM source at %s (refer to the mac32 README).\n' "$llvm" >&2
        exit 1
    fi
    DEVELOPER_DIR="$legacy_developer_dir" make -C "$runtime" app
fi

engine="$runtime/Mac32.app/Contents/MacOS/mac32"
if [[ ! -x "$engine" ]]; then
    printf 'No built runtime at %s.\n' "$runtime/Mac32.app" >&2
    exit 1
fi

app="$project/build/DXHR Launcher.app"
helper="$app/Contents/Helpers/Mac32.app"
if pgrep -f "$helper/Contents/MacOS/mac32" >/dev/null; then
    printf 'The game runs from %s. Quit it, then build again.\n' "$app" >&2
    exit 1
fi
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$helper/Contents/MacOS/guest"

cp "$project/launcher/Info.plist" "$app/Contents/Info.plist"
# The runtime keeps its identity (the launcher finds a running session by it).
# It does not offer to open documents.
cp "$runtime/Mac32.app/Contents/Info.plist" "$helper/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Delete :CFBundleDocumentTypes' "$helper/Contents/Info.plist"
cp "$engine" "$helper/Contents/MacOS/mac32"
# Without the debug map, which names the build folder (a home folder path). The
# function names stay, for the stack traces in the session log.
strip -S "$helper/Contents/MacOS/mac32"
for library in libmac32rt libmac32cxx libmac32cxx2 libmac32ios; do
    cp "$runtime/Mac32.app/Contents/MacOS/guest/$library.dylib" "$helper/Contents/MacOS/guest/"
done

cp "$project/LICENSE" "$app/Contents/Resources/LICENSE"
cp "$runtime/COPYING" "$app/Contents/Resources/mac32-COPYING"
cp "$runtime/NOTICE" "$app/Contents/Resources/mac32-NOTICE"
cp "$runtime/third_party/README.md" "$app/Contents/Resources/mac32-third-party.md"
cp "$runtime"/third_party/LICENSE* "$app/Contents/Resources/" 2>/dev/null || true
printf '%s\n' "$commit" > "$app/Contents/Resources/mac32-commit.txt"

xcrun swiftc -swift-version 6 -target arm64-apple-macos26.0 -O \
    -module-cache-path "$project/build/swift-cache" \
    -o "$app/Contents/MacOS/DXHRLauncher" \
    "$project/launcher/Launcher.swift" "$project/launcher/Preferences.swift" "$project/launcher/LogReport.swift"

# Ad hoc signatures, without the hardened runtime: the same as `make app` in
# mac32, which is the configuration the game was played with.
for library in "$helper/Contents/MacOS/guest/"*.dylib; do
    codesign --force --sign - "$library"
done
codesign --force --sign - "$helper"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"

printf '\nBuilt: %s\n' "$app"
