#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FLAGS=()
STALE="$(xcode-select -p)/usr/include/swift/module.modulemap"
if [ -f "$STALE" ] && [ -f "$(dirname "$STALE")/bridging.modulemap" ]; then
	: > "$TMP/empty.modulemap"
	cat > "$TMP/overlay.yaml" <<YAML
{ "version": 0, "roots": [ { "type": "directory", "name": "$(dirname "$STALE")",
  "contents": [ { "type": "file", "name": "module.modulemap", "external-contents": "$TMP/empty.modulemap" } ] } ] }
YAML
	FLAGS+=(-vfsoverlay "$TMP/overlay.yaml")
fi

swiftc "${FLAGS[@]}" QuartzoKit/SyncModels.swift Checks/main.swift -o "$TMP/checks"
"$TMP/checks"
