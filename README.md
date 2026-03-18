# nvim-git-tree

A [neo-tree.nvim](https://github.com/nvim-neo-tree/neo-tree.nvim) custom source that shows files changed between your working tree and a chosen base branch — a persistent sidebar tree for branch comparison.

Equivalent to VS Code's [Git Tree Compare](https://github.com/letmaik/vscode-git-tree-compare) extension.

## Features

- Hierarchical directory tree of changed files (not a flat list)
- Merge-base comparison (PR-style) by default
- Click to open a diff view against the base branch
- Interactive branch selector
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
  "your-username/nvim-git-tree",
  dependencies = {
    "nvim-neo-tree/neo-tree.nvim",
  },
}
```

## Setup

Add `"git_compare"` to your neo-tree sources:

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
    diff_mode = "merge_base", -- "merge_base" or "direct"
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

## License

MIT
