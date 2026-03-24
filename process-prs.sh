#!/bin/bash
# DoubleCopy PR Processor
# Reads PRs directly from GitHub API and processes them
# No workflow dependency - direct PR → Note conversion
# Parallel: up to MAX_PARALLEL captures run concurrently

# No set -e: background subshells handle their own errors

VAULT_DIR="/Users/zorro/Documents/Obsidian/Claudecode"
REPO="ZorroCheng-MC/mymatrix"
INBOX_LABEL="doublecopy-inbox"
PROCESSED_LABEL="doublecopy-processed"
CLAUDE_BIN="$HOME/.claude/local/claude"
LOG_FILE="$HOME/.doublecopy/pr-processor.log"
LOCK_FILE="$HOME/.doublecopy/pr-processor.lock"

mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"
}

# Lock file to prevent concurrent runs
acquire_lock() {
    if [ -f "$LOCK_FILE" ]; then
        LOCK_PID=$(cat "$LOCK_FILE" 2>/dev/null)
        if [ -n "$LOCK_PID" ] && kill -0 "$LOCK_PID" 2>/dev/null; then
            log "ERROR: Another instance is running (PID: $LOCK_PID)"
            exit 1
        else
            log "WARNING: Stale lock file found, removing..."
            rm -f "$LOCK_FILE"
        fi
    fi
    echo $$ > "$LOCK_FILE"
    trap 'rm -f "$LOCK_FILE"' EXIT
}


acquire_lock

# Check prerequisites
if ! command -v gh &> /dev/null; then
    log "ERROR: GitHub CLI (gh) not found. Install with: brew install gh"
    exit 1
fi

if ! gh auth status &> /dev/null; then
    log "ERROR: GitHub CLI not authenticated. Run: gh auth login"
    exit 1
fi

if [ ! -x "$CLAUDE_BIN" ]; then
    CLAUDE_BIN=$(command -v claude 2>/dev/null || echo "")
    if [ -z "$CLAUDE_BIN" ]; then
        log "ERROR: Claude CLI not found"
        exit 1
    fi
fi

cd "$VAULT_DIR" || exit 1

log "=== DoubleCopy PR Processor ==="
log "Repository: $REPO"
log "Looking for PRs with label: $INBOX_LABEL"

# List open PRs with inbox label
PRS=$(gh pr list --repo "$REPO" --label "$INBOX_LABEL" --state open --json number,title,body --jq '.[] | @base64')

if [ -z "$PRS" ]; then
    log "No PRs found with label '$INBOX_LABEL'"
    exit 0
fi

COUNT=$(echo "$PRS" | wc -l | tr -d ' ')
log "Found $COUNT PR(s) to process"

MAX_PARALLEL=3  # Number of concurrent Claude captures
PIDS=()
RESULTS_DIR=$(mktemp -d)
trap 'rm -rf "$RESULTS_DIR"' EXIT

# Process a single PR in a subshell (designed to run in background)
process_single_pr() {
    local PR_NUMBER="$1"
    local CONTENT="$2"
    local RESULT_FILE="$RESULTS_DIR/$PR_NUMBER"

    log "=== Starting PR #$PR_NUMBER ==="

    # Unset CLAUDECODE so claude can launch from within a Claude Code session
    unset CLAUDECODE

    OUTPUT=$("$CLAUDE_BIN" --dangerously-skip-permissions -p "/kf-claude:capture $CONTENT" 2>&1)
    EXIT_CODE=$?

    if [ $EXIT_CODE -eq 0 ]; then
        log "✅ PR #$PR_NUMBER: capture succeeded"
        gh pr close "$PR_NUMBER" --repo "$REPO" --comment "Processed by DoubleCopy desktop app" 2>/dev/null || true
        gh pr edit "$PR_NUMBER" --repo "$REPO" --remove-label "$INBOX_LABEL" --add-label "$PROCESSED_LABEL" 2>/dev/null || true
        echo "SUCCESS" > "$RESULT_FILE"
    else
        log "❌ PR #$PR_NUMBER: capture failed (exit $EXIT_CODE)"
        log "Error: ${OUTPUT:0:300}"
        echo "FAILED" > "$RESULT_FILE"
    fi
}

for PR_B64 in $PRS; do
    # Decode base64 JSON
    PR_JSON=$(echo "$PR_B64" | base64 -d)

    PR_NUMBER=$(echo "$PR_JSON" | jq -r '.number')
    PR_TITLE=$(echo "$PR_JSON" | jq -r '.title')
    PR_BODY=$(echo "$PR_JSON" | jq -r '.body // ""')

    log "Queuing PR #$PR_NUMBER: $PR_TITLE"

    # Extract content for capture
    if echo "$PR_BODY" | grep -q "^---"; then
        CONTENT=$(echo "$PR_BODY" | awk '/^---$/{n++; next} n>=2')
    else
        CONTENT="$PR_BODY"
    fi

    if [ -z "$CONTENT" ] || [ "$CONTENT" = "null" ]; then
        CONTENT="$PR_TITLE"
    fi

    CONTENT=$(echo "$CONTENT" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')

    # Semaphore: wait until a slot is free
    while [ "${#PIDS[@]}" -ge "$MAX_PARALLEL" ]; do
        NEW_PIDS=()
        for pid in "${PIDS[@]}"; do
            if kill -0 "$pid" 2>/dev/null; then
                NEW_PIDS+=("$pid")
            fi
        done
        PIDS=("${NEW_PIDS[@]}")
        [ "${#PIDS[@]}" -ge "$MAX_PARALLEL" ] && sleep 1
    done

    # Launch capture in background
    process_single_pr "$PR_NUMBER" "$CONTENT" &
    PIDS+=($!)
done

# Wait for all remaining background jobs
log "Waiting for all parallel captures to finish..."
for pid in "${PIDS[@]}"; do
    wait "$pid" 2>/dev/null || true
done

# Tally results
PROCESSED=$(grep -rl "SUCCESS" "$RESULTS_DIR" 2>/dev/null | wc -l | tr -d ' ')
FAILED=$(grep -rl "FAILED" "$RESULTS_DIR" 2>/dev/null | wc -l | tr -d ' ')

log ""
log "=== PR Processing Complete ==="
log "Processed: $PROCESSED, Failed: $FAILED"

# Commit and push if any notes were created
if [ $PROCESSED -gt 0 ]; then
    log "Checking for new files to commit..."
    git add -A
    if ! git diff --staged --quiet; then
        git commit -m "DoubleCopy: Processed $PROCESSED PR capture(s)

Co-Authored-By: Claude Opus 4.5 <noreply@anthropic.com>"
        git push
        log "Pushed to GitHub"
    fi
fi

# macOS notification
if [ $PROCESSED -gt 0 ]; then
    osascript -e "display notification \"Processed $PROCESSED PR(s)\" with title \"DoubleCopy\"" 2>/dev/null || true
fi

exit 0
