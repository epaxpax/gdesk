#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
./build.sh
mkdir -p dist
ZIP="dist/GDesk-$VERSION.zip"
DMG="dist/GDesk-$VERSION.dmg"
rm -f "$ZIP" "$DMG"
ditto -c -k --keepParent build/GDesk.app "$ZIP"

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R build/GDesk.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "GDesk $VERSION" -srcfolder "$STAGE" -format UDZO "$DMG"

TAP="${GDESK_TAP:-../homebrew-tap}/Casks/gdesk.rb"
SHA=$(shasum -a 256 "$ZIP" | awk '{print $1}')
sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$TAP"
shasum -a 256 "$ZIP" "$DMG"
