#!/bin/bash
# Builds build/ClearHertz.app for Apple silicon and Intel Macs. Usage: scripts/build-app.sh [version]
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:-0.0.0}
app=build/ClearHertz.app

build=(swift build -c release --arch arm64 --arch x86_64 --product ClearHertz)
"${build[@]}"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$("${build[@]}" --show-bin-path)/ClearHertz" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" "$app/Contents/Info.plist"
# "-" signs without an Apple account, which Apple silicon Macs need to run it at all.
codesign --force --sign - --entitlements Resources/ClearHertz.entitlements "$app"
echo "Built $app ($version)"
