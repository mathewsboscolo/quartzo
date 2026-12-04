#!/bin/sh
set -eu

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
APP="$ROOT/build/Quartzo.app"
VERSION=${VERSION:-$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")}
DMG="$ROOT/build/Quartzo-$VERSION.dmg"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

[ -d "$APP" ] || { echo "build the app first (make app)" >&2; exit 1; }

cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Quartzo $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null

if [ -n "${SIGN_IDENTITY:-}" ] && [ "$SIGN_IDENTITY" != - ]; then
	codesign --force --sign "$SIGN_IDENTITY" --timestamp "$DMG"
fi
echo "✓ $DMG"
