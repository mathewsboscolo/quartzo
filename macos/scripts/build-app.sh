#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
ROOT=$(cd .. && pwd)
APP="$ROOT/build/Quartzo.app"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

VERSION=${VERSION:-dev}
ARCHS=${ARCHS:-$(uname -m)}
CONFIG=${CONFIG:-release}
SIGN_IDENTITY=${SIGN_IDENTITY:--}

SWIFT_FLAGS="-parse-as-library"
if [ "$CONFIG" = release ]; then SWIFT_FLAGS="$SWIFT_FLAGS -O"; else SWIFT_FLAGS="$SWIFT_FLAGS -Onone -g"; fi

OVERLAY=""
STALE="$(xcode-select -p)/usr/include/swift/module.modulemap"
if [ -f "$STALE" ] && [ -f "$(dirname "$STALE")/bridging.modulemap" ]; then
	: > "$TMP/empty.modulemap"
	cat > "$TMP/overlay.yaml" <<YAML
{ "version": 0, "roots": [ { "type": "directory", "name": "$(dirname "$STALE")",
  "contents": [ { "type": "file", "name": "module.modulemap", "external-contents": "$TMP/empty.modulemap" } ] } ] }
YAML
	OVERLAY="-vfsoverlay $TMP/overlay.yaml"
fi

go_arch() { [ "$1" = x86_64 ] && echo amd64 || echo "$1"; }

SWIFT_BINS="" GO_BINS=""
for arch in $ARCHS; do
	echo "→ app ($CONFIG, $arch)"
	swiftc $SWIFT_FLAGS $OVERLAY -target "$arch-apple-macos14.0" Sources/Quartzo/*.swift ../shared/QuartzoKit/*.swift -o "$TMP/app-$arch"
	SWIFT_BINS="$SWIFT_BINS $TMP/app-$arch"

	echo "→ daemon ($arch)"
	(cd "$ROOT" && CGO_ENABLED=0 GOOS=darwin GOARCH=$(go_arch "$arch") go build -trimpath \
		-ldflags "-s -w -X github.com/mathewsboscolo/quartzo/internal/version.Version=$VERSION" \
		-o "$TMP/daemon-$arch" ./cmd/quartzo)
	GO_BINS="$GO_BINS $TMP/daemon-$arch"
done

echo "→ icon"
swiftc $OVERLAY scripts/make-icon.swift -o "$TMP/make-icon"
"$TMP/make-icon" "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o "$TMP/AppIcon.icns"

echo "→ assembling $APP ($VERSION)"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Resources"
lipo -create $SWIFT_BINS -output "$APP/Contents/MacOS/Quartzo"
lipo -create $GO_BINS -output "$APP/Contents/Helpers/quartzo"
cp Info.plist "$APP/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$VERSION" "$APP/Contents/Info.plist"
case "$VERSION" in
*[!0-9.]* | "") BUNDLE_VERSION=0 ;;
*) BUNDLE_VERSION=$VERSION ;;
esac
plutil -replace CFBundleVersion -string "$BUNDLE_VERSION" "$APP/Contents/Info.plist"
cp "$TMP/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp Resources/* "$APP/Contents/Resources/"

echo "→ signing ($( [ "$SIGN_IDENTITY" = - ] && echo ad-hoc || echo "$SIGN_IDENTITY"))"
SIGN_FLAGS="--force --sign $SIGN_IDENTITY"
[ "$SIGN_IDENTITY" != - ] && SIGN_FLAGS="$SIGN_FLAGS --options runtime --timestamp"
ENTITLEMENTS=Quartzo.entitlements
if [ -n "${PROVISIONING_PROFILE:-}" ]; then
	if [ "$SIGN_IDENTITY" = - ] || [ -z "${TEAM_ID:-}" ]; then
		echo "PROVISIONING_PROFILE needs SIGN_IDENTITY and TEAM_ID" >&2
		exit 1
	fi
	echo "→ iCloud sync enabled (team $TEAM_ID, ${ICLOUD_ENV:-Production})"
	cp "$PROVISIONING_PROFILE" "$APP/Contents/embedded.provisionprofile"
	ENTITLEMENTS="$TMP/Quartzo.entitlements"
	cp Quartzo.entitlements "$ENTITLEMENTS"
	plutil -insert com.apple.application-identifier -string "$TEAM_ID.com.quartzo.app" "$ENTITLEMENTS"
	plutil -insert com.apple.developer.team-identifier -string "$TEAM_ID" "$ENTITLEMENTS"
	plutil -insert com.apple.developer.icloud-container-identifiers -json '["iCloud.com.quartzo"]' "$ENTITLEMENTS"
	plutil -insert com.apple.developer.icloud-services -json '["CloudKit"]' "$ENTITLEMENTS"
	plutil -insert com.apple.developer.icloud-container-environment -string "${ICLOUD_ENV:-Production}" "$ENTITLEMENTS"
fi
codesign $SIGN_FLAGS "$APP/Contents/Helpers/quartzo"
codesign $SIGN_FLAGS --entitlements "$ENTITLEMENTS" "$APP"

echo "✓ $APP"
