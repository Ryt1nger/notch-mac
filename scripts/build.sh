#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v cmake >/dev/null || { echo "Install CMake: brew install cmake"; exit 1; }
PIN=9e9dcbe4f05e322a35e818c256b3e960c3a74f28
ADAPTER="$PWD/.build/mediaremote-source"
mkdir -p "$ADAPTER"
if [ ! -d "$ADAPTER/.git" ]; then git -C "$ADAPTER" init -q; fi
if ! git -C "$ADAPTER" cat-file -e "$PIN^{commit}" 2>/dev/null; then
  git -C "$ADAPTER" fetch --depth 1 https://github.com/ungive/mediaremote-adapter.git "$PIN"
fi
git -C "$ADAPTER" checkout --detach "$PIN"
cmake -S "$ADAPTER" -B "$PWD/.build/mediaremote-cmake" -DCMAKE_BUILD_TYPE=Release
cmake --build "$PWD/.build/mediaremote-cmake" --config Release --target MediaRemoteAdapter
swift build -c release
BIN="$(swift build -c release --show-bin-path)/NotchMac"
APP="dist/Notch.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/NotchMac"
cp Resources/Info.plist "$APP/Contents/Info.plist"
ditto ".build/mediaremote-cmake/MediaRemoteAdapter.framework" "$APP/Contents/Resources/MediaRemoteAdapter.framework"
cp "$ADAPTER/bin/mediaremote-adapter.pl" "$APP/Contents/Resources/"
cp "$ADAPTER/LICENSE" "$APP/Contents/Resources/MediaRemoteAdapter-LICENSE.txt"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "Built $APP"
