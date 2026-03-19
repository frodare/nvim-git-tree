local Job = require("plenary.job")
local git_utils = require("neo-tree.git.utils")
local log = require("neo-tree.log")

local M = {}

---Parse git diff --name-status output into structured entries.
---@param lines string[]
---@return table[] entries {status: string, path: string, old_path: string|nil}
local function parse_diff_output(lines)
  local entries = {}
  for _, line in ipairs(lines) do
    if line ~= "" then
      -- Handle renames: "R100\told/path\tnew/path"
      local status, rest = line:match("^(%a)%d*\t(.+)$")
      if status and rest then
        if status == "R" or status == "C" then
          local old_path, new_path = rest:match("^(.+)\t(.+)$")
          if old_path and new_path then
            table.insert(entries, {
              status = status,
              path = git_utils.octal_to_utf8(new_path),
              old_path = git_utils.octal_to_utf8(old_path),
            })
          end
        else
          table.insert(entries, {
            status = status,
            path = git_utils.octal_to_utf8(rest),
          })
        end
      end
    end
  end
  return entries
end

---Get the merge-base SHA between HEAD and the given base ref.
---@param path string Worktree root path
---@param base_ref string Base branch/ref name
---@param callback fun(sha: string|nil)
M.get_merge_base = function(path, base_ref, callback)
  ---@diagnostic disable-next-line: missing-fields
  Job:new({
    command = "git",
    args = { "-C", path, "merge-base", "HEAD", base_ref },
    enabled_recording = true,
    on_exit = function(self, code, _)
      if code ~= 0 then
        log.warn("git_compare: merge-base failed for ref '" .. base_ref .. "':", self:stderr_result())
        vim.schedule(function() callback(nil) end)
        return
      end
      local sha = vim.trim(self:result()[1] or "")
      vim.schedule(function() callback(sha ~= "" and sha or nil) end)
    end,
  }):start()
end

---Get list of changed files between a ref and the working tree or index.
---@param path string Worktree root path
---@param ref string Ref SHA to diff against
---@param find_renames boolean Enable rename detection
---@param staged boolean If true, diff index against ref (--cached) instead of working tree
---@param callback fun(entries: table[])
M.get_diff_files = function(path, ref, find_renames, staged, callback)
  local args = { "-C", path, "diff", "--name-status", "--no-ext-diff", "--ignore-submodules" }
  if staged then
    table.insert(args, "--cached")
  end
  if find_renames then
    table.insert(args, "-M")
  end
  table.insert(args, ref)
  ---@diagnostic disable-next-line: missing-fields
  Job:new({
    command = "git",
    args = args,
    enabled_recording = true,
    on_exit = function(self, code, _)
      if code ~= 0 then
        log.warn("git_compare: diff failed:", self:stderr_result())
        vim.schedule(function() callback({}) end)
        return
      end
      local entries = parse_diff_output(self:result())
      vim.schedule(function() callback(entries) end)
    end,
  }):start()
end

---Get list of untracked files (excluding .gitignore'd).
---@param path string Worktree root path
---@param callback fun(entries: table[])
M.get_untracked_files = function(path, callback)
  ---@diagnostic disable-next-line: missing-fields
  Job:new({
    command = "git",
    args = { "-C", path, "ls-files", "--others", "--exclude-standard" },
    enabled_recording = true,
    on_exit = function(self, code, _)
      if code ~= 0 then
        log.warn("git_compare: ls-files failed:", self:stderr_result())
        vim.schedule(function() callback({}) end)
        return
      end
      local entries = {}
      for _, line in ipairs(self:result()) do
        if line ~= "" then
          table.insert(entries, {
            status = "?",
            path = git_utils.octal_to_utf8(line),
          })
        end
      end
      vim.schedule(function() callback(entries) end)
    end,
  }):start()
end

---Get the staged (index) content of a file.
---@param path string Worktree root path
---@param relative_path string File path relative to worktree root
---@param callback fun(lines: string[]|nil)
M.get_index_file_content = function(path, relative_path, callback)
  ---@diagnostic disable-next-line: missing-fields
  Job:new({
    command = "git",
    args = { "-C", path, "show", ":" .. relative_path },
    enabled_recording = true,
    on_exit = function(self, code, _)
      if code ~= 0 then
        log.trace("git_compare: git show failed for :" .. relative_path)
        vim.schedule(function() callback(nil) end)
        return
      end
      vim.schedule(function() callback(self:result()) end)
    end,
  }):start()
end

---Get the content of a file at a specific ref.
---@param path string Worktree root path
---@param ref string Git ref (SHA or branch)
---@param relative_path string File path relative to worktree root
---@param callback fun(lines: string[]|nil)
M.get_base_file_content = function(path, ref, relative_path, callback)
  ---@diagnostic disable-next-line: missing-fields
  Job:new({
    command = "git",
    args = { "-C", path, "show", ref .. ":" .. relative_path },
    enabled_recording = true,
    on_exit = function(self, code, _)
      if code ~= 0 then
        log.trace("git_compare: git show failed for " .. ref .. ":" .. relative_path)
        vim.schedule(function() callback(nil) end)
        return
      end
      vim.schedule(function() callback(self:result()) end)
    end,
  }):start()
end

---Get list of branches sorted by most recent commit date.
---@param path string Worktree root path
---@param callback fun(branches: string[])
M.get_branches = function(path, callback)
  ---@diagnostic disable-next-line: missing-fields
  Job:new({
    command = "git",
    args = { "-C", path, "branch", "-a", "--sort=-committerdate", "--format=%(refname:short)" },
    enabled_recording = true,
    on_exit = function(self, code, _)
      if code ~= 0 then
        log.warn("git_compare: branch listing failed:", self:stderr_result())
        vim.schedule(function() callback({}) end)
        return
      end
      local branches = {}
      for _, line in ipairs(self:result()) do
        if line ~= "" then
          table.insert(branches, line)
        end
      end
      vim.schedule(function() callback(branches) end)
    end,
  }):start()
end

return M
