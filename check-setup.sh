#!/bin/bash
# =============================================================================
# DoubleCopy — Check Setup
# Verifies all prerequisites for the DoubleCopy capture flow.
# Returns exit 0 if all checks pass, 1 if any check fails.
#
# Usage:
#   ./check-setup.sh            # human-readable table
#   ./check-setup.sh --json     # machine-readable JSON (for Swift UI)
#   ./check-setup.sh --quiet    # no stdout, exit code only
#   ./check-setup.sh --no-color # disable ANSI colors
# =============================================================================

set -u

# ---------------------------------------------------------------------------
# Flags
# ---------------------------------------------------------------------------
MODE="text"   # text | json | quiet
USE_COLOR=1

for arg in "$@"; do
    case "$arg" in
        --json)     MODE="json" ;;
        --quiet)    MODE="quiet" ;;
        --no-color) USE_COLOR=0 ;;
        -h|--help)
            sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *)
            echo "Unknown flag: $arg" >&2
            exit 2
            ;;
    esac
done

# Disable color when not on a TTY or when requested
if [ ! -t 1 ] || [ "$USE_COLOR" -eq 0 ] || [ "$MODE" != "text" ]; then
    USE_COLOR=0
fi

if [ "$USE_COLOR" -eq 1 ]; then
    C_GREEN=$(tput setaf 2 2>/dev/null || echo "")
    C_RED=$(tput setaf 1 2>/dev/null || echo "")
    C_DIM=$(tput setaf 8 2>/dev/null || echo "")
    C_BOLD=$(tput bold 2>/dev/null || echo "")
    C_RESET=$(tput sgr0 2>/dev/null || echo "")
else
    C_GREEN=""; C_RED=""; C_DIM=""; C_BOLD=""; C_RESET=""
fi

# ---------------------------------------------------------------------------
# Results accumulator (parallel arrays — no associative arrays for bash 3.x)
# ---------------------------------------------------------------------------
RESULT_NAMES=()
RESULT_STATUS=()   # "pass" | "fail"
RESULT_DETAIL=()   # short status detail (e.g. "claude 0.12.0")
RESULT_HINTS=()    # install hint shown on failure

record() {
    # record <name> <pass|fail> <detail> <hint>
    RESULT_NAMES+=("$1")
    RESULT_STATUS+=("$2")
    RESULT_DETAIL+=("$3")
    RESULT_HINTS+=("$4")
}

# ---------------------------------------------------------------------------
# Individual checks
# ---------------------------------------------------------------------------

check_claude_installed() {
    local name="claude CLI installed"
    local hint="brew install anthropic/claude-code/claude  (or: curl -fsSL https://claude.ai/install.sh | bash)"
    if command -v claude >/dev/null 2>&1; then
        local v
        v=$(claude --version 2>/dev/null | head -1 | tr -d '\n')
        record "$name" "pass" "${v:-present}" "$hint"
    else
        record "$name" "fail" "not found on PATH" "$hint"
    fi
}

check_claude_authenticated() {
    local name="claude CLI authenticated"
    local hint="Run: claude  (then complete /login interactively)"

    if ! command -v claude >/dev/null 2>&1; then
        record "$name" "fail" "skipped — claude not installed" "$hint"
        return
    fi

    # Probe for credentials. Claude Code stores auth in one of several places;
    # check the common ones. A non-empty match is good enough as a first pass.
    local found=0
    for candidate in \
        "$HOME/.claude/.credentials.json" \
        "$HOME/.claude/credentials.json" \
        "$HOME/.config/claude/credentials.json" \
        "$HOME/Library/Application Support/Claude/credentials.json"; do
        if [ -s "$candidate" ]; then
            found=1
            break
        fi
    done

    # Secondary probe: macOS keychain (Claude Code stores tokens there too).
    if [ "$found" -eq 0 ] && command -v security >/dev/null 2>&1; then
        if security find-generic-password -s "Claude Code-credentials" >/dev/null 2>&1; then
            found=1
        fi
    fi

    if [ "$found" -eq 1 ]; then
        record "$name" "pass" "credentials present" "$hint"
    else
        record "$name" "fail" "no credentials found" "$hint"
    fi
}

check_claude_bin_for_capture() {
    # capture.sh hardcodes CLAUDE_BIN="$HOME/.local/bin/claude" and falls back to
    # `command -v claude`. Surface whichever path will actually be used.
    local name="claude binary for capture.sh"
    local hint="Symlink claude into ~/.local/bin: mkdir -p ~/.local/bin && ln -sf \"\$(command -v claude)\" ~/.local/bin/claude"
    local preferred="$HOME/.local/bin/claude"

    if [ -x "$preferred" ]; then
        record "$name" "pass" "$preferred" "$hint"
        return
    fi

    local fallback
    fallback=$(command -v claude 2>/dev/null || echo "")
    if [ -n "$fallback" ] && [ -x "$fallback" ]; then
        record "$name" "pass" "fallback: $fallback" "$hint"
    else
        record "$name" "fail" "$preferred missing and no PATH fallback" "$hint"
    fi
}

check_ytdlp() {
    local name="yt-dlp installed"
    local hint="brew install yt-dlp"
    if command -v yt-dlp >/dev/null 2>&1; then
        local v
        v=$(yt-dlp --version 2>/dev/null | head -1)
        record "$name" "pass" "${v:-present}" "$hint"
    else
        record "$name" "fail" "not found on PATH" "$hint"
    fi
}

check_gh_installed() {
    local name="gh CLI installed"
    local hint="brew install gh"
    if command -v gh >/dev/null 2>&1; then
        local v
        v=$(gh --version 2>/dev/null | head -1)
        record "$name" "pass" "${v:-present}" "$hint"
    else
        record "$name" "fail" "not found on PATH" "$hint"
    fi
}

check_gh_authenticated() {
    local name="gh CLI authenticated"
    local hint="Run: gh auth login"
    if ! command -v gh >/dev/null 2>&1; then
        record "$name" "fail" "skipped — gh not installed" "$hint"
        return
    fi
    if gh auth status >/dev/null 2>&1; then
        record "$name" "pass" "authenticated" "$hint"
    else
        record "$name" "fail" "gh auth status failed" "$hint"
    fi
}

check_vault_path() {
    local name="Obsidian vault (myrag)"
    local hint="Clone or move the vault to ~/Documents/Obsidian/myrag (must contain a notes/ subdir)"
    local vault="$HOME/Documents/Obsidian/myrag"
    if [ -d "$vault/notes" ]; then
        record "$name" "pass" "$vault" "$hint"
    elif [ -d "$vault" ]; then
        record "$name" "fail" "$vault exists but notes/ subdir missing" "$hint"
    else
        record "$name" "fail" "$vault does not exist" "$hint"
    fi
}

check_kfcli_plugin() {
    local name="kf-cli plugin installed"
    local hint="In Claude Code: /plugin marketplace add zorskill@ZorCorp/zorskill  then  /plugin install kf-cli@zorskill"
    local plugin_dir="$HOME/.claude/plugins/marketplaces/zorskill/plugins/kf-cli"
    if [ -f "$plugin_dir/commands/capture.md" ]; then
        record "$name" "pass" "$plugin_dir" "$hint"
    else
        record "$name" "fail" "commands/capture.md missing at $plugin_dir" "$hint"
    fi
}

# ---------------------------------------------------------------------------
# Run all checks
# ---------------------------------------------------------------------------
check_claude_installed
check_claude_authenticated
check_claude_bin_for_capture
check_ytdlp
check_gh_installed
check_gh_authenticated
check_vault_path
check_kfcli_plugin

# ---------------------------------------------------------------------------
# Tally
# ---------------------------------------------------------------------------
TOTAL=${#RESULT_NAMES[@]}
PASSED=0
for s in "${RESULT_STATUS[@]}"; do
    [ "$s" = "pass" ] && PASSED=$((PASSED + 1))
done
FAILED=$((TOTAL - PASSED))

# ---------------------------------------------------------------------------
# Output
# ---------------------------------------------------------------------------

emit_text() {
    local fmt="%-34s  %-6s  %s\n"
    printf "${C_BOLD}%-34s  %-6s  %s${C_RESET}\n" "CHECK" "STATUS" "DETAIL"
    printf -- "--------------------------------------------------------------------------------\n"
    local i
    for ((i = 0; i < TOTAL; i++)); do
        local status_tag
        if [ "${RESULT_STATUS[$i]}" = "pass" ]; then
            status_tag="${C_GREEN}PASS${C_RESET}"
        else
            status_tag="${C_RED}FAIL${C_RESET}"
        fi
        printf "$fmt" "${RESULT_NAMES[$i]}" "$status_tag" "${RESULT_DETAIL[$i]}"
        if [ "${RESULT_STATUS[$i]}" = "fail" ]; then
            printf "${C_DIM}  ↳ hint: %s${C_RESET}\n" "${RESULT_HINTS[$i]}"
        fi
    done
    printf -- "--------------------------------------------------------------------------------\n"
    if [ "$FAILED" -eq 0 ]; then
        printf "${C_GREEN}%d/%d checks passed${C_RESET}\n" "$PASSED" "$TOTAL"
    else
        printf "${C_RED}%d/%d checks passed — %d failing${C_RESET}\n" "$PASSED" "$TOTAL" "$FAILED"
    fi
}

emit_json() {
    # Hand-rolled JSON — no jq dependency.
    local i first=1
    printf '{"total":%d,"passed":%d,"failed":%d,"checks":[' "$TOTAL" "$PASSED" "$FAILED"
    for ((i = 0; i < TOTAL; i++)); do
        [ "$first" -eq 0 ] && printf ','
        first=0
        # Escape backslashes and double quotes
        local name=${RESULT_NAMES[$i]//\\/\\\\}; name=${name//\"/\\\"}
        local detail=${RESULT_DETAIL[$i]//\\/\\\\}; detail=${detail//\"/\\\"}
        local hint=${RESULT_HINTS[$i]//\\/\\\\}; hint=${hint//\"/\\\"}
        printf '{"name":"%s","status":"%s","detail":"%s","hint":"%s"}' \
            "$name" "${RESULT_STATUS[$i]}" "$detail" "$hint"
    done
    printf ']}\n'
}

case "$MODE" in
    text)  emit_text ;;
    json)  emit_json ;;
    quiet) : ;;
esac

# ---------------------------------------------------------------------------
# Exit code
# ---------------------------------------------------------------------------
if [ "$FAILED" -eq 0 ]; then
    exit 0
else
    exit 1
fi
