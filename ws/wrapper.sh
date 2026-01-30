#!/bin/bash
# scripts/ws/wrapper.sh
# -----------------------------------------------------------------------------
# AI Agent Workspace Manager - Shell Function
# Source this file from your ~/.zshrc or ~/.bashrc
# -----------------------------------------------------------------------------

# Redirect to main repo's version if sourced from a worktree
# This ensures the latest version is always used
_WS_SCRIPT_PATH="${BASH_SOURCE[0]}"
if [[ "$_WS_SCRIPT_PATH" == */.worktrees/* ]]; then
    _WS_GIT_COMMON=$(git rev-parse --git-common-dir 2>/dev/null)
    if [[ -n "$_WS_GIT_COMMON" ]]; then
        [[ "$_WS_GIT_COMMON" != /* ]] && _WS_GIT_COMMON="$(pwd)/$_WS_GIT_COMMON"
        _WS_MAIN_REPO=$(dirname "$(realpath "$_WS_GIT_COMMON")")
        if [[ -f "$_WS_MAIN_REPO/scripts/ws/wrapper.sh" ]]; then
            source "$_WS_MAIN_REPO/scripts/ws/wrapper.sh"
            unset _WS_SCRIPT_PATH _WS_GIT_COMMON _WS_MAIN_REPO
            return 0 2>/dev/null || exit 0
        fi
    fi
fi
unset _WS_SCRIPT_PATH _WS_GIT_COMMON _WS_MAIN_REPO

# Get the main repository root (works from main repo, worktrees, or subdirectories)
_ws_get_project_root() {
    local git_common_dir
    git_common_dir=$(git rev-parse --git-common-dir 2>/dev/null) || return 1
    # Make absolute if relative
    if [[ "$git_common_dir" != /* ]]; then
        git_common_dir="$(pwd)/$git_common_dir"
    fi
    dirname "$(realpath "$git_common_dir")"
}

ws() {
    # Resolve project root (works from main repo, worktrees, or subdirectories)
    local PROJECT_ROOT
    PROJECT_ROOT=$(_ws_get_project_root) || {
        echo "Error: Not inside a git repository."
        return 1
    }

    local MANAGER_SCRIPT="$PROJECT_ROOT/scripts/ws/manager.sh"

    if [ ! -f "$MANAGER_SCRIPT" ]; then
        echo "Error: 'scripts/ws/manager.sh' not found in $PROJECT_ROOT"
        return 1
    fi

    local CMD=$1
    local ARG=$2

    # Colors
    local YELLOW='\033[1;33m'       # For city names
    local LIGHT_GREEN='\033[1;32m'  # For branch names
    local LIGHT_BLUE='\033[1;34m'   # For worktree paths
    local NC='\033[0m'

    # Helper to capitalize city name (awk for macOS compatibility)
    _ws_capitalize() {
        echo "$1" | awk '{print toupper(substr($0,1,1)) substr($0,2)}'
    }

    case "$CMD" in
        "init")
            if [ -z "$ARG" ]; then
                echo "Usage: ws init <branch>"
                return 1
            fi
            # Execute script, capture city|path|fact|branch|is_new output
            # Uses | as delimiter since facts may contain : (times, URLs)
            local OUTPUT=$(WS_PROJECT_ROOT="$PROJECT_ROOT" $MANAGER_SCRIPT init "$ARG")
            local CITY=$(echo "$OUTPUT" | cut -d'|' -f1)
            local DIR=$(echo "$OUTPUT" | cut -d'|' -f2)
            local FACT=$(echo "$OUTPUT" | cut -d'|' -f3)
            local BRANCH=$(echo "$OUTPUT" | cut -d'|' -f4)
            local IS_NEW=$(echo "$OUTPUT" | cut -d'|' -f5)

            # If path is valid, jump into it
            if [ -d "$DIR" ]; then
                cd "$DIR"
                echo ""
                echo -e "✈️  Welcome to ${YELLOW}$(_ws_capitalize "$CITY")${NC}!"
                if [ -n "$FACT" ]; then
                    echo "$FACT"
                fi
                echo ""
                if [ "$IS_NEW" = "true" ]; then
                    echo -e "Creating new branch: ${LIGHT_GREEN}$BRANCH${NC}"
                else
                    echo -e "Checked out branch: ${LIGHT_GREEN}$BRANCH${NC}"
                fi
                echo -e "Moved terminal to: ${LIGHT_BLUE}$DIR${NC}"
                echo "✅ Ready."
                echo ""
            fi
            ;;

        "set")
            if [ -z "$ARG" ]; then
                echo "Usage: ws set <city>"
                return 1
            fi
            local DIR=$(WS_PROJECT_ROOT="$PROJECT_ROOT" $MANAGER_SCRIPT path "$ARG")

            if [ "$DIR" != "error" ] && [ -d "$DIR" ]; then
                cd "$DIR"
                echo ""
                echo -e "✈️  Welcome back to ${YELLOW}$(_ws_capitalize "$ARG")${NC}!"
                echo ""
                echo -e "Moved terminal to: ${LIGHT_BLUE}$DIR${NC}"
                echo "✅ Ready."
                echo ""
            else
                echo "Workspace '$ARG' does not exist."
            fi
            ;;

        "remove")
            if [ -z "$ARG" ]; then
                echo "Usage: ws remove <city>"
                return 1
            fi
            # Get worktree path before removing to check if we're inside it
            local WORKTREE_DIR=$(WS_PROJECT_ROOT="$PROJECT_ROOT" $MANAGER_SCRIPT path "$ARG")
            local CURRENT_DIR=$(pwd)

            WS_PROJECT_ROOT="$PROJECT_ROOT" $MANAGER_SCRIPT remove "$ARG"

            # If we were inside the removed worktree, move back to main repo
            if [[ "$WORKTREE_DIR" != "error" && "$CURRENT_DIR" == "$WORKTREE_DIR"* ]]; then
                cd "$PROJECT_ROOT"
                echo ""
                echo -e "Moved terminal to: ${LIGHT_BLUE}$PROJECT_ROOT${NC}"
            fi
            ;;

        "list")
            WS_PROJECT_ROOT="$PROJECT_ROOT" $MANAGER_SCRIPT list
            ;;

        *)
            echo "Usage: ws {init|set|remove|list}"
            echo "  init <branch> : Create workspace for branch (new or existing)"
            echo "  set <city>    : Jump to existing workspace"
            echo "  remove <city> : Safe-delete workspace (snapshots changes)"
            echo "  list          : Show active workspaces"
            ;;
    esac
}
