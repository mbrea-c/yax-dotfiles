local filter = require("gitcheck.filter")
local signs = require("gitcheck.signs")
local status = require("gitcheck.status")
local picker = require("gitcheck.picker")

local M = {}

local state = {
  active = false,
  --- @type table<string, string> repo_root (absolute) -> base rev
  repos = {},
  --- @type table<string, table<string, boolean>> repo_root -> set of changed absolute paths
  changed = {},
  --- @type table<string, string|nil> repo_root -> tag name or nil
  tags = {},
}

--- @type table<string, string>|nil last repos arg passed to enable (relative paths -> revs)
local last_repos = nil

--- @return table
function M.get_state()
  return state
end

--- Toggle gitcheck mode. When enabling: re-uses previous revs if available,
--- otherwise defaults every discovered repo's base to HEAD (working-tree
--- changes against the current branch tip).
function M.toggle()
  if state.active then
    M.disable()
    return
  end

  if last_repos then
    M.enable(last_repos)
    return
  end

  local found = picker.find_repos()
  if #found == 0 then
    vim.notify("[gitcheck] no git repos found under cwd", vim.log.levels.WARN)
    return
  end

  local repos = {}
  for _, rel_path in ipairs(found) do
    repos[rel_path] = "HEAD"
  end
  M.enable(repos)
end

--- Enable gitcheck mode.
--- @param repos table<string, string> Relative paths to git repo roots -> base rev
function M.enable(repos)
  last_repos = repos
  local cwd = vim.uv.cwd() or vim.fn.getcwd()
  state.repos = {}
  state.changed = {}
  state.tags = {}

  for rel_path, base_rev in pairs(repos) do
    local abs_root = vim.fn.fnamemodify(cwd .. "/" .. rel_path, ":p"):gsub("/$", "")
    state.repos[abs_root] = base_rev

    local files = vim.fn.systemlist({ "git", "-C", abs_root, "diff", "--name-only", base_rev })
    if vim.v.shell_error ~= 0 then
      vim.notify(
        ("[gitcheck] failed to diff against '%s' in %s"):format(base_rev, rel_path),
        vim.log.levels.WARN
      )
      state.repos[abs_root] = nil
    else
      local set = {}
      for _, f in ipairs(files) do
        set[abs_root .. "/" .. f] = true
      end

      -- Include untracked files (new work in progress)
      local untracked = vim.fn.systemlist({
        "git", "-C", abs_root, "ls-files", "--others", "--exclude-standard",
      })
      if vim.v.shell_error == 0 then
        for _, f in ipairs(untracked) do
          set[abs_root .. "/" .. f] = true
        end
      end

      state.changed[abs_root] = set

      local tag_out = vim.fn.systemlist({ "git", "-C", abs_root, "tag", "--points-at", base_rev })
      if vim.v.shell_error == 0 and #tag_out > 0 then
        state.tags[abs_root] = tag_out[1]
      end
    end
  end

  state.active = next(state.repos) ~= nil
  if not state.active then
    vim.notify("[gitcheck] no valid repos to check against", vim.log.levels.WARN)
    return
  end

  filter.install(state)
  signs.apply(state)
end

--- Disable gitcheck mode.
function M.disable()
  state.active = false
  state.repos = {}
  state.changed = {}
  state.tags = {}

  filter.uninstall()
  signs.reset()
end

--- The nvim-tree custom filter function.
--- Can be passed to filters.custom in nvim-tree setup if preferred,
--- but setup() installs it automatically via monkey-patch.
function M.nvim_tree_filter(path)
  return filter.should_hide(state, path)
end

--- Statusline section string. Returns "" when inactive.
--- @return string
function M.statusline()
  return status.section(state)
end

--- Open the interactive rev picker.
function M.pick_revs()
  picker.open(function(repos)
    if repos and next(repos) then
      M.enable(repos)
    end
  end)
end

function M.setup()
  filter.setup(state)
end

return M
