#!/bin/bash
# =============================================================================
# DoubleCopy App Builder
# Compiles the Swift app and creates the .app bundle
# =============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="DoubleCopy"
VERSION="1.0.0"
BUILD_DIR="$SCRIPT_DIR/build"
APP_DIR="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
SOURCE_DIR="$SCRIPT_DIR/DoubleCopyApp"
DIST_DIR="$SCRIPT_DIR/dist"

echo "╔══════════════════════════════════════════════════════════════╗"
echo "║              DoubleCopy App Builder                          ║"
echo "╚══════════════════════════════════════════════════════════════╝"
echo ""

# Clean previous build
rm -rf "$BUILD_DIR"
rm -rf "$APP_DIR"

# Create app bundle structure
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"
echo "✅ Created app bundle structure"

# Copy Info.plist
cp "$SOURCE_DIR/Info.plist" "$CONTENTS_DIR/"
echo "✅ Copied Info.plist"

# Copy icon
if [[ -f "$DIST_DIR/doublecopy.icns" ]]; then
    cp "$DIST_DIR/doublecopy.icns" "$RESOURCES_DIR/AppIcon.icns"
    echo "✅ Copied app icon"
fi

# Compile Swift code
echo "Compiling Swift code..."
swiftc -o "$MACOS_DIR/$APP_NAME" \
    -framework Cocoa \
    -framework Foundation \
    -O \
    -whole-module-optimization \
    "$SOURCE_DIR/main.swift"

echo "✅ Compiled executable"

# Sign the app (ad-hoc for local use)
codesign --force --deep --sign - "$APP_DIR" 2>/dev/null || true
echo "✅ Code signed (ad-hoc)"

# Copy to dist
mkdir -p "$DIST_DIR"
rm -rf "$DIST_DIR/$APP_NAME.app"
cp -R "$APP_DIR" "$DIST_DIR/"
echo "✅ Copied to dist folder"

echo ""
echo "╔══════════════════════════════════════════════════════════════╗"
echo "║                    Build Complete!                           ║"
echo "╠══════════════════════════════════════════════════════════════╣"
echo "║  App: $DIST_DIR/$APP_NAME.app"
echo "╚══════════════════════════════════════════════════════════════╝"
echo ""
echo "To test: open \"$DIST_DIR/$APP_NAME.app\""
echo "To build DMG: ./build-dmg.sh"
