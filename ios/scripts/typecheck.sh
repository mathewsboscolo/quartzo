#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
SHARED=../shared/QuartzoKit
SDK=$(xcrun --sdk macosx --show-sdk-path)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FLAGS=(-typecheck -target arm64-apple-ios17.0-macabi -sdk "$SDK" -Fsystem "$SDK/System/iOSSupport/System/Library/Frameworks")
STALE="$(xcode-select -p)/usr/include/swift/module.modulemap"
if [ -f "$STALE" ] && [ -f "$(dirname "$STALE")/bridging.modulemap" ]; then
	: > "$TMP/empty.modulemap"
	cat > "$TMP/overlay.yaml" <<YAML
{ "version": 0, "roots": [ { "type": "directory", "name": "$(dirname "$STALE")",
  "contents": [ { "type": "file", "name": "module.modulemap", "external-contents": "$TMP/empty.modulemap" } ] } ] }
YAML
	FLAGS+=(-vfsoverlay "$TMP/overlay.yaml")
fi

check() {
	local name=$1
	shift
	echo "→ $name"
	swiftc "${FLAGS[@]}" "$@"
}

check Quartzo Quartzo/*.swift Shared/*.swift "$SHARED"/*.swift
check QuartzoMonitor -parse-as-library QuartzoMonitor/*.swift Shared/*.swift "$SHARED/SyncModels.swift"
check QuartzoShield -parse-as-library QuartzoShield/*.swift Shared/*.swift "$SHARED/SyncModels.swift"
check QuartzoShieldAction -parse-as-library QuartzoShieldAction/*.swift
echo "✓ iOS sources typecheck (as Mac Catalyst)"
