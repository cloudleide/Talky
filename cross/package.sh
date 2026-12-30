#!/bin/bash
# Tests, builds and packages Talky for the system this runs on: Linux, or Windows in Git Bash.
set -euo pipefail
cd "$(dirname "$0")"
version=$(sed -n 's/.*<key>CFBundleShortVersionString<\/key><string>\([^<]*\)<.*/\1/p' ../Resources/Info.plist)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
out=target/release
dist=$PWD/../.dist.noindex
if [[ "$(uname -s)" == Linux ]]; then
    name="Talky-$version-linux-x64" archive="$dist/Talky-$version-linux-x64.tar.gz" tests=$out/talky-tests
else
    name="Talky-$version-windows-x64" archive="$dist/Talky-$version-windows-x64.zip" tests=$out/talky-tests.exe
fi
rm -rf target/package target/unpacked
mkdir -p "$dist" target/unpacked
# CI sets this only after restoring the package and test program built from the same inputs and compiler.
if [[ "${TALKY_PREBUILT:-}" != true ]]; then
    # Let Cargo compile the app and test harness together.
    cargo build --release --locked --bins --tests
    built=$(cargo test --release --locked --no-run --message-format=json | sed -n 's/.*"executable":"\([^"]*\)".*/\1/p' | tail -1)
    cp "${built//\\\\//}" "$tests"
    stage="target/package/$name"
    mkdir -p "$stage"
    cp -R "$out/licenses" "$stage/"
    cp ../LICENSE "$stage/licenses/LICENSE.talky"
    cp ../NOTICE "$stage/licenses/NOTICE.talky"
    rm -f "$archive"
    if [[ "$(uname -s)" == Linux ]]; then
        cp "$out/talky" "$out"/*.so talky.desktop "$stage/"
        gzip=$(command -v pigz || command -v gzip)
        tar -I "$gzip" -cf "$archive" -C target/package "$name"
    else
        cp "$out/talky.exe" "$out"/*.dll "$stage/"
        (cd target/package && 7z a -bso0 -tzip "$archive" "$name")
    fi
fi
# Check the copy a user would unpack, away from the build folder.
app=$PWD/target/unpacked/$name
if [[ "$(uname -s)" == Linux ]]; then
    tar -xzf "$archive" -C target/unpacked
    # The app finds its libraries next to itself, wherever it is unpacked.
    readelf -d "$app/talky" | grep -q 'RUNPATH.*\$ORIGIN'
else
    7z x -bso0 -otarget/unpacked "$archive"
fi
test -s "$app/licenses/crates/crates.txt"
test -s "$app/licenses/LICENSE.talky"
test -z "$(find "$app" -name '*.gguf*')"
# The test program uses the packaged libraries as well.
PATH="$app:$PATH" LD_LIBRARY_PATH="$app" "$tests"
"$app/talky" --smoke-test
