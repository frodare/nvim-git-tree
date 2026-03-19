# nvim-git-tree

A [neo-tree.nvim](https://github.com/nvim-neo-tree/neo-tree.nvim) custom source that shows files changed between your working tree and a chosen base branch — a persistent sidebar tree for branch comparison.

Equivalent to VS Code's [Git Tree Compare](https://github.com/letmaik/vscode-git-tree-compare) extension.

## Features

- Three comparison modes: branch (PR-style), working tree (all uncommitted changes), staged only
- Hierarchical tree or flat list view, togglable at runtime
- Merge-base comparison (PR-style) by default
- Side-by-side diff view against the base
- Interactive branch/mode selector
- Auto-refresh on file save and git state changes
- Compact single-child directories
- Status indicators: Modified (M), Added (A), Deleted (D), Renamed (R), Untracked (?)

## Requirements

- Neovim >= 0.10.0
- [neo-tree.nvim](https://github.com/nvim-neo-tree/neo-tree.nvim) v3.x
- [nui.nvim](https://github.com/MunifTanjim/nui.nvim) (required by neo-tree)
- [plenary.nvim](https://github.com/nvim-lua/plenary.nvim) (required by neo-tree)

## Installation

### lazy.nvim

```lua
{
  "frodare/nvim-git-tree",
  dependencies = {
    "nvim-neo-tree/neo-tree.nvim",
  },
}
```

## Setup

Add `"git_compare"` to your neo-tree sources. This is required for the source to appear when cycling through panes with `>` / `<`.

```lua
require("neo-tree").setup({
  sources = {
    "filesystem",
    "buffers",
    "git_status",
    "git_compare",
  },
  git_compare = {
    -- defaults shown
    base_ref = "main",
    compare_mode = "branch",   -- "branch", "working_tree", or "staged"
    diff_mode = "merge_base",  -- "merge_base" or "direct"
    list_mode = false,         -- true = flat list, false = directory tree
    auto_refresh = true,
    find_renames = true,
    include_untracked = true,
    compact_folders = true,
  },
})
```

## Usage

```
:Neotree git_compare
```

Or cycle to it from any other neo-tree pane with `>`.

### Commands

| Command | Description |
|---|---|
| `:GitCompare [ref]` | Open the git_compare pane, optionally switching to branch `ref` |
| `:GitCompareBase <ref>` | Change the base branch on an already-open pane |

## Keybindings

Default bindings inside the git_compare pane:

| Key | Action |
|---|---|
| `<cr>` | Open side-by-side diff |
| `o` | Open file |
| `h` | Collapse folder (or move to parent and collapse) |
| `l` | Expand folder (or open diff if on a file) |
| `b` | Open branch/mode picker |
| `w` | Switch to working tree mode (all uncommitted changes) |
| `L` | Toggle between tree and flat list view |
| `R` | Refresh |
| `]g` | Next changed file |
| `[g` | Previous changed file |
| `ga` | Stage file (`git add`) |
| `gA` | Stage all files (`git add -A`) |
| `gu` | Unstage file |
| `gU` | Undo last commit |
| `gr` | Revert file |
| `gc` | Commit |
| `gp` | Push |
| `gg` | Commit and push |

All bindings can be overridden in the `git_compare.window.mappings` section of your neo-tree setup.

## Comparison modes

### Branch mode (default)

Compares your working tree against a chosen base branch using merge-base (PR-style). Press `b` to open the branch picker and select any branch.

### Working tree mode

Shows all uncommitted changes — both staged and unstaged — against `HEAD`. Press `w` to switch to this mode instantly, or select `[WORKING TREE]` in the branch picker (`b`).

### Staged only mode

Shows only staged changes (what would be committed) against `HEAD`. The diff view shows `HEAD` on the left and the index on the right. Select `[STAGED ONLY]` in the branch picker (`b`).

## List mode

Press `L` to toggle between tree view and flat list view. In flat list mode all changed files are shown alphabetically by filename with no directory nesting. Useful for repos with deep directory structures or when you want a quick overview.

## License

MIT
