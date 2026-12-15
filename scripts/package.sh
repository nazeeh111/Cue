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
cue_swift_build --product Cue -j 2 -c "$config" --cache-path "$PWD/.build/swiftpm"
binary=$(cue_swift_build -c "$config" --cache-path "$PWD/.build/swiftpm" --show-bin-path)
stage=$(mktemp -d "$PWD/.artifacts/build.XXXXXXXX")
app="$stage/Cue.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$binary/Cue" "$app/Contents/MacOS/Cue"
install -m 644 Resources/Info.plist "$app/Contents/Info.plist"
install -m 644 LICENSE "$app/Contents/Resources/LICENSE"
plutil -lint "$app/Contents/Info.plist"
swift scripts/icon.swift "$stage/Cue.iconset"
iconutil -c icns "$stage/Cue.iconset" -o "$app/Contents/Resources/Cue.icns"
identity=${CUE_SIGN_IDENTITY:--}
if [[ "$identity" == "-" ]]; then
    codesign --force --options runtime --timestamp=none --entitlements Resources/Cue.entitlements --sign - "$app"
else
    codesign --force --options runtime --timestamp --entitlements Resources/Cue.entitlements --sign "$identity" "$app"
fi
codesign --verify --strict --verbose=2 "$app"
archive="Cue-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)-$(uname -m).zip"
ditto -c -k --keepParent --norsrc --noextattr "$app" "$stage/$archive"
(cd "$stage" && shasum -a 256 "$archive" > "$archive.sha256")
ln -sfn "$(basename "$stage")" .artifacts/latest
echo "$stage/$archive"
cat "$stage/$archive.sha256"
