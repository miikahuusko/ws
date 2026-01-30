#!/bin/bash
# scripts/ws/init.sh
# -----------------------------------------------------------------------------
# Workspace Initialization Script
# Called after worktree creation to set up the workspace.
# Receives the workspace directory as the first argument.
# -----------------------------------------------------------------------------

TARGET_DIR="$1"

if [ -z "$TARGET_DIR" ] || [ ! -d "$TARGET_DIR" ]; then
    echo "Error: Invalid workspace directory" >&2
    exit 1
fi

# Get the repository root (parent of .worktrees)
REPO_ROOT="$(cd "$TARGET_DIR/.." && cd .. && pwd)"

# Copy .env if it exists
if [ -f "$REPO_ROOT/.env" ]; then
    cp "$REPO_ROOT/.env" "$TARGET_DIR/.env"
    echo "Copied .env"
fi

# Add additional project-specific setup here:
# - Copy other config files
# - Create symlinks
# - Run setup commands
# Example:
# cp "$REPO_ROOT/.env.local" "$TARGET_DIR/.env.local" 2>/dev/null || true
