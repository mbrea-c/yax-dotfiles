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

local refresh_timer = nil
local REFRESH_INTERVAL_MS = 2000

--- @return table
function M.get_state()
  return state
end

--- Toggle gitcheck mode. When enabling: re-uses previous revs if available,
--- otherwise defaults every discovered repo's base to HEAD.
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

--- Compute the changed file set for a repo (synchronous, used at enable time).
--- @param abs_root string
--- @param base_rev string
--- @return table<string, boolean>|nil set of changed absolute paths, or nil on error
local function scan_changed(abs_root, base_rev)
  local files = vim.fn.systemlist({ "git", "-C", abs_root, "diff", "--name-only", base_rev })
  if vim.v.shell_error ~= 0 then
    return nil
  end

  local set = {}
  for _, f in ipairs(files) do
    set[abs_root .. "/" .. f] = true
  end

  local untracked = vim.fn.systemlist({
    "git", "-C", abs_root, "ls-files", "--others", "--exclude-standard",
  })
  if vim.v.shell_error == 0 then
    for _, f in ipairs(untracked) do
      set[abs_root .. "/" .. f] = true
    end
  end

  return set
end

--- Compute the changed file set for a repo (async, for background refresh).
--- @param abs_root string
--- @param base_rev string
--- @param callback fun(set: table<string, boolean>|nil)
local function scan_changed_async(abs_root, base_rev, callback)
  vim.system(
    { "git", "-C", abs_root, "diff", "--name-only", base_rev },
    { text = true },
    function(diff_result)
      if diff_result.code ~= 0 then
        vim.schedule(function() callback(nil) end)
        return
      end

      vim.system(
        { "git", "-C", abs_root, "ls-files", "--others", "--exclude-standard" },
        { text = true, cwd = abs_root },
        function(ls_result)
          local set = {}
          for f in diff_result.stdout:gmatch("[^\n]+") do
            set[abs_root .. "/" .. f] = true
          end
          if ls_result.code == 0 then
            for f in ls_result.stdout:gmatch("[^\n]+") do
              set[abs_root .. "/" .. f] = true
            end
          end
          vim.schedule(function() callback(set) end)
        end
      )
    end
  )
end

--- Check if two sets have the same keys.
--- @return boolean
local function sets_equal(a, b)
  if a == b then return true end
  if not a or not b then return false end
  for k in pairs(a) do
    if not b[k] then return false end
  end
  for k in pairs(b) do
    if not a[k] then return false end
  end
  return true
end

local refresh_in_flight = false

local function start_refresh_timer()
  if refresh_timer then return end

  refresh_timer = vim.uv.new_timer()
  refresh_timer:start(REFRESH_INTERVAL_MS, REFRESH_INTERVAL_MS, vim.schedule_wrap(function()
    if not state.active or refresh_in_flight then return end

    local repos_list = {}
    for abs_root, base_rev in pairs(state.repos) do
      repos_list[#repos_list + 1] = { root = abs_root, rev = base_rev }
    end

    local pending = #repos_list
    if pending == 0 then return end
    refresh_in_flight = true
    local changed = false

    for _, repo in ipairs(repos_list) do
      scan_changed_async(repo.root, repo.rev, function(new_set)
        if new_set and not sets_equal(new_set, state.changed[repo.root]) then
          state.changed[repo.root] = new_set
          changed = true
        end

        pending = pending - 1
        if pending == 0 then
          refresh_in_flight = false
          if changed and state.active then
            filter.reload_tree()
          end
        end
      end)
    end
  end))
end

local function stop_refresh_timer()
  if refresh_timer then
    refresh_timer:stop()
    refresh_timer:close()
    refresh_timer = nil
  end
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

    local set = scan_changed(abs_root, base_rev)
    if not set then
      vim.notify(
        ("[gitcheck] failed to diff against '%s' in %s"):format(base_rev, rel_path),
        vim.log.levels.WARN
      )
      state.repos[abs_root] = nil
    else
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
  start_refresh_timer()
end

--- Disable gitcheck mode.
function M.disable()
  stop_refresh_timer()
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
