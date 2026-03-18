local common = require("neo-tree.sources.common.components")
local highlights = require("neo-tree.ui.highlights")

local M = {}

-- Re-export all common components as defaults
setmetatable(M, { __index = common })

-- Highlight groups for git statuses
local status_highlights = {
  M = "GitCompareModified",
  A = "GitCompareAdded",
  D = "GitCompareDeleted",
  R = "GitCompareRenamed",
  C = "GitCompareCopied",
  ["?"] = "GitCompareUntracked",
}

local status_symbols = {
  M = "M",
  A = "A",
  D = "D",
  R = "R",
  C = "C",
  ["?"] = "?",
}

---Render git status icon (M/A/D/R/?) with appropriate highlight.
M.git_status_icon = function(config, node, state)
  local extra = node.extra or {}
  local status = extra.git_status
  if not status then
    return {}
  end
  local symbol = status_symbols[status] or status
  local hl = status_highlights[status] or "Comment"
  return {
    text = " " .. symbol,
    highlight = hl,
  }
end

---Render change count badge for directories.
M.dir_change_count = function(config, node, state)
  local extra = node.extra or {}
  local count = extra.change_count
  if not count or count == 0 then
    return {}
  end
  return {
    text = " (" .. count .. ")",
    highlight = "Comment",
  }
end

---Define highlight groups with default links.
M.setup_highlights = function()
  -- Link to sensible defaults; users can override
  local links = {
    GitCompareModified = "DiffChanged",
    GitCompareAdded = "DiffAdd",
    GitCompareDeleted = "DiffDelete",
    GitCompareRenamed = "Type",
    GitCompareCopied = "Type",
    GitCompareUntracked = "Comment",
  }
  for group, link in pairs(links) do
    vim.api.nvim_set_hl(0, group, { link = link, default = true })
  end
end

return M
