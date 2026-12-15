#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="$PWD/.build/cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$CLANG_MODULE_CACHE_PATH"
mkdir -p .artifacts .build/cache
config=${1:-release}
case "$config" in debug|release) ;; *) exit 2 ;; esac
# This package has no dependencies or build plugins. Only opt out of a second
# SwiftPM sandbox if the host already isolates the package manifest.
cue_swift_build() {
    if [[ "${CUE_NESTED_BUILD:-0}" == 1 ]]; then
        swift build --disable-sandbox "$@"
    else
        swift build "$@"
    fi
}
cue_swift_build --product Cue -j 2 -c "$config" --cache-path "$PWD/.build/swiftpm" -Xswiftc -file-prefix-map -Xswiftc "$PWD=." -Xswiftc -debug-prefix-map -Xswiftc "$PWD=."
binary=$(cue_swift_build -c "$config" --cache-path "$PWD/.build/swiftpm" --show-bin-path)
stage=$(mktemp -d "$PWD/.artifacts/build.XXXXXXXX")
swift scripts/icon.swift "$stage/Cue.iconset"
python3 scripts/bundle.py "$binary/Cue" "$stage" "$config"
python3 scripts/check-package.py "$stage"/Cue-*.zip
ln -sfn "$(basename "$stage")" .artifacts/latest
