#!/bin/bash
# =============================================================================
# DoubleCopy - Permission-Free Clipboard Capture
# =============================================================================
# Detects when user copies the SAME content twice within a short interval
# Uses NSPasteboard.changeCount via Swift - NO Accessibility permissions!
#
# How it works:
# 1. Polls clipboard every 0.3 seconds
# 2. Tracks changeCount (increments on EVERY Cmd+C, even same content)
# 3. If same content is copied twice within DOUBLE_INTERVAL, triggers capture
#
# Installation:
#   chmod +x doublecopy-watcher.sh
#   ./doublecopy-watcher.sh
#
# Or install as LaunchAgent for auto-start (see install.sh)
# =============================================================================

set -e

# Configuration
DOUBLE_INTERVAL=1.5          # Max seconds between copies to trigger (adjustable)
POLL_INTERVAL=0.3            # How often to check clipboard
PROJECT_DIR="/Users/zorro/Documents/Obsidian/Claudecode"
CAPTURE_SCRIPT="$PROJECT_DIR/doublecmdc.sh"
LOG_FILE="$PROJECT_DIR/doublecopy/watcher.log"
PID_FILE="$PROJECT_DIR/doublecopy/watcher.pid"
MIN_CONTENT_LENGTH=3         # Minimum clipboard length to consider

# Colors for terminal output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# -----------------------------------------------------------------------------
# Helper Functions
# -----------------------------------------------------------------------------

log() {
    local msg="[$(date '+%Y-%m-%d %H:%M:%S')] $1"
    echo -e "$msg" >> "$LOG_FILE"
    echo -e "$msg"
}

get_change_count() {
    # Get clipboard change count via Swift (no permissions needed!)
    swift -e 'import Cocoa; print(NSPasteboard.general.changeCount)' 2>/dev/null
}

get_clipboard_hash() {
    # Hash the clipboard content for comparison
    pbpaste 2>/dev/null | md5 2>/dev/null || pbpaste 2>/dev/null | shasum -a 256 | cut -d' ' -f1
}

notify() {
    local title="$1"
    local message="$2"
    osascript -e "display notification \"$message\" with title \"$title\" sound name \"Pop\"" 2>/dev/null || true
}

cleanup() {
    log "${YELLOW}Watcher stopping...${NC}"
    rm -f "$PID_FILE"
    exit 0
}

# -----------------------------------------------------------------------------
# Main Script
# -----------------------------------------------------------------------------

# Ensure log directory exists
mkdir -p "$(dirname "$LOG_FILE")"

# Check if already running
if [[ -f "$PID_FILE" ]]; then
    OLD_PID=$(cat "$PID_FILE")
    if kill -0 "$OLD_PID" 2>/dev/null; then
        echo -e "${RED}DoubleCopy watcher already running (PID: $OLD_PID)${NC}"
        echo "To stop: kill $OLD_PID"
        exit 1
    fi
fi

# Setup signal handlers
trap cleanup SIGTERM SIGINT SIGHUP

# Write PID file
echo $$ > "$PID_FILE"

# Startup
log "${GREEN}=== DoubleCopy Watcher Started (PID: $$) ===${NC}"
log "Double interval: ${DOUBLE_INTERVAL}s | Poll interval: ${POLL_INTERVAL}s"
log "Capture script: $CAPTURE_SCRIPT"
echo ""
log "${BLUE}📋 Copy same content twice within ${DOUBLE_INTERVAL}s to capture!${NC}"
echo ""

# Show startup notification
notify "📋 DoubleCopy Active" "Copy twice to capture to Obsidian"

# State tracking
LAST_CHANGE_COUNT=$(get_change_count)
LAST_CONTENT_HASH=""
LAST_COPY_TIME=0
COPY_COUNT=0

# Main loop
while true; do
    # Get current clipboard state
    CURRENT_CHANGE_COUNT=$(get_change_count)
    
    # Check if clipboard changed (user pressed Cmd+C)
    if [[ "$CURRENT_CHANGE_COUNT" != "$LAST_CHANGE_COUNT" ]]; then
        CURRENT_TIME=$(date +%s)
        CURRENT_CONTENT=$(pbpaste 2>/dev/null)
        CURRENT_HASH=$(echo -n "$CURRENT_CONTENT" | md5 2>/dev/null)
        
        # Skip if content is too short
        if [[ ${#CURRENT_CONTENT} -lt $MIN_CONTENT_LENGTH ]]; then
            LAST_CHANGE_COUNT="$CURRENT_CHANGE_COUNT"
            sleep "$POLL_INTERVAL"
            continue
        fi
        
        # Check if this is the SAME content as before
        if [[ "$CURRENT_HASH" == "$LAST_CONTENT_HASH" ]] && [[ -n "$LAST_CONTENT_HASH" ]]; then
            # Same content copied again!
            TIME_DIFF=$((CURRENT_TIME - LAST_COPY_TIME))
            
            if [[ $TIME_DIFF -le ${DOUBLE_INTERVAL%.*} ]]; then
                # DOUBLE COPY DETECTED!
                log "${GREEN}🎯 DOUBLE COPY DETECTED!${NC} (${TIME_DIFF}s apart)"
                
                # Show capturing notification
                notify "🔄 Capturing..." "Processing clipboard content..."
                
                # Preview content
                PREVIEW=$(echo "$CURRENT_CONTENT" | head -c 100 | tr '\n' ' ')
                log "Content preview: ${PREVIEW}..."
                
                # Run capture script
                if [[ -x "$CAPTURE_SCRIPT" ]]; then
                    log "Running capture script..."
                    
                    # Escape content for shell
                    ESCAPED_CONTENT=$(echo "$CURRENT_CONTENT" | sed "s/'/'\\\\''/g")
                    
                    # Run in background
                    (
                        cd "$PROJECT_DIR"
                        "$CAPTURE_SCRIPT" "$CURRENT_CONTENT" >> "$LOG_FILE" 2>&1
                        EXIT_CODE=$?
                        if [[ $EXIT_CODE -eq 0 ]]; then
                            osascript -e 'display notification "Note created in Obsidian" with title "✅ Capture Complete" sound name "Glass"' 2>/dev/null
                        else
                            osascript -e "display notification \"Exit code: $EXIT_CODE\" with title \"❌ Capture Failed\"" 2>/dev/null
                        fi
                    ) &
                    
                    log "Capture started in background"
                else
                    log "${RED}ERROR: Capture script not found or not executable: $CAPTURE_SCRIPT${NC}"
                fi
                
                # Reset state to prevent re-triggering
                LAST_CONTENT_HASH=""
                LAST_COPY_TIME=0
            else
                # Same content but too slow - treat as new first copy
                log "Same content copied (${TIME_DIFF}s ago) - waiting for double..."
                LAST_COPY_TIME=$CURRENT_TIME
            fi
        else
            # Different content - new first copy
            log "📋 New content copied (${#CURRENT_CONTENT} chars)"
            LAST_CONTENT_HASH="$CURRENT_HASH"
            LAST_COPY_TIME=$CURRENT_TIME
        fi
        
        LAST_CHANGE_COUNT="$CURRENT_CHANGE_COUNT"
    fi
    
    sleep "$POLL_INTERVAL"
done
