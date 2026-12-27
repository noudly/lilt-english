#!/bin/bash
# Offline toolchain only. Builds locally without touching either Input Methods directory.
set -eu
cd "$(dirname "$0")"
root="$PWD"
build="$root/.build"
out="${LILT_OUTPUT_DIR:-$root/dist}"
arch="$(uname -m)"
mkdir -p "$build/cache" "$build/packed" "$build/icons" "$out"
export CLANG_MODULE_CACHE_PATH="$build/cache"
export SWIFT_MODULECACHE_PATH="$build/cache"
compiler=(/usr/bin/xcrun swiftc -swift-version 5 -target "$arch-apple-macosx14.0" -O -whole-module-optimization -module-cache-path "$build/cache")
/usr/bin/python3 Tools/pack.py "$build/packed"
"${compiler[@]}" Sources/Core/*.swift Tests/main.swift -o "$build/check"
"$build/check" "$build/packed"
/usr/bin/xcrun swift -module-cache-path "$build/cache" Tools/Icon.swift "$build/icons"
assemble() {
    local kind="$1" exe="$2" name="$3"
    local bundle="$out/$name.app"
    local contents="$bundle/Contents" resources="$bundle/Contents/Resources"
    mkdir -p "$contents/MacOS" "$resources"
    /usr/bin/python3 Tools/info.py "$kind" "$exe" "$name" "$contents/Info.plist"
    /usr/bin/plutil -lint "$contents/Info.plist"
    cp "$build/packed/English.bin" "$build/packed/vocabulary.txt" "$build/icons/Lilt.icns" "$resources/"
    if [ "$kind" = "IME" ]; then cp "$build/icons/"LiltTemplate*.png "$resources/"; fi
    mkdir -p "$resources/Licenses"
    cp Licenses/*.txt "$resources/Licenses/"
    "${compiler[@]}" -module-name "$exe" Sources/Core/*.swift Sources/Mac/*.swift Sources/"$kind"/*.swift -framework AppKit -framework InputMethodKit -o "$contents/MacOS/$exe"
    /usr/bin/codesign --force --sign - --timestamp=none "$bundle"
    /usr/bin/codesign --verify --deep --strict --verbose=2 "$bundle"
}
assemble IME LiltEnglish "Lilt English"
assemble Preview LiltPreview "Lilt Preview 0.4"
printf '\nBuilt %s\n' "$out"
