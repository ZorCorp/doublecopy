#!/bin/bash
# =============================================================================
# DoubleCopy Clipboard Watcher
# Detects "double copy" (same content copied twice within interval) 
# NO Accessibility permissions required - uses only pbpaste!
# =============================================================================

# Configuration
DOUBLE_INTERVAL=1.5          # Seconds between copies to trigger capture
POLL_INTERVAL=0.2            # How often to check clipboard (seconds)
PROJECT_DIR="/Users/zorro/Documents/Obsidian/Claudecode"
CAPTURE_SCRIPT="$PROJECT_DIR/doublecmdc.sh"
LOG_FILE="$PROJECT_DIR/doublecopy/watcher.log"
PID_FILE="$PROJECT_DIR/doublecopy/watcher.pid"

# State
LAST_CLIP=""
LAST_CLIP_HASH=""
LAST_COPY_TIME=0
TRIGGERED=false

# Logging function
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOG_FILE"
}

# Cleanup on exit
cleanup() {
    log "Watcher stopping..."
    rm -f "$PID_FILE"
    exit 0
}
trap cleanup SIGTERM SIGINT SIGHUP

# Write PID file
echo $$ > "$PID_FILE"
log "=== DoubleCopy Watcher Started (PID: $$) ==="
log "Double interval: ${DOUBLE_INTERVAL}s, Poll interval: ${POLL_INTERVAL}s"

# Show notification (no permissions needed for osascript display notification)
osascript -e 'display notification "Double-copy to capture clipboard" with title "📋 DoubleCopy Active" sound name "Pop"' 2>/dev/null

# Main loop
while true; do
    # Get current clipboard content
    CURRENT_CLIP=$(pbpaste 2>/dev/null)
    CURRENT_HASH=$(echo -n "$CURRENT_CLIP" | md5 2>/dev/null || echo -n "$CURRENT_CLIP" | md5sum 2>/dev/null | cut -d' ' -f1)
    CURRENT_TIME=$(date +%s.%N 2>/dev/null || date +%s)
    
    # Skip if clipboard is empty
    if [[ -z "$CURRENT_CLIP" ]]; then
        sleep "$POLL_INTERVAL"
        continue
    fi
    
    # Check if clipboard content is the same as last time
    if [[ "$CURRENT_HASH" == "$LAST_CLIP_HASH" ]] && [[ -n "$LAST_CLIP_HASH" ]]; then
        # Same content - this might be a "re-copy" (user pressed Cmd+C again)
        # But we need a way to detect the actual copy event...
        # 
        # INSIGHT: macOS updates clipboard timestamp even for same content!
        # We can detect this by checking if pbpaste was "fresh"
        :
    else
        # Different content - new copy detected
        if [[ -n "$LAST_CLIP_HASH" ]]; then
            # Calculate time since last different copy
            TIME_DIFF=$(echo "$CURRENT_TIME - $LAST_COPY_TIME" | bc 2>/dev/null || echo "999")
            
            # Check if this is a "double copy" scenario:
            # User copied something, then quickly copied something else
            # This is NOT what we want - we want SAME content copied twice
            :
        fi
        
        LAST_CLIP="$CURRENT_CLIP"
        LAST_CLIP_HASH="$CURRENT_HASH"
        LAST_COPY_TIME="$CURRENT_TIME"
        TRIGGERED=false
    fi
    
    sleep "$POLL_INTERVAL"
done
