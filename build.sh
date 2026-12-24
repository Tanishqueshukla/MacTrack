#!/bin/bash
# Builds TrackpadPrototype.app with the command line tools (no Xcode needed).
set -euo pipefail
cd "$(dirname "$0")"

APP="TrackpadPrototype.app"
MACOS_DIR="$APP/Contents/MacOS"
mkdir -p "$MACOS_DIR"

echo "Compiling..."
swiftc -O -swift-version 5 \
  -framework AppKit -framework CoreAudio -framework CoreGraphics -framework ApplicationServices \
  Sources/*.swift \
  -o "$MACOS_DIR/TrackpadPrototype"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>TrackpadPrototype</string>
    <key>CFBundleDisplayName</key>
    <string>Trackpad Prototype</string>
    <key>CFBundleIdentifier</key>
    <string>local.trackpad-prototype</string>
    <key>CFBundleExecutable</key>
    <string>TrackpadPrototype</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

# Ad-hoc signature so macOS treats it as a normal app bundle.
codesign --force --sign - "$APP" >/dev/null 2>&1 || true

echo "Built $APP"
