#!/bin/bash
# Builds build/Talkeo.app. Signs with the "Talkeo Local" certificate if you have one, otherwise ad-hoc.
set -euo pipefail
cd "$(dirname "$0")/.."
# Also after an update that needs another version of the engine.
[ "$(cat Vendor/CTinyASR.xcframework/COMMIT 2>/dev/null)" = "$(tr -d '[:space:]' < scripts/tinyasr-commit.txt)" ] || scripts/build-engine.sh
swift build -c release --product Talkeo
APP=build/Talkeo.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Models"
cp "$(swift build -c release --show-bin-path)/Talkeo" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/Talkeo.icns "$APP/Contents/Resources/"
cp Vendor/Models/* "$APP/Contents/Resources/Models/"
cp Vendor/TinyASR-LICENSE "$APP/Contents/Resources/"
if security find-identity -p codesigning | grep -q '"Talkeo Local"'; then ID="Talkeo Local"; else
  ID=-; echo "note: ad-hoc signed, so macOS will ask for Accessibility again after each rebuild (see docs/troubleshooting.md)"; fi
codesign --force --sign "$ID" "$APP"
echo "built $PWD/$APP"
