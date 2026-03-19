local file_items = require("neo-tree.sources.common.file-items")
local renderer = require("neo-tree.ui.renderer")
local log = require("neo-tree.log")

local M = {}

---Compact single-child directories by merging names with "/".
---Mutates the tree in-place.
---@param children table[] List of child items to compact
local function compact_tree(children)
  for i, item in ipairs(children) do
    if item.type == "directory" and item.children then
      -- Recursively compact children first
      compact_tree(item.children)
      -- If this directory has exactly one child and it's also a directory, merge them
      while #item.children == 1 and item.children[1].type == "directory" do
        local child = item.children[1]
        item.name = item.name .. "/" .. child.name
        item.id = child.id
        item.path = child.path
        item.children = child.children
        item.loaded = child.loaded
      end
    end
  end
end

---Count the number of file descendants in a directory (recursively).
---Sets item.extra.change_count on each directory.
---@param item table Directory item
---@return number count
local function count_changes(item)
  if item.type ~= "directory" or not item.children then
    return item.type == "file" and 1 or 0
  end
  local count = 0
  for _, child in ipairs(item.children) do
    count = count + count_changes(child)
  end
  item.extra = item.extra or {}
  item.extra.change_count = count
  return count
end

---Build items from diff entries and render them in the tree.
---@param state table Neo-tree state
---@param worktree_root string Absolute path to worktree root
---@param diff_entries table[] Entries from git diff --name-status
---@param untracked_entries table[] Entries from git ls-files --others
---@param compact boolean|nil Whether to compact single-child directories
M.build_and_render = function(state, worktree_root, diff_entries, untracked_entries, compact)
  local context = file_items.create_context(state)

  -- Create root directory
  local root = file_items.create_item(context, worktree_root, "directory")
  if state.compare_mode == "working_tree" then
    root.name = "Working tree (uncommitted)"
  elseif state.compare_mode == "staged" then
    root.name = "Staged changes"
  else
    root.name = "Changes vs " .. (state.base_ref or "master")
  end
  root.loaded = true
  context.folders[root.path] = root

  -- Combine all entries
  local all_entries = {}
  for _, entry in ipairs(diff_entries) do
    table.insert(all_entries, entry)
  end
  for _, entry in ipairs(untracked_entries) do
    table.insert(all_entries, entry)
  end

  if state.list_mode then
    -- Flat mode: all files shown directly under root with relative path as name
    local flat_children = {}
    for _, entry in ipairs(all_entries) do
      local abs_path = worktree_root .. "/" .. entry.path
      table.insert(flat_children, {
        id = abs_path,
        name = abs_path:match("([^/]+)$") or entry.path,
        type = "file",
        path = abs_path,
        ext = abs_path:match("%.([^%.]+)$") or "",
        extra = {
          git_status = entry.status,
          old_path = entry.old_path,
        },
      })
    end
    table.sort(flat_children, function(a, b) return a.name < b.name end)
    root.children = flat_children
    root.extra = { change_count = #flat_children }
    state.default_expanded_nodes = { root.path }
    renderer.show_nodes({ root }, state)
    return
  end

  for _, entry in ipairs(all_entries) do
    local abs_path = worktree_root .. "/" .. entry.path
    local success, item = pcall(file_items.create_item, context, abs_path, "file")
    if success then
      item.extra = { git_status = entry.status }
      if entry.old_path then
        item.extra.old_path = entry.old_path
      end
    else
      log.error("git_compare: error creating item for " .. abs_path .. ": " .. tostring(item))
    end
  end

  -- Expand all folders by default
  state.default_expanded_nodes = {}
  for id, _ in pairs(context.folders) do
    table.insert(state.default_expanded_nodes, id)
  end

  file_items.advanced_sort(root.children, state)

  -- Compact single-child directories
  if compact then
    compact_tree(root.children)
  end

  -- Count changed files per directory
  count_changes(root)

  renderer.show_nodes({ root }, state)
end

return M
