if vim.g.loaded_neo_tree_git_compare then
  return
end
vim.g.loaded_neo_tree_git_compare = true

vim.api.nvim_create_user_command("GitCompare", function(opts)
  local base_ref = opts.args ~= "" and opts.args or nil
  local cmd = "Neotree git_compare"
  if base_ref then
    -- Set the base_ref on the state before opening
    vim.cmd(cmd)
    vim.schedule(function()
      local manager = require("neo-tree.sources.manager")
      local renderer = require("neo-tree.ui.renderer")
      local state = manager.get_state("git_compare")
      if state then
        state.compare_mode = "branch"
        state.base_ref = base_ref
        state.resolved_ref = nil
        manager.navigate(state, state.path)
      end
    end)
  else
    vim.cmd(cmd)
  end
end, {
  nargs = "?",
  desc = "Open Git Compare tree (optional: base ref)",
  complete = function()
    -- Complete with branch names
    local ok, result = pcall(vim.fn.systemlist, { "git", "branch", "-a", "--sort=-committerdate", "--format=%(refname:short)" })
    if ok then
      return result
    end
    return {}
  end,
})

vim.api.nvim_create_user_command("GitCompareBase", function(opts)
  local base_ref = opts.args
  if base_ref == "" then
    vim.notify("Usage: :GitCompareBase <ref>", vim.log.levels.WARN)
    return
  end
  local manager = require("neo-tree.sources.manager")
  local renderer = require("neo-tree.ui.renderer")
  local state = manager.get_state("git_compare")
  if state then
    state.compare_mode = "branch"
    state.base_ref = base_ref
    state.resolved_ref = nil
    if renderer.window_exists(state) then
      manager.navigate(state, state.path)
    end
  end
end, {
  nargs = 1,
  desc = "Change Git Compare base ref",
  complete = function()
    local ok, result = pcall(vim.fn.systemlist, { "git", "branch", "-a", "--sort=-committerdate", "--format=%(refname:short)" })
    if ok then
      return result
    end
    return {}
  end,
})
