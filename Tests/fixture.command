#!/bin/zsh
set -eu
cd "${0:A:h:h}"
app="$PWD/.build/QuillTypingTest.app"
mkdir -p "$app/Contents/MacOS"
swiftc Tests/EditorFixture.swift -o "$app/Contents/MacOS/QuillTypingTest"
cat >"$app/Contents/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>QuillTypingTest</string>
<key>CFBundleIdentifier</key><string>local.quill.TypingTest</string>
<key>CFBundleName</key><string>QuillTypingTest</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
codesign -s - -f "$app"
open "$app"
