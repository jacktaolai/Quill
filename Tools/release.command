#!/bin/zsh
# Package only tracked files from the requested revision, never the working app or .env.
set -euo pipefail
cd "${0:A:h:h}"
revision=${1:-HEAD}
commit=$(git rev-parse --verify "$revision^{commit}")
out="$PWD/.build/release"
mkdir -p "$out"
stage=$(mktemp -d "$out/work.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
git archive "$commit" | tar -x -C "$stage"
(
    cd "$stage"
    version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
    name="Quill-$version-macOS-universal.zip"
    ./build.command --universal
    codesign --verify --deep --strict Quill.app
    for arch in arm64 x86_64; do
        xcrun lipo Quill.app/Contents/MacOS/Quill -verify_arch "$arch"
    done
    mkdir Quill
    mv Quill.app Quill/
    cp docs/FirstRun.txt "Quill/README.txt"
    COPYFILE_DISABLE=1 /usr/bin/zip -q -X -r "$name" Quill
    unzip -tq "$name"
    shasum -a 256 "$name" > "$name.sha256"
    mv "$name" "$name.sha256" "$out/"
)
echo "Packaged $commit in $out"
