local utils = require("neo-tree.utils")
local renderer = require("neo-tree.ui.renderer")
local manager = require("neo-tree.sources.manager")
local events = require("neo-tree.events")
local git_utils = require("neo-tree.git.utils")
local git = require("neo-tree.sources.git_compare.lib.git")
local items = require("neo-tree.sources.git_compare.lib.items")
local components = require("neo-tree.sources.git_compare.components")
local log = require("neo-tree.log")

local M = {
  name = "git_compare",
  display_name = " 󰜘 Git Compare ",
}

M.default_config = {
  base_ref = "master",
  compare_mode = "branch", -- "branch", "working_tree", or "staged"
  diff_mode = "merge_base", -- "merge_base" or "direct"
  list_mode = false, -- false = tree view, true = flat list
  auto_refresh = true,
  find_renames = true,
  include_untracked = true,
  compact_folders = true,
  renderers = {
    directory = {
      { "indent" },
      { "icon" },
      { "name" },
      { "dir_change_count" },
    },
    file = {
      { "indent" },
      { "icon" },
      { "name" },
      { "git_status_icon" },
    },
  },
  window = {
    position = "left",
    width = 40,
    mappings = {
      ["<cr>"] = "open_diff",
      ["o"] = "open",
      ["R"] = "refresh",
      ["b"] = "change_base_ref",
      ["w"] = "set_working_tree_mode",
      ["h"] = "close_node",
      ["l"] = "open_node",
      ["L"] = "toggle_list_mode",
      ["]g"] = "next_file",
      ["[g"] = "prev_file",
      ["ga"] = "git_add_file",
      ["gA"] = "git_add_all",
      ["gu"] = "git_unstage_file",
      ["gU"] = "git_undo_last_commit",
      ["gr"] = "git_revert_file",
      ["gc"] = "git_commit",
      ["gp"] = "git_push",
      ["gg"] = "git_commit_and_push",
    },
  },
}

-- Debounce timer for auto-refresh
local refresh_timer = nil
local DEBOUNCE_MS = 300

local function debounced_refresh()
  if refresh_timer then
    refresh_timer:stop()
  end
  refresh_timer = vim.uv.new_timer()
  refresh_timer:start(DEBOUNCE_MS, 0, vim.schedule_wrap(function()
    refresh_timer:close()
    refresh_timer = nil
    manager.refresh("git_compare")
  end))
end

M.refresh = function()
  manager.refresh(M.name)
end

---@param config table Source-specific config from neo-tree setup
---@param global_config table Full neo-tree config
M.setup = function(config, global_config)
  components.setup_highlights()

  local auto_refresh = config.auto_refresh
  if auto_refresh == nil then
    auto_refresh = M.default_config.auto_refresh
  end

  if auto_refresh then
    manager.subscribe(M.name, {
      event = events.VIM_BUFFER_CHANGED,
      handler = function(args)
        if utils.is_real_file(args.afile) then
          debounced_refresh()
        end
      end,
    })

    manager.subscribe(M.name, {
      event = events.GIT_EVENT,
      handler = debounced_refresh,
    })
  end
end

---Show an error/message node in the tree.
local function show_message(state, message)
  renderer.show_nodes({
    {
      id = "git_compare_root",
      name = message,
      type = "directory",
      children = {},
      loaded = true,
    },
  }, state)
end

---@param state table Neo-tree state for this source
---@param path string|nil Path to navigate to
M.navigate = function(state, path, path_to_reveal, callback)
  if state.loading then
    return
  end
  state.loading = true
  state.dirty = false

  -- Resolve config values into state
  local config = require("neo-tree").config.git_compare or {}
  state.base_ref = state.base_ref or config.base_ref or M.default_config.base_ref
  state.compare_mode = state.compare_mode or config.compare_mode or M.default_config.compare_mode
  if state.list_mode == nil then
    state.list_mode = config.list_mode ~= nil and config.list_mode or M.default_config.list_mode
  end
  local diff_mode = config.diff_mode or M.default_config.diff_mode
  local find_renames = config.find_renames ~= false
  local include_untracked = config.include_untracked ~= false
  local compact_folders = config.compact_folders ~= false

  -- Find the git worktree root
  local worktree_root = git_utils.get_repository_root(path or state.path or vim.fn.getcwd())
  if not worktree_root then
    log.warn("git_compare: not a git repository")
    state.loading = false
    show_message(state, "Not a git repository")
    return
  end

  state.path = worktree_root

  ---Collect diff and untracked results, then build items when both are ready.
  local diff_entries = nil
  local untracked_entries = nil

  local function try_render()
    if diff_entries == nil or untracked_entries == nil then
      return
    end
    items.build_and_render(state, worktree_root, diff_entries, untracked_entries, compact_folders)
    state.loading = false
    if type(callback) == "function" then
      vim.schedule(callback)
    end
  end

  local staged = state.compare_mode == "staged"

  ---Callback after getting the ref to diff against.
  local function on_ref_resolved(ref)
    if not ref then
      log.warn("git_compare: could not resolve ref for '" .. state.base_ref .. "'")
      state.loading = false
      show_message(state, "Could not resolve " .. state.base_ref)
      return
    end

    state.resolved_ref = ref

    -- Launch diff and untracked queries in parallel
    git.get_diff_files(worktree_root, ref, find_renames, staged, function(entries)
      diff_entries = entries
      try_render()
    end)

    -- Staged mode: untracked files are not staged, skip them
    if include_untracked and not staged then
      git.get_untracked_files(worktree_root, function(entries)
        untracked_entries = entries
        try_render()
      end)
    else
      untracked_entries = {}
      try_render()
    end
  end

  -- Resolve the ref to diff against
  if state.compare_mode == "working_tree" or staged then
    -- Bypass merge-base: diff directly against HEAD
    on_ref_resolved("HEAD")
  elseif diff_mode == "merge_base" then
    git.get_merge_base(worktree_root, state.base_ref, on_ref_resolved)
  else
    on_ref_resolved(state.base_ref)
  end
end

return M
