#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"

APP="build/GDesk.app"
IDENTITY="${GDESK_SIGN_IDENTITY:-GDesk Dev}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O \
  -target arm64-apple-macosx26.0 \
  -framework AppKit -framework WebKit -framework EventKit -framework UserNotifications -framework Quartz \
  Sources/*.swift \
  -o "$APP/Contents/MacOS/GDesk"

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/en.lproj Resources/hu.lproj "$APP/Contents/Resources/"

codesign --force --deep --sign "$IDENTITY" "$APP"
codesign --verify --verbose=1 "$APP"

echo "Kész: $APP"
if [[ "${1:-}" == "run" ]]; then
  pkill -x GDesk || true
  open "$APP"
fi
