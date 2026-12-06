#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dest="$1"
version=45.6.1
asset="electron-v${version}-darwin-arm64.zip"
cache="$PWD/.build/browser-runtime/$version"
mkdir -p "$cache" "$dest"
base="https://github.com/electron/electron/releases/download/v$version"
if [ ! -f "$cache/$asset" ]; then
  curl --fail --location --retry 3 "$base/$asset" -o "$cache/$asset.part"
  mv "$cache/$asset.part" "$cache/$asset"
fi
curl --fail --location --retry 3 "$base/SHASUMS256.txt" -o "$cache/SHASUMS256.txt"
# Accept both text and binary checksum records and CRLF manifests.
expected="$(awk -v asset="$asset" '{ name=$2; if(substr(name,1,1)=="*") name=substr(name,2); if(substr(name,length(name),1)==sprintf("%c",13)) name=substr(name,1,length(name)-1); if(name==asset) print $1 }' "$cache/SHASUMS256.txt")
if ! [[ "$expected" =~ ^[0-9a-fA-F]{64}$ ]]; then
  echo "Missing or ambiguous SHA-256 for $asset" >&2
  exit 1
fi
actual="$(shasum -a 256 "$cache/$asset" | awk '{print $1}')"
if [ "$actual" != "$expected" ]; then
  echo "SHA-256 mismatch for $asset" >&2
  exit 1
fi
echo "Verified Chromium archive SHA-256: $actual"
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
