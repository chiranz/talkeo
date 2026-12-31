#!/bin/bash
# Builds build/TinyFlow.app. Signs with the "TinyFlow Local" certificate if you have one, otherwise ad-hoc.
set -euo pipefail
cd "$(dirname "$0")/.."
# Also after an update that needs another version of the engine.
[ "$(cat Vendor/CTinyASR.xcframework/COMMIT 2>/dev/null)" = "$(tr -d '[:space:]' < scripts/tinyasr-commit.txt)" ] || scripts/build-engine.sh
swift build -c release --product TinyFlow
APP=build/TinyFlow.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Models"
cp "$(swift build -c release --show-bin-path)/TinyFlow" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/TinyFlow.icns "$APP/Contents/Resources/"
cp Vendor/Models/* "$APP/Contents/Resources/Models/"
cp Vendor/TinyASR-LICENSE "$APP/Contents/Resources/"
if security find-identity -p codesigning | grep -q '"TinyFlow Local"'; then ID="TinyFlow Local"; else
  ID=-; echo "note: ad-hoc signed, so macOS will ask for Accessibility again after each rebuild (see docs/troubleshooting.md)"; fi
codesign --force --sign "$ID" "$APP"
echo "built $PWD/$APP"
