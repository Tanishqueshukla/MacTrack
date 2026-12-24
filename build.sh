#!/bin/bash
# Builds MacTrack.app with the command line tools (no Xcode needed).
set -euo pipefail
cd "$(dirname "$0")"

APP="MacTrack.app"
MACOS_DIR="$APP/Contents/MacOS"
mkdir -p "$MACOS_DIR"

ARCH="$(uname -m)"
echo "Compiling MacTrack for $ARCH..."
swiftc -O -swift-version 5 -target "$ARCH-apple-macos14.0" \
  -framework AppKit -framework CoreAudio -framework CoreGraphics -framework ApplicationServices -framework ServiceManagement \
  Sources/*.swift \
  -o "$MACOS_DIR/MacTrack"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>MacTrack</string>
    <key>CFBundleDisplayName</key>
    <string>MacTrack</string>
    <key>CFBundleIdentifier</key>
    <string>com.tanishqueshukla.mactrack</string>
    <key>CFBundleExecutable</key>
    <string>MacTrack</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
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
