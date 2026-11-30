#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)

if [ -z "${GDESK_SKIP_SECURITY:-}" ]; then
  REPO=$(gh repo view --json nameWithOwner -q .nameWithOwner)
  HEAD_SHA=$(git rev-parse HEAD)
  [ "$(git rev-parse origin/main)" = "$HEAD_SHA" ] || { echo "HEAD is not origin/main, pull first" >&2; exit 1; }
  echo "Waiting for CodeQL on ${HEAD_SHA:0:7}..."
  for _ in {1..90}; do
    RUN=$(gh run list -R "$REPO" --workflow codeql.yml --commit "$HEAD_SHA" -L 1 --json status,conclusion -q '.[0] | "\(.status) \(.conclusion)"')
    [[ "$RUN" == completed* ]] && break
    sleep 30
  done
  [ "$RUN" = "completed success" ] || { echo "CodeQL on ${HEAD_SHA:0:7}: ${RUN:-missing}" >&2; exit 1; }
  OPEN=$(gh api "repos/$REPO/code-scanning/alerts?state=open&ref=refs/heads/main" -q 'length')
  [ "$OPEN" = 0 ] || { echo "$OPEN open code scanning alert(s): https://github.com/$REPO/security/code-scanning" >&2; exit 1; }
  echo "Security checks passed"
fi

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
