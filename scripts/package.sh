#!/bin/bash
set -euo pipefail

project="$(cd "$(dirname "$0")/.." && pwd)"
destination="${1:-$project/dist}"
mkdir -p "$destination"
destination="$(cd "$destination" && pwd)"

sources="$project/Sources"
plutil -lint "$sources/Info.plist"
version="$(plutil -extract CFBundleShortVersionString raw "$sources/Info.plist")"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/aerial-build.XXXXXXXX")"
trap 'rm -rf "$scratch"' EXIT

app="$scratch/航拍壁纸.app"
executable="$app/Contents/MacOS/AerialSchedule"
mkdir -p "$(dirname "$executable")"
cp "$sources/Info.plist" "$app/Contents/Info.plist"
mkdir -p "$app/Contents/Resources"
cp "$project/Resources/AppIcon.icns" "$app/Contents/Resources/"

# The bundle requires macOS 27, while the scheduler self-test also runs on older CI hosts.
if [[ -n "${SWIFTC:-}" ]]; then
    compiler="$SWIFTC"
else
    compiler="$(xcrun --find swiftc)"
fi
sdk="${SDKROOT:-}"
if [[ -z "$sdk" ]]; then sdk="$(xcrun --sdk macosx --show-sdk-path)"; fi
"$compiler" -sdk "$sdk" -target arm64-apple-macos14.0 -O \
    -module-cache-path "$scratch/modules" "$sources/"*.swift -o "$executable"

codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"
"$executable" --self-test

archive="$destination/AppleAerialSchedule-$version-macos-arm64.zip"
ditto -c -k --keepParent "$app" "$scratch/release.zip"
unzip -tq "$scratch/release.zip"
mv -f "$scratch/release.zip" "$archive"
printf '%s\n' "$archive"
