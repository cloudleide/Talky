#!/bin/bash
# Build the UI with a test entry point, separate defaults and no microphone or status item.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d "$PWD/.build.noindex/interface.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
app=$tmp/Interface.app
ditto .build.noindex/Talky.app "$app"
plutil -replace CFBundleIdentifier -string "local.talky.uiTest.$(uuidgen)" "$app/Contents/Info.plist"
sources=()
for file in Sources/Talky/*.swift; do
    if [[ $file != Sources/Talky/main.swift ]]; then sources+=("$file"); fi
done
swiftc -j 4 -parse-as-library -swift-version 5 -target arm64-apple-macos14.0 -module-cache-path "$PWD/.build.noindex/modules" \
    -import-objc-header include/transcribe.h -L "$app/Contents/Frameworks" -ltranscribe \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks Tests/Interface.swift "${sources[@]}" -o "$app/Contents/MacOS/Talky"
codesign --force --sign - "$app"
"$app/Contents/MacOS/Talky" -AppleLanguages "(de)" -AppleLocale de_DE
"$app/Contents/MacOS/Talky" -AppleLanguages "(en)" -AppleLocale en_US
