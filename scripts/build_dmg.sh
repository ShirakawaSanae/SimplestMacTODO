#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="SimplestTODO"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
DMG_STAGING="$BUILD_DIR/dmg_staging"
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
ICNS_PATH="$BUILD_DIR/AppIcon.icns"
DMG_PATH="$ROOT_DIR/$APP_NAME.dmg"

export TMPDIR="/tmp"
MODULE_CACHE="/tmp/swift-module-cache"
mkdir -p "$BUILD_DIR" "$MODULE_CACHE"

echo "==> 1. Generating AppIcon.icns..."
rm -rf "$ICONSET_DIR" "$ICNS_PATH"
swift -module-cache-path "$MODULE_CACHE" "$ROOT_DIR/scripts/generate_icon.swift" "$ICNS_PATH"

echo "==> 2. Compiling release binary..."
swiftc -O \
    -swift-version 5 \
    -module-cache-path "$MODULE_CACHE" \
    -framework AppKit \
    -framework Foundation \
    "$ROOT_DIR"/Sources/*.swift \
    -o "$BUILD_DIR/$APP_NAME"

echo "==> 3. Assembling $APP_NAME.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BUILD_DIR/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ICNS_PATH" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
printf "APPL????" > "$APP_BUNDLE/Contents/PkgInfo"

echo "==> 4. Ad-hoc code signing $APP_NAME.app..."
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "==> 5. Packaging $APP_NAME.dmg..."
rm -rf "$DMG_STAGING" "$DMG_PATH"
mkdir -p "$DMG_STAGING"
cp -R "$APP_BUNDLE" "$DMG_STAGING/$APP_NAME.app"
ln -s /Applications "$DMG_STAGING/Applications"

hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$DMG_STAGING" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

echo "==> Done! Output:"
ls -lh "$APP_BUNDLE" "$DMG_PATH"
