#!/bin/bash
# =============================================================================
# DoubleCopy Installer
# Installs the clipboard watcher as a LaunchAgent (auto-starts on login)
# =============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
WATCHER_SCRIPT="$SCRIPT_DIR/doublecopy-watcher.sh"
PLIST_NAME="com.doublecopy.watcher"
PLIST_PATH="$HOME/Library/LaunchAgents/${PLIST_NAME}.plist"

echo "╔══════════════════════════════════════════════════════════════╗"
echo "║           DoubleCopy Installer                              ║"
echo "║   Permission-free clipboard capture for Obsidian            ║"
echo "╚══════════════════════════════════════════════════════════════╝"
echo ""

# Make watcher executable
chmod +x "$WATCHER_SCRIPT"
echo "✅ Made watcher script executable"

# Create LaunchAgents directory if needed
mkdir -p "$HOME/Library/LaunchAgents"

# Create the plist file
cat > "$PLIST_PATH" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${PLIST_NAME}</string>
    
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>${WATCHER_SCRIPT}</string>
    </array>
    
    <key>RunAtLoad</key>
    <true/>
    
    <key>KeepAlive</key>
    <true/>
    
    <key>StandardOutPath</key>
    <string>${SCRIPT_DIR}/watcher-stdout.log</string>
    
    <key>StandardErrorPath</key>
    <string>${SCRIPT_DIR}/watcher-stderr.log</string>
    
    <key>EnvironmentVariables</key>
    <dict>
        <key>PATH</key>
        <string>/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
    </dict>
</dict>
</plist>
EOF

echo "✅ Created LaunchAgent plist: $PLIST_PATH"

# Unload if already loaded
launchctl unload "$PLIST_PATH" 2>/dev/null || true

# Load the LaunchAgent
launchctl load "$PLIST_PATH"
echo "✅ Loaded LaunchAgent"

# Verify it's running
sleep 1
if launchctl list | grep -q "$PLIST_NAME"; then
    echo "✅ DoubleCopy watcher is running!"
else
    echo "⚠️  Warning: LaunchAgent may not be running. Check logs."
fi

echo ""
echo "╔══════════════════════════════════════════════════════════════╗"
echo "║                    Installation Complete!                    ║"
echo "╠══════════════════════════════════════════════════════════════╣"
echo "║  HOW TO USE:                                                 ║"
echo "║  1. Copy any text (Cmd+C)                                    ║"
echo "║  2. Press Cmd+C again within 1.5 seconds                     ║"
echo "║  3. Note is created in Obsidian!                             ║"
echo "║                                                              ║"
echo "║  NO Accessibility permissions needed! 🎉                     ║"
echo "╠══════════════════════════════════════════════════════════════╣"
echo "║  COMMANDS:                                                   ║"
echo "║  • Stop:    ./uninstall.sh                                   ║"
echo "║  • Logs:    tail -f $SCRIPT_DIR/watcher.log     ║"
echo "║  • Status:  launchctl list | grep doublecopy                 ║"
echo "╚══════════════════════════════════════════════════════════════╝"
