# ws - Worktree Workspace Manager

A CLI tool for managing git worktrees with memorable city names. Work on multiple branches simultaneously without stashing or switching.

## Why?

- Handling git worktrees manually is soo much work.
- You need separate workspaces for different AI agents to mess with.

## Installation

Source the wrapper in your shell configuration (`~/.zshrc` or `~/.bashrc`):

```bash
source /path/to/ws/wrapper.sh
```

## Usage

### Create a workspace

```bash
ws init feature/my-feature
```

Creates a new worktree, assigns a city name, and moves your terminal there.

### Switch to a workspace

```bash
ws set tokyo
```

Jump to an existing workspace by its city name.

### List workspaces

```bash
ws list
```

Shows all active workspaces and their branches.

### Remove a workspace

```bash
ws remove tokyo
```

Safely removes the workspace. Uncommitted changes are snapshotted, and branches with unmerged commits are preserved.

## How It Works

Git worktrees allow you to check out multiple branches simultaneously in separate directories. This tool wraps git worktree commands with:

- Memorable city names instead of paths
- Automatic workspace initialization
- Safe removal with change preservation

## Customization

Edit `ws/init.sh` to add project-specific setup that runs when creating a workspace:

- Copy environment files
- Create symlinks
- Install dependencies
- Run setup commands

## License

MIT
