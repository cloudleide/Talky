#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

# aws-lc-sys records an NTFS short path to universal_crypto.rs. The cache keeps
# -sys sources but drops aws-lc-rs, so extraction alone can turn AWS-LC~2.0
# into AWS-LC~1.0. Reserve the same two directory names before every restore.
# Cargo still unpacks and validates missing sources (no .cargo-ok is created).
registry=${CARGO_HOME:-"$HOME/.cargo"}/registry/src/index.crates.io-1949cf8c6b5b557f
for crate in aws-lc-rs aws-lc-sys; do
    version=$(awk -F '"' -v crate="$crate" '/^name = / {name=$2} /^version = / && name == crate {print $2; exit}' Cargo.lock)
    if [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        mkdir -p "$registry/$crate-$version"
    fi
done
