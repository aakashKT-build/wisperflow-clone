#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
repo="$PWD"

if [[ "$(uname -s)-$(uname -m)" != Darwin-arm64 ]]; then
    echo "The LocalFlow preview builds on Apple Silicon macOS." >&2
    exit 1
fi

blood_bin="${BLOOD_BIN:-$(command -v blood || true)}"
if [[ -z "$blood_bin" ]]; then blood_bin="$HOME/.blood/bin/blood"; fi
if [[ ! -x "$blood_bin" ]]; then
    echo "Install Blood 0.0.26 or set BLOOD_BIN to its executable." >&2
    exit 1
fi
blood_bin="$(cd "$(dirname "$blood_bin")" && pwd)/$(basename "$blood_bin")"

for asset in lib/libtinyasr.a models/en-ru-uk.tzf models/silero_vad.onnx tinyasr-source/LICENSE; do
    if [[ ! -s ".localflow/$asset" ]]; then
        echo "Missing .localflow/$asset. Run bash scripts/setup-tinyasr.sh." >&2
        exit 1
    fi
done

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' native/Info.plist)"
scratch="$(mktemp -d "$repo/.localflow/build-macos.XXXXXX")"
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch/src" "$scratch/image/LocalFlow.app/Contents/"{MacOS,Resources}
mkdir -p "$repo/.localflow/swift-cache" "$repo/dist"
cp native/package.blood "$scratch/package.blood"
cp src/transcription.blood src/desktop_exports.blood "$scratch/src/"
(
    cd "$scratch"
    BLOOD_OFFLINE=1 "$blood_bin" --db "$PWD/blood-db" build localflow_core --emit staticlib \
        --emit-header LocalFlowCore.h -o liblocalflow_core.a
)

app="$scratch/image/LocalFlow.app"
xcrun swiftc -swift-version 5 -O -target arm64-apple-macosx15.0 \
    -module-cache-path "$repo/.localflow/swift-cache" \
    -import-objc-header "$scratch/LocalFlowCore.h" \
    native/LocalFlow.swift native/Recorder.swift native/Desktop.swift native/Welcome.swift native/FnKey.swift \
    "$scratch/liblocalflow_core.a" .localflow/lib/libtinyasr.a \
    -o "$app/Contents/MacOS/LocalFlow"
cp native/Info.plist "$app/Contents/"
cp docs/setup.html "$app/Contents/Resources/"
cp .localflow/models/en-ru-uk.tzf .localflow/models/silero_vad.onnx "$app/Contents/Resources/"
cp .localflow/tinyasr-source/LICENSE "$app/Contents/Resources/TinyASR-LICENSE.txt"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"

ln -s /Applications "$scratch/image/Applications"
hdiutil create -quiet -srcfolder "$scratch/image" -volname "LocalFlow" -format UDZO "$scratch/LocalFlow.dmg"
image="$repo/dist/LocalFlow-$version-arm64.dmg"
mv -f "$scratch/LocalFlow.dmg" "$image"
echo "Installer ready at $image"
