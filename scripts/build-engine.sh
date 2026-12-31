#!/bin/bash
# Mac only: builds the speech engine for Apple Silicon and wraps it for Swift, in Vendor/CTinyASR.xcframework.
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/common.sh
fetch_tinyasr
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT

(cd Vendor/tinyasr && MACOSX_DEPLOYMENT_TARGET=14.0 run_cargo build --release --features c-api \
  --target aarch64-apple-darwin --target-dir "$WORK/target")

# Written by hand rather than with xcodebuild, so only the Swift command line tools are needed.
FRAMEWORK=Vendor/CTinyASR.xcframework
rm -rf "$FRAMEWORK"; mkdir -p "$FRAMEWORK/macos-arm64/Headers"
cp "$WORK/target/aarch64-apple-darwin/release/libtinyasr.a" "$FRAMEWORK/macos-arm64/"
cp Vendor/tinyasr/include/*.h "$FRAMEWORK/macos-arm64/Headers/"
printf 'module CTinyASR {\n  header "tinyasr.h"\n  export *\n}\n' > "$FRAMEWORK/macos-arm64/Headers/module.modulemap"
cp Resources/CTinyASR-Info.plist "$FRAMEWORK/Info.plist"
# Written last, so that an interrupted build starts over.
cp Vendor/tinyasr/COMMIT "$FRAMEWORK/COMMIT"
