local M = {}

local installed = false

--- Determine whether a path should be hidden.
--- Returns true to HIDE the path.
--- @param state table module state
--- @param path string absolute path
--- @return boolean
function M.should_hide(state, path)
  if not state.active then
    return false
  end

  local matched_repo = nil
  for repo_root, _ in pairs(state.repos) do
    if path == repo_root or path:find(repo_root .. "/", 1, true) == 1 then
      matched_repo = repo_root
      break
    end
  end

  -- Files outside any tracked repo are hidden during gitcheck
  if not matched_repo then
    return true
  end

  local changed_set = state.changed[matched_repo]
  if not changed_set then
    return false
  end

  -- If this exact path is changed, show it
  if changed_set[path] then
    return false
  end

  -- If this is a directory, show it if any changed file is beneath it
  local dir_prefix = path .. "/"
  for changed_path, _ in pairs(changed_set) do
    if changed_path:find(dir_prefix, 1, true) == 1 then
      return false
    end
  end

  -- Hide: file is in a tracked repo but not changed
  return true
end

--- Install the custom filter into nvim-tree's explorer.
--- Opens the tree if needed to ensure the explorer exists.
--- @param state table module state
function M.install(state)
  local ok, api = pcall(require, "nvim-tree.api")
  if ok then
    -- Ensure tree is open so the explorer instance exists
    local core = require("nvim-tree.core")
    if not core.get_explorer() then
      api.tree.open()
    end
  end
  M.patch_explorer(state)
  M.reload_tree()
end

--- Remove the custom filter from nvim-tree.
function M.uninstall()
  local ok, core = pcall(require, "nvim-tree.core")
  if ok then
    local explorer = core.get_explorer()
    if explorer and explorer.filters then
      explorer.filters.custom_function = nil
    end
  end
  installed = false
  M.reload_tree()
end

--- Setup: subscribe to tree open events so the patch survives tree re-creation.
--- @param state table module state
function M.setup(state)
  local ok, api = pcall(require, "nvim-tree.api")
  if not ok then return end

  api.events.subscribe(api.events.Event.TreeOpen, function()
    if state.active then
      M.patch_explorer(state)
    end
  end)
end

--- @param state table module state
function M.patch_explorer(state)
  local ok, core = pcall(require, "nvim-tree.core")
  if not ok then return end

  local explorer = core.get_explorer()
  if not explorer or not explorer.filters then return end

  explorer.filters.custom_function = function(path)
    return M.should_hide(state, path)
  end
  installed = true
end

function M.reload_tree()
  local ok, core = pcall(require, "nvim-tree.core")
  if not ok then return end
  local explorer = core.get_explorer()
  if explorer then
    explorer:reload_explorer()
  end
end

return M
