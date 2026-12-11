#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-}"
case "$mode" in
  ""|--without-media) ;;
  --reuse-adapter) test "$#" -eq 2 || { echo "Usage: $0 --reuse-adapter /path/Notch.app"; exit 2; };;
  *) echo "Unknown option: $mode"; exit 2;;
esac
swift build -c release
BIN="$(swift build -c release --show-bin-path)/NotchMac"
mkdir -p dist
stage="$(mktemp -d "$PWD/dist/.build.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
APP="$stage/Notch.app"
R="$APP/Contents/Resources"
F="$APP/Contents/Frameworks"
mkdir -p "$APP/Contents/MacOS" "$R" "$F"
cp "$BIN" "$APP/Contents/MacOS/NotchMac"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ "$mode" = "--reuse-adapter" ]; then
  old="$2"
  codesign --verify --deep --strict "$old"
  oldF="$old/Contents/Frameworks/MediaRemoteAdapter.framework"
  if [ ! -d "$oldF" ]; then oldF="$old/Contents/Resources/MediaRemoteAdapter.framework"; fi
  # Reusing a previously downloaded bundle must not carry its quarantine or
  # provenance metadata into a newly built and newly signed application.
  ditto --noextattr --noqtn "$oldF" "$F/MediaRemoteAdapter.framework"
  cp -X "$old/Contents/Resources/mediaremote-adapter.pl" "$R/"
  cp -X "$old/Contents/Resources/MediaRemoteAdapter-LICENSE.txt" "$R/"
elif [ "$mode" != "--without-media" ]; then
  command -v cmake >/dev/null || { echo "CMake required for full build; --without-media builds a diagnostic app with no native media, or use --reuse-adapter with a verified previous bundle."; exit 1; }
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
  ditto --noextattr --noqtn ".build/mediaremote-cmake/MediaRemoteAdapter.framework" "$F/MediaRemoteAdapter.framework"
  cp -X "$ADAPTER/bin/mediaremote-adapter.pl" "$R/"
  cp -X "$ADAPTER/LICENSE" "$R/MediaRemoteAdapter-LICENSE.txt"
fi
# `cp`/`ditto` can still derive a fresh quarantine attribute from a quarantined
# source on recent macOS releases. A local build must not inherit that download
# decision; signing and Gatekeeper assessment happen independently below.
xattr -dr com.apple.quarantine "$APP"
if xattr -lr "$APP" | grep -q 'com.apple.quarantine'; then
  echo "Quarantine metadata remained in staged application"
  exit 1
fi
if [ -d "$F/MediaRemoteAdapter.framework" ]; then
  codesign --force --sign - "$F/MediaRemoteAdapter.framework"
fi
if [ "${NOTCH_WITH_BROWSER:-0}" = "1" ]; then
  bash scripts/build-browser.sh "$APP/Contents/Helpers"
fi
codesign --force --sign - "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
plutil -lint "$APP/Contents/Info.plist"
file "$APP/Contents/MacOS/NotchMac"
rm -rf dist/Notch.app
mv "$APP" dist/Notch.app
echo "Built dist/Notch.app"
