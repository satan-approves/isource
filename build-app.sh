#!/bin/bash
# Builds iSource via SwiftPM and assembles a proper macOS .app bundle.
# Usage: ./build-app.sh [debug|release]
set -euo pipefail

CONFIG="${1:-debug}"
APP_NAME="iSource"
BUNDLE_ID="com.maxivanov.iSource"
MIN_OS="14.0"

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$ROOT/.build/$CONFIG"
OUT="$ROOT/build"
APP="$OUT/$APP_NAME.app"

echo "==> swift build ($CONFIG)"
swift build -c "$CONFIG"

echo "==> assembling $APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BUILD_DIR/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"

# Copy the SwiftPM resource bundle (Bundle.module) if the build produced one.
if [ -d "$BUILD_DIR/${APP_NAME}_${APP_NAME}.bundle" ]; then
  cp -R "$BUILD_DIR/${APP_NAME}_${APP_NAME}.bundle" "$APP/Contents/Resources/"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key><string>${APP_NAME}</string>
	<key>CFBundleDisplayName</key><string>${APP_NAME}</string>
	<key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
	<key>CFBundleExecutable</key><string>${APP_NAME}</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>0.1.0</string>
	<key>CFBundleVersion</key><string>1</string>
	<key>LSMinimumSystemVersion</key><string>${MIN_OS}</string>
	<key>LSUIElement</key><true/>
	<key>NSPrincipalClass</key><string>NSApplication</string>
	<key>NSHumanReadableCopyright</key><string>Includes code derived from exelban/stats (MIT License).</string>
</dict>
</plist>
PLIST

# Ad-hoc sign so the app has a stable code identity (helps TCC/process-introspection
# permissions persist across rebuilds). No Developer ID needed for local use.
echo "==> ad-hoc code signing"
codesign --force --sign - "$APP" >/dev/null 2>&1 || echo "   (codesign skipped)"

echo "==> done: $APP"
