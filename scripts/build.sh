#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
config="${1:-release}"
case "$config" in
  release) bundle=dist/Relay.app ;;
  debug) bundle=.build/Relay.app ;;
  *) echo "Usage: $0 [release|debug]" >&2; exit 2 ;;
esac
bundle="${RELAY_OUTPUT_APP:-$bundle}"
swift build -c "$config" --product Relay
bin="$(swift build -c "$config" --show-bin-path)"
mkdir -p "$(dirname "$bundle")" .build
stage="$(mktemp -d .build/package.XXXXXXXX)"
trap 'rm -rf "$stage"' EXIT
app="$stage/Relay.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/Relay.iconset
cat Sources/Relay/Mark.swift scripts/icons.swift > .build/icons.swift
swift .build/icons.swift
iconutil -c icns .build/Relay.iconset -o "$app/Contents/Resources/Relay.icns"
cp "$bin/Relay" "$app/Contents/MacOS/Relay"
cp Resources/Info.plist "$app/Contents/"
cp Resources/local_translate.py Resources/argos_catalogue.json "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign "${CODE_SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
if [[ -e "$bundle" ]]; then mv "$bundle" "$stage/previous.app"; fi
mv "$app" "$bundle"
echo "Built $bundle"
