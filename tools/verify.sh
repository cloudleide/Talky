#!/bin/bash
# Checks the finished packages and runs the app that the installer would copy.
set -euo pipefail
cd "$(dirname "$0")/.."
(cd .dist.noindex && shasum -a 256 -c SHA256SUMS)
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
name=".dist.noindex/Talky-$version-arm64"
mkdir -p .build.noindex
stage=$(mktemp -d "$PWD/.build.noindex/verify.XXXXXX")
trap 'rm -rf "$stage"' EXIT
hdiutil verify -quiet "$name.dmg" &
dmg_pid=$!
status=0
pkgutil --expand-full "$name.pkg" "$stage/expanded" && APP="$stage/expanded/Payload/Talky.app" Tests/smoke.sh || status=$?
wait "$dmg_pid" || status=$?
exit "$status"
