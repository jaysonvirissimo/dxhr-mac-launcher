#!/bin/bash
# Makes the download for a release: build/release/<name>.zip and its SHA-256.
# It makes no tag and uploads nothing.
#
# The version is CFBundleShortVersionString in launcher/Info.plist. The runtime
# must be the commit in launcher/runtime.conf, without changes.
set -euo pipefail

project="$(cd "$(dirname "$0")/.." && pwd -P)"
# shellcheck source=runtime.conf
source "$project/launcher/runtime.conf"
fail() { printf '%s\n' "$1" >&2; exit 1; }

[[ -z "$(git -C "$project" status --porcelain)" ]] || fail 'This repository has changes. Commit them first.'

"$project/launcher/test.sh"
"$project/launcher/build.sh"

name='DXHR Launcher.app'
app="$project/build/$name"
built="$(<"$app/Contents/Resources/mac32-commit.txt")"
[[ "$built" =~ ^[0-9a-f]{7,40}$ && "$MAC32_COMMIT" == "$built"* ]] ||
    fail "The runtime is $built. A release needs ${MAC32_COMMIT:0:7} without changes."

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
release="$project/build/release"
zip="DXHR-Launcher-$version-mac32-${MAC32_COMMIT:0:7}.zip"
# The README links to the file itself: on a release page it is folded under Assets.
grep -qF "/releases/download/v$version/$zip" "$project/README.md" ||
    fail "The download link in README.md is not for $zip. Change it first."
rm -rf "$release"
mkdir -p "$release"
ditto -c -k --norsrc --noextattr --noqtn --keepParent "$app" "$release/$zip"
(cd "$release" && shasum -a 256 "$zip" > "$zip.sha256")

# Check what a player gets, not what was packed.
check="$(mktemp -d "${TMPDIR:-/tmp}/dxhr-release.XXXXXX")"
trap 'rm -rf "$check"' EXIT
ditto -x -k "$release/$zip" "$check"
codesign --verify --deep --strict "$check/$name"
diff -r "$app" "$check/$name"
for file in MacOS/DXHRLauncher Resources/LICENSE Resources/mac32-COPYING Resources/mac32-NOTICE \
    Resources/mac32-third-party.md Resources/LICENSE-Steamworks.NET.txt Helpers/Mac32.app/Contents/MacOS/mac32 \
    Helpers/Mac32.app/Contents/MacOS/guest/libmac32{rt,cxx,cxx2,ios}.dylib; do
    [[ -s "$check/$name/Contents/$file" ]] || fail "The download does not have $file."
done
if grep -r -a -l -E "/Users/[A-Za-z0-9]" "$check/$name"; then fail 'The files above contain a home folder path.'; fi

printf '\nRelease: %s\n' "$release/$zip"
cat "$release/$zip.sha256"
