# nvim-git-tree Research

## Goal

Create a Neovim plugin that provides a persistent sidebar tree showing files changed between the working tree and a chosen base branch — equivalent to the VS Code [Git Tree Compare](https://github.com/letmaik/vscode-git-tree-compare) extension. Should integrate with [neo-tree.nvim](https://github.com/nvim-neo-tree/neo-tree.nvim) as a custom source and use [vim-fugitive](https://github.com/tpope/vim-fugitive) for git/diff operations.

---

## 1. VS Code Git Tree Compare — Feature Reference

### Core Behavior
- Shows all files that differ between the current working tree and a selected base ref (branch/tag/commit)
- Files displayed in a **hierarchical folder tree** mirroring the repo directory structure (not a flat list)
- Only changed files/directories are shown — unchanged paths are omitted
- Uses **merge-base** by default (`git merge-base`) for PR-style comparison; optionally direct comparison

### UI/UX Patterns
- **Panel location**: Own activity bar container (draggable to Explorer, Source Control, etc.)
- **Branch selection**: Quick-pick dropdown from the tree title bar listing all branches/tags, sorted by most recent commit date
- **Click behavior**: Clicking a file opens a two-pane diff editor (configurable: open diff vs open file)
- **File decorations**: Status markers — Modified (M), Added (A), Deleted (D), Renamed (R) — with colored icons
- **Compact folders**: Single-child directories are flattened (e.g., `src/utils/` as one node)
- **Auto-refresh**: On file save (configurable, can disable for large repos)
- **Checkboxes**: Optional review checkboxes per file, auto-reset on modification
- **Context menu**: Open changes, open file, discard changes, open with difftool
- **Persistence**: Remembers selected base ref per repository; persists checkbox state

### Configuration Options
| Setting | Purpose |
|---------|---------|
| `diffMode` | Merge-base vs direct comparison |
| `autoRefresh` | Auto-refresh on file changes |
| `findRenames` | Rename detection (`-M` flag) |
| `openChanges` | Default click action (diff vs file) |
| `compactFolders` | Flatten single-child directories |
| `showCheckboxes` | Enable file review checkboxes |
| `iconsMinimal` | Compact icon layout |
| `collapsed` | Default folder expansion state |
| `refSortOrder` | Branch/tag sort (committerdate vs alphabetical) |

---

## 2. Neo-tree.nvim — Custom Source Architecture

### Source System
Neo-tree supports multiple "sources" — built-in ones are `filesystem`, `buffers`, and `git_status`. External sources can be added as separate plugins.

### Creating a Custom Source

**Official example**: [nvim-neo-tree/example-source](https://github.com/nvim-neo-tree/example-source)

**Required directory structure**:
```
lua/
  neo-tree/
    sources/
      git_compare/        -- source name
        init.lua          -- main module (required)
        commands.lua      -- command handlers for keymaps
        components.lua    -- custom renderers (optional)
```

Alternative: external namespace (e.g., `lua/my_plugin/git_compare/init.lua`) registered with a fully-qualified module path.

**Registration in user config**:
```lua
require("neo-tree").setup({
  sources = {
    "filesystem",
    "buffers",
    "git_status",
    "git_compare"  -- or "my_plugin.git_compare" for external namespace
  },
  git_compare = {
    -- source-specific config goes here
    window = { ... },
    renderers = { ... },
  },
})
```

**Opening the source**: `:Neotree git_compare`

### Required Module Exports (init.lua)

The source module must export a table with:

| Export | Purpose |
|--------|---------|
| `name` | String identifier for the source (e.g., `"git_compare"`) |
| `setup(config, global_config)` | Initialization with config from neo-tree setup |
| `navigate(state, path)` | Called when source is opened/navigated; must populate tree |
| `default_config` | Default configuration table |

Key neo-tree internal APIs to use:
- `require("neo-tree.ui.renderer").show_nodes(items, state)` — render items in the tree
- `require("neo-tree.utils").register_stat_provider(name, func)` — lazy stat loading
- `state.tree` — NUI tree object for the current source

### Node/Item Structure
Items passed to `show_nodes`:
```lua
{
  id = "unique_id",           -- unique identifier
  name = "display_name",      -- display text
  type = "file" | "directory", -- node type
  path = "/absolute/path",    -- optional filesystem path
  extra = { ... },            -- custom data (e.g., git status)
  children = { ... },         -- child items for directories
  stat = { ... },             -- optional: pre-loaded stats
  stat_provider = "name",     -- optional: lazy-load via registered provider
}
```

### Known Third-Party External Sources
- **neo-tree-diagnostics** — workspace diagnostics tree view
- **netman.nvim** — remote file browsing
- **neo-tree-tests-source** — Neotest integration
- **zk** — Zettelkasten note navigation

### Dependencies
- `MunifTanjim/nui.nvim` — UI components (tree rendering, popups)
- `nvim-lua/plenary.nvim` — async utilities, path handling
- `nvim-web-devicons` — file type icons (optional)

---

## 3. Vim-Fugitive — API for Git/Diff Operations

### Public API Functions (from `plugin/fugitive.vim`)

These are the **official public API** — functions in `autoload/fugitive.vim` are internal.

| Function | Purpose | Lua Usage |
|----------|---------|-----------|
| `FugitiveGitDir()` | Returns `.git` directory path | `vim.fn.FugitiveGitDir()` |
| `FugitiveWorkTree()` | Returns working tree root | `vim.fn.FugitiveWorkTree()` |
| `FugitiveHead(n)` | Current branch name (optional truncation) | `vim.fn.FugitiveHead()` |
| `FugitiveExecute(args, ...)` | Run git command, returns `{exit_status, stdout, stderr}` | `vim.fn.FugitiveExecute({'diff', '--name-status', 'main'})` |
| `FugitiveFind(object)` | Git object ref → `fugitive://` URL | `vim.fn.FugitiveFind('main:src/file.lua')` |
| `FugitiveParse(path)` | `fugitive://` URL → `[object, git_dir]` (inverse of Find) | `vim.fn.FugitiveParse(bufname)` |
| `FugitiveReal(path)` | `fugitive://` URL → real filesystem path | `vim.fn.FugitiveReal(bufname)` |
| `FugitivePath(path)` | Absolute path → path relative to repo root | `vim.fn.FugitivePath(abs_path)` |
| `FugitiveIsGitDir(path)` | Check if path is a valid `.git` directory | `vim.fn.FugitiveIsGitDir(path)` |
| `FugitiveExtractGitDir(path)` | Find `.git` dir by searching upward from path | `vim.fn.FugitiveExtractGitDir(path)` |
| `FugitiveConfig()` | Opaque config object for batch config queries | `vim.fn.FugitiveConfig()` |
| `FugitiveConfigGet(name)` | Read a git config value | `vim.fn.FugitiveConfigGet('user.name')` |
| `FugitiveRemoteUrl(remote)` | Get remote URL (resolves redirects/aliases) | `vim.fn.FugitiveRemoteUrl('origin')` |
| `FugitiveShellCommand(args)` | Build a shell-executable git command string | `vim.fn.FugitiveShellCommand(...)` |
| `FugitiveDidChange()` | Trigger `FugitiveChanged` event and reload summary | `vim.fn.FugitiveDidChange()` |
| `FugitiveStatusline()` | Statusline-friendly branch/state string | `vim.fn.FugitiveStatusline()` |
| `FugitiveResult()` | Result of most recent `:Git` command | `vim.fn.FugitiveResult()` |

### Key Commands for Diff Operations

| Command | Purpose |
|---------|---------|
| `:Gdiffsplit [ref]` | Side-by-side diff of current file vs ref (default: index) |
| `:Gvdiffsplit [ref]` | Vertical diff split |
| `:Ghdiffsplit [ref]` | Horizontal diff split |
| `:Git diff --name-status <ref>` | List changed files with status (A/M/D/R) |
| `:Git diff --name-only <ref>` | List changed file paths only |
| `:Git diff --stat <ref>` | Summary with insertion/deletion counts |
| `:Git difftool [args]` | Load changes into quickfix, one entry per hunk |

### Autocommands
- `User FugitiveChanged` — fires when git state changes (staging, committing, etc.). Useful for refreshing the tree.

### Getting Changed Files Programmatically

```lua
-- Using FugitiveExecute (preferred — uses fugitive's git setup):
local result = vim.fn.FugitiveExecute({'diff', '--name-status', base_ref})
-- result.exit_status = 0
-- result.stdout = { "M\tsrc/file1.lua", "A\tsrc/new.lua", "D\told.lua", "" }

-- With merge-base (PR-style):
local merge_base = vim.fn.FugitiveExecute({'merge-base', 'HEAD', base_ref})
local base_sha = vim.trim(merge_base.stdout[1] or '')
local result = vim.fn.FugitiveExecute({'diff', '--name-status', base_sha})

-- With rename detection:
local result = vim.fn.FugitiveExecute({'diff', '--name-status', '-M', base_ref})
-- Produces: "R100\told/path.lua\tnew/path.lua"

-- List all branches:
local result = vim.fn.FugitiveExecute({'branch', '-a', '--sort=-committerdate', '--format=%(refname:short)'})
```

### Opening a Diff View for a Specific File

```lua
-- Option A: Use fugitive's Gdiffsplit (simplest)
vim.cmd('edit ' .. vim.fn.fnameescape(file_path))
vim.cmd('Gdiffsplit ' .. base_ref)

-- Option B: Manual control over window layout
local ref_url = vim.fn.FugitiveFind(base_ref .. ':' .. relative_path)
vim.cmd('edit ' .. vim.fn.fnameescape(file_path))
vim.cmd('leftabove vsplit ' .. vim.fn.fnameescape(ref_url))
vim.cmd('windo diffthis')
```

---

## 4. Existing Neovim Plugins — Landscape

### diffview.nvim ([sindrets/diffview.nvim](https://github.com/sindrets/diffview.nvim))
- **Closest existing solution** — file tree panel + diff view for any git revision
- Compares any two refs: `:DiffviewOpen main`, `:DiffviewOpen main..HEAD`
- File panel with tree or flat list view; smart directory collapsing
- Multiple layout options (2-way, 3-way, 4-way splits)
- Does NOT depend on fugitive — calls git directly
- **Key difference**: Tab-takeover interface, not a persistent sidebar. Designed for dedicated review sessions, not ambient awareness.

### codediff.nvim / vscode-diff.nvim
- VS Code-style diff rendering with two-tier highlighting
- Supports branch comparison: `:CodeDiff main`
- Side-by-side and inline layouts
- Focused on the diff rendering, not the file tree

### unified.nvim
- Inline unified diffs in buffers
- File tree explorer for changed files
- `:Unified <commit_ref>` to show diffs against a ref

### gitsigns.nvim
- Inline gutter signs for changed lines
- Single-file `diffthis` against a ref
- No tree view

### neogit
- Magit-style git workflow UI
- Status view with diff viewing
- Focused on staging/committing, not branch comparison tree browsing

### Gap in the Ecosystem

**No existing plugin provides a persistent, lightweight sidebar tree for branch comparison** that:
1. Lives alongside your normal editing workflow (not a tab takeover)
2. Shows hierarchical directory structure of changed files
3. Integrates with neo-tree's familiar UI
4. Auto-refreshes on file changes

diffview.nvim is the closest but is a "review session" tool, not an ambient sidebar.

---

## 5. Recommended Architecture

### Fugitive Decision: NOT NEEDED

After investigating neo-tree's internals, **vim-fugitive is not required**. Neo-tree already has:

- **`neo-tree.git.utils.git_job(args, callback)`** — async git command execution via `uv.spawn()` with stdout/stderr pipe handling and batched parsing
- **`neo-tree.git.init`** — worktree detection, caching, git status parsing
- **Built-in git event system** — `GIT_EVENT` fires on git state changes
- **Neovim built-in `vim.diff`** and diff mode (`diffthis`) — no fugitive needed for viewing diffs

For opening diffs, we use Neovim's native diff mode:
```lua
-- Open working tree file
vim.cmd('edit ' .. vim.fn.fnameescape(file_path))
-- Get the base version via git show into a scratch buffer
-- vim.cmd('leftabove vsplit') on a scratch buffer with content from:
--   git show <merge_base>:<relative_path>
-- Then vim.cmd('windo diffthis')
```

This approach has **zero external dependencies** beyond neo-tree itself (which already requires nui.nvim and plenary.nvim).

### Approach: Neo-tree Custom Source

Build as a neo-tree external source plugin. This gives us:
- Familiar tree UI that users already know
- Built-in window management, keymaps, icons, highlights
- Reuse neo-tree's existing async git infrastructure (`git_utils.git_job`)
- Can be opened alongside `filesystem` source in a split or toggled via `:Neotree git_compare`

### Plugin Structure
```
nvim-git-tree/
├── lua/
│   └── neo-tree/
│       └── sources/
│           └── git_compare/
│               ├── init.lua        -- source registration, navigate(), setup()
│               ├── commands.lua    -- keymap handlers (open_diff, open_file, change_base, refresh)
│               ├── components.lua  -- custom renderers (git status badges, etc.)
│               └── lib/
│                   ├── git.lua     -- async git operations via neo-tree's git_utils.git_job
│                   └── items.lua   -- parse git diff output → hierarchical tree items
├── plugin/
│   └── git_compare.lua             -- plugin entry point, user commands
├── README.md
└── LICENSE
```

### Dependencies
- `nvim-neo-tree/neo-tree.nvim` — tree UI framework + async git infrastructure
- `MunifTanjim/nui.nvim` — required by neo-tree (UI components)
- `nvim-lua/plenary.nvim` — required by neo-tree (utilities)
- No other dependencies.

### Core Data Flow
```
1. User runs :Neotree git_compare
2. init.lua:navigate() is called
3. lib/git.lua calls git_utils.git_job() with:
   a. git merge-base HEAD <base_ref>  →  get merge-base SHA
   b. git diff --name-status -M --no-ext-diff --ignore-submodules <merge_base_sha>
   c. git ls-files --others --exclude-standard  →  untracked files
   All three calls are async via uv.spawn()
4. lib/items.lua parses output → builds hierarchical tree:
   { id, name, type="file"|"directory", path, extra={status="M"|"A"|"D"|"R"|"?"}, children }
5. Items passed to neo-tree's renderer.show_nodes()
6. User clicks a file → commands.lua:open_diff():
   a. Opens the working tree file in a buffer
   b. Opens a scratch buffer with `git show <merge_base>:<path>`
   c. Runs `diffthis` on both windows
7. On BufWritePost / GIT_EVENT → async re-run of git diff → re-render tree
```

### Key Features to Implement
1. **Branch selector**: nui.nvim popup to pick base ref (branches sorted by `--sort=-committerdate`)
2. **Tree view**: Hierarchical directory display of changed files with status icons
3. **Compact folders**: Collapse single-child directories (like VS Code)
4. **Click to diff**: Open native Neovim diff split (scratch buffer with base version vs working tree)
5. **Auto-refresh**: On `BufWritePost` and neo-tree `GIT_EVENT`; all async
6. **Merge-base mode** (default): Use `git merge-base` for PR-style comparison
7. **Untracked files**: Include via `git ls-files --others --exclude-standard` (respects .gitignore)
8. **Ignore submodules**: Pass `--ignore-submodules` to git diff
9. **Status indicators**: M/A/D/R/? with appropriate highlights (green/red/yellow/blue)
10. **Badge counts**: Show number of changed files per directory node

### Async Strategy

All git operations use neo-tree's `git_utils.git_job()` which wraps `uv.spawn()`:
- Non-blocking — UI stays responsive during git calls
- Output collected via pipe `read_start()` in chunks
- Results parsed in batches via coroutines + `vim.defer_fn()` to avoid UI stutter on large repos
- Tree re-rendered via `vim.schedule()` after parsing completes

### Opening Diffs Without Fugitive

```lua
-- 1. Get base file content asynchronously
git_utils.git_job({'show', merge_base_sha .. ':' .. relative_path}, function(code, stdout)
  vim.schedule(function()
    -- 2. Open working tree file
    vim.cmd('edit ' .. vim.fn.fnameescape(worktree_root .. '/' .. relative_path))

    -- 3. Create a scratch buffer for the base version
    vim.cmd('leftabove vsplit')
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    local lines = vim.split(table.concat(stdout), '\n')
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].buftype = 'nofile'
    vim.bo[buf].bufhidden = 'wipe'
    vim.bo[buf].modifiable = false
    vim.bo[buf].filetype = vim.filetype.match({ filename = relative_path }) or ''
    vim.api.nvim_buf_set_name(buf, base_ref .. ':' .. relative_path)

    -- 4. Enable diff mode on both windows
    vim.cmd('windo diffthis')
  end)
end)
```

---

## 6. Decisions Log

| Question | Decision | Rationale |
|----------|----------|-----------|
| Fugitive dependency? | **No** — not needed | Neo-tree has `git_utils.git_job()` for async git; Neovim has native diff mode. Zero extra dependencies. |
| Diff mode default? | **Merge-base** | PR-style comparison is the expected UX when comparing against `main`. Matches VS Code Git Tree Compare. |
| Untracked files? | **Yes**, excluding .gitignore | `git ls-files --others --exclude-standard` gets untracked-but-not-ignored files. |
| Async? | **Yes**, everything | All git calls via `uv.spawn()` through neo-tree's infrastructure. Batch parsing via coroutines. |
| Submodules? | **Ignore** | Pass `--ignore-submodules` to `git diff`. |

### Additional Decisions

| Question | Decision | Rationale |
|----------|----------|-----------|
| Neo-tree version? | **Target latest v3.x** | OK to require recent features if they help. |
| Added/deleted in diff view? | **Match neo-tree git_status behavior** | Added files: show empty left pane (base) vs file content (right). Deleted files: show file content (left) vs empty right pane. Follows existing neo-tree UX patterns. |
| Renamed files in tree? | **New path + rename indicator** | Show the new/current path in the tree. Display an "R" status indicator. The old path can be shown in a tooltip or detail line if needed. |

---

## 7. Neo-tree Internals Reference (for implementation)

### How git_status source builds its tree

The built-in `git_status` source (`lua/neo-tree/sources/git_status/lib/items.lua`) follows this pattern:

1. Calls `git.status(state.path, ...)` which returns status lookup tables
2. Creates a root directory item via `file_items.create_item(context, state.path, "directory")`
3. Iterates status entries, calling `file_items.create_item(context, path)` for each changed file
4. `create_item` auto-creates parent directories via `set_parents()` — missing ancestor folders are recursively generated and cached in `context.folders`
5. Sets `item.extra = { git_status = status }` for rendering
6. Expands all folders by default via `state.default_expanded_nodes`
7. Calls `file_items.advanced_sort(root.children, state)` then `renderer.show_nodes({ root }, state)`

### Item structure (from `file-items.lua`)

```lua
-- Directory item:
{
  id = "/abs/path/to/dir",
  name = "dir",
  path = "/abs/path/to/dir",
  parent_path = "/abs/path/to",
  type = "directory",
  children = {},
  loaded = true,
}

-- File item:
{
  id = "/abs/path/to/file.lua",
  name = "file.lua",
  path = "/abs/path/to/file.lua",
  parent_path = "/abs/path/to",
  type = "file",
  base = "file",
  ext = "lua",
  extra = { git_status = "M" },  -- our custom data
}
```

### Key neo-tree modules to use

| Module | Purpose |
|--------|---------|
| `neo-tree.sources.common.file-items` | `create_context()`, `create_item()`, `advanced_sort()` — builds hierarchical tree |
| `neo-tree.ui.renderer` | `show_nodes(items, state)` — renders tree in the window |
| `neo-tree.sources.manager` | `refresh(source_name)`, `subscribe(source_name, event, handler)` — lifecycle |
| `neo-tree.events` | Event constants (`VIM_BUFFER_CHANGED`, `GIT_EVENT`, etc.) |
| `neo-tree.git.utils` | `git_job(args, callback)` — async git via `uv.spawn()` |
| `neo-tree.git` | `find_worktree_info(path)` — locate repo root and .git dir |
| `neo-tree.utils` | `wrap()`, misc helpers |
| `neo-tree.log` | Logging |

### Async git pattern (from neo-tree internals)

```lua
-- neo-tree uses uv.spawn() internally via git_utils.git_job:
local git_utils = require("neo-tree.git.utils")

git_utils.git_job(
  { "diff", "--name-status", "-M", "--ignore-submodules", merge_base_sha },
  function(exit_code, stdout_chunks, stderr_chunks)
    -- Called on completion (still in libuv callback context)
    -- Must use vim.schedule() to interact with Neovim APIs
    vim.schedule(function()
      local output = table.concat(stdout_chunks)
      -- parse and render...
    end)
  end
)
```

### Event subscriptions (from git_status source)

```lua
-- In setup():
manager.subscribe("git_compare", {
  event = events.VIM_BUFFER_CHANGED,  -- fires on BufWritePost
  handler = function(args)
    manager.refresh("git_compare")
  end,
})
manager.subscribe("git_compare", {
  event = events.GIT_EVENT,  -- fires on git state changes
  handler = function(args)
    manager.refresh("git_compare")
  end,
})
```
