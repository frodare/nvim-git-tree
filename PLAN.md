# nvim-git-tree Implementation Plan

Neo-tree custom source plugin that shows files changed between the working tree and a chosen base branch in a persistent sidebar tree.

---

## Phase 1: Skeleton & Registration

**Goal**: Minimal neo-tree source that opens via `:Neotree git_compare` and renders a static placeholder.

### Files to create:

```
lua/neo-tree/sources/git_compare/init.lua
lua/neo-tree/sources/git_compare/commands.lua
lua/neo-tree/sources/git_compare/components.lua
lua/neo-tree/sources/git_compare/lib/git.lua
lua/neo-tree/sources/git_compare/lib/items.lua
plugin/git_compare.lua
```

### Tasks:

1. **`plugin/git_compare.lua`** — Plugin entry point
   - Guard against double-load
   - No-op for now; will add user commands later

2. **`init.lua`** — Source module
   - Export `name = "git_compare"`
   - Export `default_config` with sensible defaults:
     - `base_ref = "main"` (default base branch)
     - `diff_mode = "merge_base"` (vs `"direct"`)
     - `auto_refresh = true`
     - `find_renames = true`
     - `include_untracked = true`
     - `compact_folders = true`
     - `window.position = "left"`
     - `window.width = 40`
   - Export `setup(config, global_config)` — store config, no subscriptions yet
   - Export `navigate(state, path)` — call `renderer.show_nodes()` with a single placeholder root node

3. **`commands.lua`** — Empty command table with default keymap stubs
   - `refresh`, `open`, `open_diff`, `change_base_ref` — all no-ops initially

4. **`components.lua`** — Empty, return default neo-tree components

5. **`lib/git.lua`** — Empty module, exports placeholder functions

6. **`lib/items.lua`** — Empty module, exports placeholder functions

### Validation:
- Install plugin locally, add `"git_compare"` to neo-tree sources config
- `:Neotree git_compare` opens a sidebar with a placeholder node

---

## Phase 2: Git Diff Data

**Goal**: Fetch changed files asynchronously and display them as a flat list.

### Tasks:

1. **`lib/git.lua`** — Implement async git operations
   - `get_merge_base(state_path, base_ref, callback)` — runs `git merge-base HEAD <base_ref>` via neo-tree's `git.utils` or `vim.system()` / `vim.uv.spawn()`; returns SHA
   - `get_diff_files(state_path, merge_base_sha, find_renames, callback)` — runs `git diff --name-status -M --no-ext-diff --ignore-submodules <sha>`; parses output into `{ {status="M", path="src/foo.lua"}, ... }`
   - `get_untracked_files(state_path, callback)` — runs `git ls-files --others --exclude-standard`; returns list of paths
   - `get_base_file_content(state_path, ref, relative_path, callback)` — runs `git show <ref>:<path>`; returns lines
   - Internal: investigate neo-tree's `git.utils.git_job` signature at runtime; fall back to `vim.system()` if the API doesn't match expectations

2. **`lib/items.lua`** — Flat list builder (stepping stone)
   - `build_flat_items(worktree_root, diff_entries, untracked_entries)` — returns list of file items with `extra.git_status`

3. **`init.lua`** — Wire up `navigate()`
   - Call `git.get_merge_base()` → `git.get_diff_files()` + `git.get_untracked_files()` (parallel)
   - Combine results, build items via `items.build_flat_items()`
   - Store `state.merge_base_sha` and `state.base_ref` for later use
   - Call `renderer.show_nodes()`

### Validation:
- `:Neotree git_compare` shows a flat list of changed files with status letters
- Changing files and re-running shows updated list

---

## Phase 3: Hierarchical Tree

**Goal**: Display files in a directory tree structure, matching neo-tree's standard look.

### Tasks:

1. **`lib/items.lua`** — Replace flat builder with tree builder
   - `build_tree(worktree_root, diff_entries, untracked_entries)` — returns hierarchical items
   - Use `neo-tree.sources.common.file-items.create_item()` and `create_context()` to build proper items with auto-generated parent directories
   - Set `item.extra.git_status` on each file node
   - Expand all directories by default via `state.default_expanded_nodes`
   - Sort via `file_items.advanced_sort()`

2. **Compact folders** — Post-process tree to collapse single-child directories
   - `compact_tree(root)` — recursively merge single-child dir nodes: combine names with `/` separator, hoist the child's children

3. **`init.lua`** — Switch to `items.build_tree()`, pass `compact_folders` config

### Validation:
- Tree displays hierarchical structure matching repo layout
- Single-child directories are collapsed (e.g., `src/utils/` as one node)
- Only changed files/dirs appear

---

## Phase 4: File Actions (Open & Diff)

**Goal**: Clicking a file opens it; a keymap opens a diff view against the base ref.

### Tasks:

1. **`commands.lua`** — Implement file actions
   - `open(state)` — get node under cursor; if file, open in editor (reuse neo-tree's standard `open` behavior via `require("neo-tree.sources.common.commands").open`)
   - `open_diff(state)` — get node under cursor; if file:
     - For Modified/Renamed: open working file, vsplit scratch buffer with base version via `git.get_base_file_content()`, run `windo diffthis`
     - For Added/Untracked: open working file only (no base version exists)
     - For Deleted: open scratch buffer with base version only
   - Set scratch buffer properties: `buftype=nofile`, `bufhidden=wipe`, `modifiable=false`, appropriate filetype, name as `<base_ref>:<path>`

2. **`init.lua`** — Wire default keymaps in `default_config`
   - `<cr>` → `open_diff` (default click opens diff, matching VS Code behavior)
   - `o` → `open` (open file without diff)
   - `R` → `refresh`
   - `b` → `change_base_ref`

### Validation:
- Press `<cr>` on a modified file → two-pane diff view opens
- Press `o` → file opens normally
- Added files show content only; deleted files show base content only

---

## Phase 5: Branch Selector

**Goal**: Interactive picker to change the base ref.

### Tasks:

1. **`lib/git.lua`** — Add branch listing
   - `get_branches(state_path, callback)` — runs `git branch -a --sort=-committerdate --format=%(refname:short)`; returns list

2. **`commands.lua`** — Implement `change_base_ref(state)`
   - Use `vim.ui.select()` with the branch list (leverages user's installed picker — telescope, fzf-lua, etc.)
   - On selection: update `state.base_ref`, call `navigate()` to refresh tree
   - Show current base ref in the selection prompt

3. **`init.lua`** — Display current base ref in the tree root node name (e.g., "Changes vs main")

### Validation:
- Press `b` → picker appears with branches sorted by recent commit date
- Selecting a branch refreshes the tree with new diff

---

## Phase 6: Auto-Refresh & Events

**Goal**: Tree auto-updates on file save and git state changes.

### Tasks:

1. **`init.lua` `setup()`** — Subscribe to events via `manager.subscribe()`:
   - `events.VIM_BUFFER_CHANGED` → `manager.refresh("git_compare")`
   - `events.GIT_EVENT` → `manager.refresh("git_compare")`
   - Only subscribe if `config.auto_refresh` is true

2. **`init.lua`** — Implement `refresh()` / ensure `navigate()` is re-entrant
   - Debounce rapid refreshes (e.g., 300ms) to avoid hammering git on burst saves
   - If a git operation is already in flight, skip or queue

### Validation:
- Edit and save a tracked file → tree updates automatically
- Stage/commit via any tool → tree updates

---

## Phase 7: Components & Polish

**Goal**: Status icons, highlights, badge counts, and visual polish.

### Tasks:

1. **`components.lua`** — Custom renderers
   - `git_status_icon` component: render M/A/D/R/? with highlight groups
     - Modified → yellow
     - Added → green
     - Deleted → red
     - Renamed → blue
     - Untracked → grey
   - `dir_change_count` component: show count of changed files per directory

2. **`init.lua` `default_config`** — Set up renderers in default config
   - Directory renderer: indent, icon, name, dir_change_count
   - File renderer: indent, icon, name, git_status_icon

3. **Highlight groups** — Define highlight groups with sensible defaults linking to existing git highlight groups where possible

### Validation:
- Files show colored status indicators
- Directories show count badges
- Visual consistency with neo-tree's built-in sources

---

## Phase 8: Plugin Entry Point & User Commands

**Goal**: Convenience commands and documentation.

### Tasks:

1. **`plugin/git_compare.lua`** — Register user commands
   - `:GitCompare [base_ref]` — shortcut for `:Neotree git_compare` with optional base ref override
   - `:GitCompareBase <ref>` — change base ref without opening (if already open, refresh)

2. **README.md** — Installation, configuration, keymaps, screenshots

### Validation:
- `:GitCompare main` opens the tree comparing against main
- `:GitCompareBase develop` switches base ref

---

## Implementation Order & Dependencies

```
Phase 1 (skeleton)
  └─→ Phase 2 (git data)
        └─→ Phase 3 (tree structure)
              ├─→ Phase 4 (file actions)
              │     └─→ Phase 5 (branch selector)
              └─→ Phase 6 (auto-refresh)
                    └─→ Phase 7 (components)
                          └─→ Phase 8 (commands & docs)
```

Phases 4-5 and 6 can be developed in parallel after Phase 3.

---

## Key Technical Risks

| Risk | Mitigation |
|------|------------|
| `git_utils.git_job` API mismatch | Inspect at runtime in Phase 2; fall back to `vim.system()` (Neovim 0.10+) or raw `vim.uv.spawn()` |
| `file-items.create_item` internal API changes | Pin to neo-tree v3.x; build items manually if API breaks |
| Large repos (10k+ changed files) | Debounce refreshes; batch `show_nodes` calls; consider truncation with "show more" node |
| Diff view for binary files | Detect binary via git attributes or content sniffing; show "binary file" message instead of diff |
