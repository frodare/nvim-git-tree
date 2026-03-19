local manager = require("neo-tree.sources.manager")
local renderer = require("neo-tree.ui.renderer")
local git = require("neo-tree.sources.git_compare.lib.git")
local log = require("neo-tree.log")
local cc = require("neo-tree.sources.common.commands")

local M = {}

---Create a scratch buffer with the given lines and configure it for display.
---@param lines string[] Content lines
---@param name string Buffer name
---@param relative_path string Relative file path (for filetype detection)
---@return integer buf Buffer handle
local function create_scratch_buf(lines, name, relative_path)
  -- Strip trailing empty line that plenary.job adds from final newline
  while #lines > 0 and lines[#lines] == "" do
    table.remove(lines)
  end

  local buf = vim.api.nvim_create_buf(false, true)
  -- Set name first so filetype detection can use it
  pcall(vim.api.nvim_buf_set_name, buf, name)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].modifiable = false
  -- Detect filetype from the filename, triggering syntax/treesitter
  vim.filetype.match({ buf = buf, filename = relative_path })
  vim.api.nvim_buf_call(buf, function()
    vim.cmd("filetype detect")
  end)
  return buf
end

M.refresh = function(state)
  manager.refresh("git_compare")
end

M.open = function(state)
  local node = state.tree:get_node()
  if not node then return end

  -- Directories: expand if collapsed, collapse if expanded
  if node.type == "directory" then
    if node:has_children() then
      if node:is_expanded() then
        node:collapse()
      else
        node:expand()
      end
      renderer.redraw(state)
    end
    return
  end
  local path = node:get_id()
  local extra = node.extra or {}

  -- Deleted files don't exist on disk — open the base version as read-only
  if extra.git_status == "D" then
    local worktree_root = state.path
    local relative_path = path:sub(#worktree_root + 2)
    local ref = state.resolved_ref or state.base_ref or "master"
    git.get_base_file_content(worktree_root, ref, relative_path, function(lines)
      if not lines then
        log.warn("git_compare: could not get base content for deleted file")
        return
      end
      local buf = create_scratch_buf(lines, ref .. ":" .. relative_path, relative_path)
      vim.cmd("wincmd l")
      vim.api.nvim_set_current_buf(buf)
    end)
    return
  end

  vim.cmd("wincmd l")
  vim.cmd("edit " .. vim.fn.fnameescape(path))
end

---Check if a window handle is still valid.
local function win_valid(win)
  return win and vim.api.nvim_win_is_valid(win)
end

---Close diff mode in all windows and clean up tracked diff state.
local function cleanup_diff(state)
  -- Turn off diff in tracked windows
  for _, win in ipairs({ state._diff_base_win, state._diff_work_win }) do
    if win_valid(win) then
      vim.api.nvim_win_call(win, function() vim.cmd("diffoff") end)
    end
  end
  -- Wipe scratch buffers (base always; work only when it was a scratch buf in staged mode)
  for _, buf in ipairs({ state._diff_base_buf, state._diff_work_buf }) do
    if buf and vim.api.nvim_buf_is_valid(buf) then
      vim.api.nvim_buf_delete(buf, { force = true })
    end
  end
  state._diff_base_buf = nil
  state._diff_work_buf = nil
end

---Get or create the two diff windows (base on left, working on right).
---Returns base_win, work_win.
local function get_or_create_diff_wins(state)
  local base_win = state._diff_base_win
  local work_win = state._diff_work_win

  if win_valid(base_win) and win_valid(work_win) then
    return base_win, work_win
  end

  -- Move to the first non-neo-tree window
  vim.cmd("wincmd l")
  work_win = vim.api.nvim_get_current_win()

  -- Create the base split to the left of the working window
  vim.cmd("leftabove vsplit")
  base_win = vim.api.nvim_get_current_win()

  state._diff_base_win = base_win
  state._diff_work_win = work_win
  return base_win, work_win
end

M.open_diff = function(state)
  local node = state.tree:get_node()
  if not node or node.type ~= "file" then
    return
  end
  local path = node:get_id()
  local extra = node.extra or {}
  local worktree_root = state.path
  local relative_path = path:sub(#worktree_root + 2)
  local ref = state.resolved_ref or state.base_ref or "master"

  -- Added/Untracked: no base version, just open the file
  if extra.git_status == "A" or extra.git_status == "?" then
    cleanup_diff(state)
    -- Close base window if it exists, keep only working window
    if win_valid(state._diff_base_win) then
      vim.api.nvim_win_close(state._diff_base_win, true)
      state._diff_base_win = nil
    end
    if win_valid(state._diff_work_win) then
      vim.api.nvim_set_current_win(state._diff_work_win)
    else
      vim.cmd("wincmd l")
      state._diff_work_win = vim.api.nvim_get_current_win()
    end
    vim.cmd("edit " .. vim.fn.fnameescape(path))
    return
  end

  -- Deleted: no working tree version, show base in read-only buffer
  if extra.git_status == "D" then
    git.get_base_file_content(worktree_root, ref, relative_path, function(lines)
      if not lines then
        log.warn("git_compare: could not get base content for deleted file")
        return
      end
      cleanup_diff(state)
      if win_valid(state._diff_base_win) then
        vim.api.nvim_win_close(state._diff_base_win, true)
        state._diff_base_win = nil
      end
      if win_valid(state._diff_work_win) then
        vim.api.nvim_set_current_win(state._diff_work_win)
      else
        vim.cmd("wincmd l")
        state._diff_work_win = vim.api.nvim_get_current_win()
      end
      local buf = create_scratch_buf(lines, ref .. ":" .. relative_path .. " (deleted)", relative_path)
      vim.api.nvim_set_current_buf(buf)
    end)
    return
  end

  -- Modified/Renamed: two-pane diff
  local diff_relative_path = relative_path
  if extra.git_status == "R" and extra.old_path then
    diff_relative_path = extra.old_path
  end

  -- Staged mode: left=HEAD content, right=index content (both read-only scratch buffers)
  if state.compare_mode == "staged" then
    git.get_base_file_content(worktree_root, "HEAD", diff_relative_path, function(head_lines)
      if not head_lines then
        cleanup_diff(state)
        vim.cmd("wincmd l")
        vim.cmd("edit " .. vim.fn.fnameescape(path))
        return
      end
      git.get_index_file_content(worktree_root, relative_path, function(index_lines)
        if not index_lines then
          cleanup_diff(state)
          vim.cmd("wincmd l")
          vim.cmd("edit " .. vim.fn.fnameescape(path))
          return
        end

        cleanup_diff(state)
        local base_win, work_win = get_or_create_diff_wins(state)

        -- Index content in right window
        local work_buf = create_scratch_buf(index_lines, "index:" .. relative_path, relative_path)
        state._diff_work_buf = work_buf
        vim.api.nvim_set_current_win(work_win)
        vim.api.nvim_set_current_buf(work_buf)
        vim.cmd("diffthis")

        -- HEAD content in left window
        local base_buf = create_scratch_buf(head_lines, "HEAD:" .. diff_relative_path, diff_relative_path)
        state._diff_base_buf = base_buf
        vim.api.nvim_win_set_buf(base_win, base_buf)
        vim.api.nvim_set_current_win(base_win)
        vim.cmd("diffthis")

        vim.api.nvim_set_current_win(work_win)
      end)
    end)
    return
  end

  git.get_base_file_content(worktree_root, ref, diff_relative_path, function(lines)
    if not lines then
      -- Fallback: just open the file
      cleanup_diff(state)
      vim.cmd("wincmd l")
      vim.cmd("edit " .. vim.fn.fnameescape(path))
      return
    end

    -- Clean up previous diff scratch buffer
    cleanup_diff(state)

    -- Get or create the two diff windows
    local base_win, work_win = get_or_create_diff_wins(state)

    -- Load working tree file in the right window
    vim.api.nvim_set_current_win(work_win)
    vim.cmd("edit " .. vim.fn.fnameescape(path))
    vim.cmd("diffthis")

    -- Load base version in the left window
    local buf_name = ref:sub(1, 8) .. ":" .. relative_path
    local buf = create_scratch_buf(lines, buf_name, relative_path)
    state._diff_base_buf = buf
    vim.api.nvim_win_set_buf(base_win, buf)
    vim.api.nvim_set_current_win(base_win)
    vim.cmd("diffthis")

    -- Focus the working tree (right) pane
    vim.api.nvim_set_current_win(work_win)
  end)
end

---Collect all file node IDs from the tree in display order (depth-first).
---@param tree table NUI tree object
---@param node table NUI tree node
---@return string[] file_ids
local function collect_file_ids(tree, node)
  local ids = {}
  if node.type == "file" then
    table.insert(ids, node:get_id())
  end
  if node:has_children() then
    for _, child_id in ipairs(node:get_child_ids()) do
      local child = tree:get_node(child_id)
      if child then
        for _, id in ipairs(collect_file_ids(tree, child)) do
          table.insert(ids, id)
        end
      end
    end
  end
  return ids
end

---Navigate to the next or previous file in the git_compare tree and open its diff.
---@param state table Neo-tree state
---@param direction number 1 for next, -1 for previous
local function navigate_file(state, direction)
  if not state.tree then
    return
  end

  -- Get all file IDs in tree order
  local root = state.tree:get_nodes()[1]
  if not root then
    return
  end
  local file_ids = collect_file_ids(state.tree, root)
  if #file_ids == 0 then
    return
  end

  -- Find which file is currently selected or open in the editor
  local current_node = state.tree:get_node()
  local current_id = current_node and current_node:get_id()
  local current_idx = nil
  for i, id in ipairs(file_ids) do
    if id == current_id then
      current_idx = i
      break
    end
  end

  -- Compute target index
  local target_idx
  if current_idx then
    target_idx = current_idx + direction
  else
    target_idx = direction == 1 and 1 or #file_ids
  end

  -- Wrap around
  if target_idx < 1 then
    target_idx = #file_ids
  elseif target_idx > #file_ids then
    target_idx = 1
  end

  -- Focus the node in the tree and open its diff
  local target_id = file_ids[target_idx]
  renderer.focus_node(state, target_id)
  M.open_diff(state)
end

M.next_file = function(state)
  navigate_file(state, 1)
end

M.prev_file = function(state)
  navigate_file(state, -1)
end

M.change_base_ref = function(state)
  local worktree_root = state.path
  if not worktree_root then
    log.warn("git_compare: no worktree root")
    return
  end

  git.get_branches(worktree_root, function(branches)
    local current_label
    if state.compare_mode == "working_tree" then
      current_label = "[WORKING TREE]"
    elseif state.compare_mode == "staged" then
      current_label = "[STAGED ONLY]"
    else
      current_label = state.base_ref or "master"
    end

    -- Prepend special mode entries so they're always visible at the top
    local items = { "[WORKING TREE]", "[STAGED ONLY]" }
    for _, b in ipairs(branches) do
      table.insert(items, b)
    end

    vim.ui.select(items, {
      prompt = "Git Compare mode (current: " .. current_label .. "): ",
    }, function(choice)
      if not choice then
        return
      end
      if choice == "[WORKING TREE]" then
        state.compare_mode = "working_tree"
        state.resolved_ref = nil
      elseif choice == "[STAGED ONLY]" then
        state.compare_mode = "staged"
        state.resolved_ref = nil
      else
        state.compare_mode = "branch"
        state.base_ref = choice
        state.resolved_ref = nil
      end
      manager.navigate(state, state.path)
    end)
  end)
end

M.open_node = function(state)
  local node = state.tree:get_node()
  if not node then return end

  if node.type == "directory" then
    if node:has_children() and not node:is_expanded() then
      node:expand()
      renderer.redraw(state)
    end
  else
    M.open(state)
  end
end

M.close_node = function(state)
  local node = state.tree:get_node()
  if not node then return end

  if node:has_children() and node:is_expanded() then
    node:collapse()
    renderer.redraw(state)
    renderer.focus_node(state, node:get_id())
  elseif node:get_parent_id() then
    local parent = state.tree:get_node(node:get_parent_id())
    if parent and parent:has_children() and parent.type == "directory" then
      parent:collapse()
      renderer.redraw(state)
      renderer.focus_node(state, parent:get_id())
    end
  end
end

M.toggle_list_mode = function(state)
  state.list_mode = not state.list_mode
  manager.navigate(state, state.path)
end

M.set_working_tree_mode = function(state)
  state.compare_mode = "working_tree"
  state.resolved_ref = nil
  manager.navigate(state, state.path)
end

M.set_staged_mode = function(state)
  state.compare_mode = "staged"
  state.resolved_ref = nil
  manager.navigate(state, state.path)
end

cc._add_common_commands(M)

return M
