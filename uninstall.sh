#!/bin/bash
# =============================================================================
# DoubleCopy Uninstaller
# Stops and removes the LaunchAgent
# =============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLIST_NAME="com.doublecopy.watcher"
PLIST_PATH="$HOME/Library/LaunchAgents/${PLIST_NAME}.plist"
PID_FILE="$SCRIPT_DIR/watcher.pid"

echo "Uninstalling DoubleCopy..."

# Stop the LaunchAgent
if [[ -f "$PLIST_PATH" ]]; then
    launchctl unload "$PLIST_PATH" 2>/dev/null || true
    rm -f "$PLIST_PATH"
    echo "✅ Removed LaunchAgent"
fi

# Kill any running process
if [[ -f "$PID_FILE" ]]; then
    PID=$(cat "$PID_FILE")
    kill "$PID" 2>/dev/null || true
    rm -f "$PID_FILE"
    echo "✅ Stopped watcher process"
fi

# Also kill by name just in case
pkill -f "doublecopy-watcher.sh" 2>/dev/null || true

echo ""
echo "✅ DoubleCopy uninstalled successfully!"
echo ""
echo "To reinstall: ./install.sh"
