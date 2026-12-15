#!/bin/sh
# Run from the project root. Cache the official release archive, never a mutable framework.
set -eu
version=2.11.0
sha=34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e
archive="Sparkle-$version.tar.xz"
mkdir -p build/deps
cd build/deps
if [ ! -f "$archive" ]; then
    if [ "${SPARKLE_OFFLINE:-0}" = 1 ]; then
        echo "Offline build requires build/deps/$archive" >&2
        exit 1
    fi
    tmp=$(mktemp "./$archive.XXXXXX")
    trap 'rm -f "$tmp"' EXIT
    curl --fail --silent --show-error --location --proto '=https' --retry 2 \
        "https://github.com/sparkle-project/Sparkle/releases/download/$version/$archive" -o "$tmp"
    echo "$sha  $tmp" | shasum -a 256 -c -
    mv "$tmp" "$archive"
fi
echo "$sha  $archive" | shasum -a 256 -c -
mkdir -p Sparkle
tar -xf "$archive" -C Sparkle Sparkle.framework LICENSE bin
codesign --verify --deep --strict Sparkle/Sparkle.framework
