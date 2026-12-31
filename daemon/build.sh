#!/bin/bash
# Builds "E05 FIDS.app". macOS grants Bluetooth to an app bundle, not to a bare executable.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release --product e05-fids
app="build/E05 FIDS.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp .build/release/e05-fids "$app/Contents/MacOS/"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.e05.fids</string>
<key>CFBundleName</key><string>E05 FIDS</string>
<key>CFBundleExecutable</key><string>e05-fids</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.2.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSBluetoothAlwaysUsageDescription</key><string>Sends flight information to your E05 badge.</string>
</dict></plist>
P
codesign --force --sign - --identifier local.e05.fids "$app"
echo "$PWD/$app"
