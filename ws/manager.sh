#!/bin/bash
# scripts/ws/manager.sh
# -----------------------------------------------------------------------------
# AI Agent Workspace Manager
# Handles Git Worktrees for parallel agent execution using City names.
# -----------------------------------------------------------------------------

# Configuration
# Use WS_PROJECT_ROOT if set (from wrapper.sh), otherwise default to current directory
PROJECT_ROOT="${WS_PROJECT_ROOT:-$(pwd)}"
WORKTREE_BASE="$PROJECT_ROOT/.worktrees"

# Auto-detect main branch from remote, fall back to 'main'
MAIN_BRANCH=$(git -C "$PROJECT_ROOT" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@')
MAIN_BRANCH="${MAIN_BRANCH:-main}"

# Source city data
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$SCRIPT_DIR/cities.sh" ]; then
    source "$SCRIPT_DIR/cities.sh"
else
    # Fallback if cities file missing
    CITY_DATA=("workspace|Default workspace")
fi

# Helper: Get fact for a city
get_city_fact() {
    local city=$1
    for entry in "${CITY_DATA[@]}"; do
        if [ "${entry%%|*}" = "$city" ]; then
            echo "${entry#*|}"
            return
        fi
    done
}

# Colors
GREEN='\033[0;32m'
LIGHT_GREEN='\033[1;32m'  # For branch names
BLUE='\033[0;34m'
LIGHT_BLUE='\033[1;34m'   # For worktree paths
YELLOW='\033[1;33m'       # For city names
RED='\033[0;31m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# Symbols
CHECK="✅"
ARROW="→"

# -----------------------------------------------------------------------------
# Helper: Shuffle stdin lines (works on both Linux and macOS)
# -----------------------------------------------------------------------------
shuffle_lines() {
    if command -v shuf > /dev/null 2>&1; then
        shuf
    else
        perl -MList::Util=shuffle -e 'print shuffle <STDIN>'
    fi
}

# -----------------------------------------------------------------------------
# Helper: Pick a random, unused city name
# -----------------------------------------------------------------------------
generate_city_name() {
    # Extract city names only, shuffle, and pick the first unused one
    local cities=()
    for entry in "${CITY_DATA[@]}"; do
        cities+=("${entry%%|*}")
    done

    # Shuffle and iterate safely (handle names with special chars)
    local shuffled
    shuffled=$(printf "%s\n" "${cities[@]}" | shuffle_lines)

    while IFS= read -r city; do
        if [ ! -d "$WORKTREE_BASE/$city" ]; then
            echo "$city"
            return
        fi
    done <<< "$shuffled"

    # Fallback unique ID
    echo "ws-$(date +%s)"
}

# -----------------------------------------------------------------------------
# Command: INIT
# Logic:
# 1. Assign a City Name for the workspace.
# 2. If branch EXISTS -> Check it out in the new workspace.
# 3. If branch is NEW -> Create it from main and check it out.
# 4. Run init.sh to set up the workspace.
# -----------------------------------------------------------------------------
cmd_init() {
    local BRANCH_NAME=$1
    if [ -z "$BRANCH_NAME" ]; then echo -e "${RED}Error: Missing branch name.${NC}" >&2; return 1; fi

    local CITY=$(generate_city_name)
    local TARGET_DIR="$WORKTREE_BASE/$CITY"
    local INIT_SCRIPT="$SCRIPT_DIR/init.sh"

    local IS_NEW_BRANCH="false"

    # Check if branch already exists (run git from project root)
    if git -C "$PROJECT_ROOT" show-ref --verify --quiet "refs/heads/$BRANCH_NAME"; then
        # --- Existing Branch ---
        # Create worktree pointing to existing branch
        if ! git -C "$PROJECT_ROOT" worktree add "$TARGET_DIR" "$BRANCH_NAME" > /dev/null 2>&1; then
            echo -e "${RED}Error: Could not check out '$BRANCH_NAME'.${NC}" >&2
            echo "   (It might already be active in another workspace. Check 'ws list')" >&2
            return 1
        fi
    else
        # --- New Branch ---
        IS_NEW_BRANCH="true"
        # Create worktree with new branch based on MAIN
        if ! git -C "$PROJECT_ROOT" worktree add -b "$BRANCH_NAME" "$TARGET_DIR" "$MAIN_BRANCH" > /dev/null 2>&1; then
            echo -e "${RED}Error: Could not create branch '$BRANCH_NAME'.${NC}" >&2
            return 1
        fi
    fi

    # Run initialization script if it exists (show errors, hide stdout)
    if [ -x "$INIT_SCRIPT" ]; then
        "$INIT_SCRIPT" "$TARGET_DIR" > /dev/null
    fi

    # Get fun fact for the city
    local FACT=$(get_city_fact "$CITY")

    # Output city name, path, fact, branch name, and is_new for wrapper to use
    # Use | as delimiter since facts may contain : (times, URLs)
    echo "$CITY|$TARGET_DIR|$FACT|$BRANCH_NAME|$IS_NEW_BRANCH"
}

# -----------------------------------------------------------------------------
# Command: REMOVE
# Logic: Snapshot changes if dirty, then remove folder.
#        Delete branch if fully merged, preserve if has unmerged commits.
# -----------------------------------------------------------------------------
cmd_remove() {
    local CITY=$1
    local TARGET_DIR="$WORKTREE_BASE/$CITY"

    if [ ! -d "$TARGET_DIR" ]; then
        echo -e "${RED}Workspace '$CITY' not found.${NC}" >&2
        return 1
    fi

    # Capitalize city name for display (awk for macOS compatibility)
    local CITY_DISPLAY=$(echo "$CITY" | awk '{print toupper(substr($0,1,1)) substr($0,2)}')

    # Get branch name before removing
    local BRANCH=$(git -C "$TARGET_DIR" rev-parse --abbrev-ref HEAD 2>/dev/null)

    # Check if worktree is dirty and snapshot if needed
    local SNAPSHOTTED="false"
    if [[ -n $(git -C "$TARGET_DIR" status --porcelain) ]]; then
        git -C "$TARGET_DIR" add .
        git -C "$TARGET_DIR" commit -m "chore: workspace removal snapshot ($(date '+%Y-%m-%d %H:%M:%S'))" --no-verify > /dev/null
        SNAPSHOTTED="true"
    fi

    git -C "$PROJECT_ROOT" worktree remove "$TARGET_DIR" > /dev/null 2>&1

    # Smart branch cleanup: delete if fully merged, preserve if has unmerged commits
    local BRANCH_DELETED="false"
    local UNMERGED_COMMITS=$(git -C "$PROJECT_ROOT" log "$MAIN_BRANCH".."$BRANCH" --oneline 2>/dev/null)

    if [ -z "$UNMERGED_COMMITS" ]; then
        # Branch is fully merged - safe to delete
        if git -C "$PROJECT_ROOT" branch -d "$BRANCH" > /dev/null 2>&1; then
            BRANCH_DELETED="true"
        fi
    fi

    echo "" >&2
    echo -e "🗑️  Removed workspace ${YELLOW}${CITY_DISPLAY}${NC}" >&2
    echo "" >&2
    echo -e "Deleted git worktree: ${LIGHT_BLUE}${TARGET_DIR}${NC}" >&2
    if [ "$BRANCH_DELETED" = "true" ]; then
        echo -e "Branch deleted: ${LIGHT_GREEN}${BRANCH}${NC} (was fully merged)" >&2
    else
        echo -e "Branch preserved: ${LIGHT_GREEN}${BRANCH}${NC} (has unmerged commits)" >&2
    fi
    if [ "$SNAPSHOTTED" = "true" ]; then
        echo "Uncommitted changes were saved before removal" >&2
    fi
    echo "✅ Done." >&2
    echo "" >&2
}

# -----------------------------------------------------------------------------
# Command: PATH (Helper for 'ws set')
# -----------------------------------------------------------------------------
cmd_path() {
    local TARGET_DIR="$WORKTREE_BASE/$1"
    [ -d "$TARGET_DIR" ] && echo "$TARGET_DIR" || echo "error"
}

# -----------------------------------------------------------------------------
# Command: LIST
# -----------------------------------------------------------------------------
cmd_list() {
    echo -e "${BOLD}Workspaces${NC}" >&2

    local found=0
    if [ -d "$WORKTREE_BASE" ]; then
        for dir in "$WORKTREE_BASE"/*; do
            [ -d "$dir" ] || continue
            found=1
            local dirname=$(basename "$dir")
            local branch=$(git -C "$dir" rev-parse --abbrev-ref HEAD 2>/dev/null)
            printf "   ${YELLOW}%-12s${NC} ${ARROW} ${LIGHT_GREEN}%s${NC}\n" "$dirname" "$branch" >&2
        done
    fi

    if [ $found -eq 0 ]; then
        echo -e "   ${YELLOW}(none yet)${NC}" >&2
    fi
}

# Dispatcher
case "$1" in
    "init")   cmd_init "$2" ;;
    "remove") cmd_remove "$2" ;;
    "path")   cmd_path "$2" ;;
    "list")   cmd_list ;;
    *) echo "Usage: $0 {init|remove|path|list}" >&2; exit 1 ;;
esac
