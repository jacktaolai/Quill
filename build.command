#!/bin/zsh
set -eu
cd "${0:A:h}"
app="$PWD/Quill.app"
mkdir -p .build "$app/Contents/"{MacOS,Resources}
export MACOSX_DEPLOYMENT_TARGET=14.0
sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk
if [[ -d "$sdk" ]]; then export SDKROOT="$sdk"; fi
if [[ "${1:-}" == --universal ]]; then
    for arch in arm64 x86_64; do
        swiftc -O -whole-module-optimization -target "$arch-apple-macosx14.0" Sources/*.swift -o ".build/Quill.$arch"
    done
    xcrun lipo -create .build/Quill.arm64 .build/Quill.x86_64 -output .build/Quill
    xcrun strip -x .build/Quill
else
    swiftc Sources/*.swift -o .build/Quill
fi
swift Tools/Icon.swift
iconutil -c icns .build/Quill.iconset -o "$app/Contents/Resources/Quill.icns"
cp Info.plist "$app/Contents/"
mv -f .build/Quill "$app/Contents/MacOS/Quill"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ $# == 0 ]]; then open "$app"; fi
