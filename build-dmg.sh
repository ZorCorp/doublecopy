#!/bin/bash
# =============================================================================
# DoubleCopy DMG Builder
# Creates a distributable DMG file for DoubleCopy
# =============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DIST_DIR="$SCRIPT_DIR/dist"
APP_NAME="DoubleCopy"

# Read version from Info.plist
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$SCRIPT_DIR/DoubleCopyApp/Info.plist")
DMG_NAME="${APP_NAME}-${VERSION}.dmg"
DMG_TEMP="$DIST_DIR/dmg-temp"
DMG_FINAL="$DIST_DIR/$DMG_NAME"

echo "╔══════════════════════════════════════════════════════════════╗"
echo "║              DoubleCopy DMG Builder                          ║"
echo "╚══════════════════════════════════════════════════════════════╝"
echo ""

# Check if app exists
if [[ ! -d "$DIST_DIR/$APP_NAME.app" ]]; then
    echo "❌ App not found. Run ./build-app.sh first"
    exit 1
fi

# Eject any existing mounted volume
hdiutil detach "/Volumes/$APP_NAME" 2>/dev/null || true

# Clean up any previous builds
rm -rf "$DMG_TEMP"
rm -f "$DMG_FINAL"
rm -f "$DIST_DIR/temp.dmg"

# Create DMG staging directory
mkdir -p "$DMG_TEMP"
echo "✅ Created staging directory"

# Copy .app bundle
cp -R "$DIST_DIR/$APP_NAME.app" "$DMG_TEMP/"
echo "✅ Copied application bundle"

# Create Applications symlink for drag-to-install
ln -s /Applications "$DMG_TEMP/Applications"
echo "✅ Created Applications symlink"

# Copy icon for volume (optional)
if [[ -f "$DIST_DIR/doublecopy.icns" ]]; then
    cp "$DIST_DIR/doublecopy.icns" "$DMG_TEMP/.VolumeIcon.icns"
fi

echo "Creating DMG..."

# Create DMG directly (simpler approach)
hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$DMG_TEMP" \
    -ov \
    -format UDZO \
    "$DMG_FINAL"

echo "✅ Created DMG"

# Clean up
rm -rf "$DMG_TEMP"
echo "✅ Cleaned up temporary files"

# Show result
DMG_SIZE=$(du -h "$DMG_FINAL" | cut -f1)
echo ""
echo "╔══════════════════════════════════════════════════════════════╗"
echo "║                    Build Complete!                           ║"
echo "╠══════════════════════════════════════════════════════════════╣"
echo "║  Output: $DMG_FINAL"
echo "║  Size:   $DMG_SIZE"
echo "╚══════════════════════════════════════════════════════════════╝"
echo ""
echo "To test: open \"$DMG_FINAL\""
