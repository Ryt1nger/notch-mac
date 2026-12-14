#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dest="$1"
version=45.6.1
asset="electron-v${version}-darwin-arm64.zip"
cache="$PWD/.build/browser-runtime/$version"
mkdir -p "$cache" "$dest"
base="https://github.com/electron/electron/releases/download/v$version"
# Pin the official SHA-256 verified by the successful macOS CI run.
expected="dc75a922132e76691ab5fbbbd35c57faf0f584752ceb047cdb1cd207b3711eec"
verify_archive() {
  local actual
  actual="$(shasum -a 256 "$1" | awk '{print $1}')"
  if [ "$actual" != "$expected" ]; then
    echo "Chromium SHA-256 mismatch: $1" >&2
    return 1
  fi
  echo "Verified Chromium archive SHA-256: $actual"
}
if [ -f "$cache/$asset" ]; then
  verify_archive "$cache/$asset"
  echo "Using verified cached Chromium $version (no network required)"
else
  curl --fail --location --retry 3 --connect-timeout 20 "$base/$asset" -o "$cache/$asset.part"
  verify_archive "$cache/$asset.part"
  mv "$cache/$asset.part" "$cache/$asset"
fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
ditto -x -k "$cache/$asset" "$tmp"
app="$dest/Notch Browser.app"
ditto "$tmp/Electron.app" "$app"
plist="$app/Contents/Info.plist"
pb=/usr/libexec/PlistBuddy
"$pb" -c 'Set :CFBundleIdentifier com.ryt1nger.notchmac.browser' "$plist"
"$pb" -c 'Set :CFBundleName Notch Browser' "$plist"
"$pb" -c 'Set :CFBundleDisplayName Notch Browser' "$plist" || "$pb" -c 'Add :CFBundleDisplayName string Notch Browser' "$plist"
"$pb" -c 'Set :LSUIElement true' "$plist" || "$pb" -c 'Add :LSUIElement bool true' "$plist"
rm -rf "$app/Contents/Resources/default_app.asar"
ditto Browser "$app/Contents/Resources/app"
xattr -dr com.apple.quarantine "$app"
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
echo "Bundled Chromium $version"
