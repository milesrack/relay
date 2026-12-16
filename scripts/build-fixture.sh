#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
bundle=.build/RelayFixture.app
mkdir -p "$bundle/Contents/MacOS"
swiftc -swift-version 5 Tests/Fixtures/Fixture.swift -o "$bundle/Contents/MacOS/RelayFixture"
cat > "$bundle/Contents/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.miles.RelayFixture</string>
<key>CFBundleExecutable</key><string>RelayFixture</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleName</key><string>RelayFixture</string>
</dict></plist>
PLIST
codesign --force --sign - "$bundle"
