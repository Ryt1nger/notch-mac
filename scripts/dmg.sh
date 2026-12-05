#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
APP="$PWD/dist/Notch.app"
DMG="$PWD/dist/Notch.dmg"
test -x "$APP/Contents/MacOS/NotchMac"
codesign --verify --deep --strict --verbose=2 "$APP"
/usr/libexec/PlistBuddy -c 'Print :LSUIElement' "$APP/Contents/Info.plist" | grep -q true
file "$APP/Contents/MacOS/NotchMac"
otool -L "$APP/Contents/MacOS/NotchMac"
stage="$(mktemp -d)"
mount="$(mktemp -d)"
mounted=0
cleanup() {
  if [ "$mounted" = 1 ]; then hdiutil detach "$mount" || true; fi
  rm -rf "$stage"
  rmdir "$mount" || true
}
trap cleanup EXIT
ditto "$APP" "$stage/Notch.app"
ln -s /Applications "$stage/Applications"
hdiutil create -ov -volname "Notch" -srcfolder "$stage" -fs HFS+ -format UDZO "$DMG"
hdiutil verify "$DMG"
hdiutil attach "$DMG" -readonly -nobrowse -mountpoint "$mount"
mounted=1
codesign --verify --deep --strict --verbose=2 "$mount/Notch.app"
cmp "$APP/Contents/MacOS/NotchMac" "$mount/Notch.app/Contents/MacOS/NotchMac"
test -L "$mount/Applications"
hdiutil detach "$mount"
mounted=0
shasum -a 256 "$DMG"
echo "Built $DMG"
