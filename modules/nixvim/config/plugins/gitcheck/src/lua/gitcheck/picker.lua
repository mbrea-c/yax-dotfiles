local M = {}

--- Find git repos under cwd recursively.
--- @param max_depth? number maximum directory depth to search (default 3)
--- @return string[] list of relative paths to repo roots
local function find_repos(max_depth)
  max_depth = max_depth or 3
  local cwd = vim.uv.cwd() or vim.fn.getcwd()
  local repos = {}

  local function scan(dir, rel, depth)
    if depth > max_depth then return end

    if vim.fn.isdirectory(dir .. "/.git") == 1 then
      repos[#repos + 1] = rel
      -- Don't descend into repos looking for nested repos
      return
    end

    local handle = vim.uv.fs_scandir(dir)
    if not handle then return end

    while true do
      local name, type = vim.uv.fs_scandir_next(handle)
      if not name then break end
      if type == "directory" and name ~= ".git" then
        local child_rel = rel == "." and name or (rel .. "/" .. name)
        scan(dir .. "/" .. name, child_rel, depth + 1)
      end
    end
  end

  scan(cwd, ".", 0)
  return repos
end

--- Get recent refs for a repo (branches + tags, most recent first).
--- @param repo_path string absolute path
--- @return string[]
local function get_refs(repo_path)
  local refs = {}

  -- Recent branches by committerdate
  local branches = vim.fn.systemlist({
    "git", "-C", repo_path,
    "branch", "--sort=-committerdate", "--format=%(refname:short)",
  })
  if vim.v.shell_error == 0 then
    for _, b in ipairs(branches) do
      refs[#refs + 1] = b
    end
  end

  -- Tags
  local tags = vim.fn.systemlist({
    "git", "-C", repo_path,
    "tag", "--sort=-creatordate",
  })
  if vim.v.shell_error == 0 then
    for _, t in ipairs(tags) do
      refs[#refs + 1] = t
    end
  end

  return refs
end

--- Open the interactive per-repo rev picker.
--- @param on_done fun(repos: table<string, string>|nil)
function M.open(on_done)
  local cwd = vim.uv.cwd() or vim.fn.getcwd()
  local repos = find_repos()

  if #repos == 0 then
    vim.notify("[gitcheck] no git repos found under cwd", vim.log.levels.WARN)
    on_done(nil)
    return
  end

  local result = {}
  local idx = 0

  local function pick_next()
    idx = idx + 1
    if idx > #repos then
      on_done(result)
      return
    end

    local rel_path = repos[idx]
    local abs_path = vim.fn.fnamemodify(cwd .. "/" .. rel_path, ":p"):gsub("/$", "")
    local refs = get_refs(abs_path)

    vim.ui.select(refs, {
      prompt = ("[gitcheck] base rev for '%s' (ESC to skip):"):format(rel_path),
    }, function(choice)
      if choice then
        result[rel_path] = choice
      end
      pick_next()
    end)
  end

  pick_next()
end

return M
