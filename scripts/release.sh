#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
./build.sh
mkdir -p dist
ZIP="dist/GDesk-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --keepParent build/GDesk.app "$ZIP"
shasum -a 256 "$ZIP"
