#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=.build.noindex/Talky.app
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
name="Talky-$version-arm64"
codesign --verify --strict --deep "$app"
mkdir -p .dist.noindex
stage=$(mktemp -d "$PWD/.build.noindex/stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
# Join both tasks even if one fails, before using or cleaning up their output.
(
    mkdir "$stage/image"
    ditto "$app" "$stage/image/Talky.app"
    ln -s /Applications "$stage/image/Applications"
    # Newer systems fill an image without mounting it. The result is the same compressed APFS image.
    if diskutil image create from --help > /dev/null 2>&1; then
        diskutil image create from --format UDZO --volumeName "Talky $version" "$stage/image" "$stage/Talky.dmg" > /dev/null
        mv -f "$stage/Talky.dmg" ".dist.noindex/$name.dmg"
    else
        hdiutil create -quiet -ov -format UDZO -volname "Talky $version" -srcfolder "$stage/image" ".dist.noindex/$name.dmg"
    fi
) &
dmg_pid=$!
(
    # Disable relocation so Installer cannot replace another copy in a user's home.
    mkdir "$stage/root"
    ditto "$app" "$stage/root/Talky.app"
    pkgbuild --analyze --root "$stage/root" "$stage/components.plist"
    plutil -replace 0.BundleIsRelocatable -bool NO "$stage/components.plist"
    pkgbuild --root "$stage/root" --component-plist "$stage/components.plist" \
        --identifier local.talky.dictation.pkg --version "$version" --install-location /Applications ".dist.noindex/$name.pkg"
) &
pkg_pid=$!
status=0
wait "$dmg_pid" || status=$?
wait "$pkg_pid" || status=$?
if (( status != 0 )); then exit "$status"; fi
(cd .dist.noindex && shasum -a 256 "$name.dmg" "$name.pkg" > SHA256SUMS)
tools/verify.sh
