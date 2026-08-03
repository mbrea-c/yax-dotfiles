local M = {}

--- Absolute path of the repo whose refs the completion callback searches.
--- Set right before opening the manual-entry input.
local complete_repo = nil

--- Find git repos under cwd recursively.
--- @param max_depth? number maximum directory depth to search (default 3)
--- @return string[] list of relative paths to repo roots
function M.find_repos(max_depth)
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

--- Get recent refs for a repo (branches, tags, recent commits).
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

  -- Recent commits (short hash + oneline)
  local commits = vim.fn.systemlist({
    "git", "-C", repo_path,
    "log", "--oneline", "-20",
  })
  if vim.v.shell_error == 0 then
    for _, c in ipairs(commits) do
      refs[#refs + 1] = c
    end
  end

  return refs
end

--- Completion callback for the manual rev input. Searches the current
--- complete_repo by ref prefix, commit message, and author. Called from a
--- VimL wrapper (see below) via getcompletion(base, "customlist,...").
--- @param arglead string
--- @return string[]
function M._complete(arglead)
  local repo = complete_repo
  if not repo then return {} end

  local out = {}
  local seen = {}
  local function add(items)
    for _, m in ipairs(items) do
      if m ~= "" and not seen[m] then
        seen[m] = true
        out[#out + 1] = m
      end
    end
  end

  if arglead == "" then
    add(get_refs(repo))
    return out
  end

  -- Branches/tags matching prefix
  local refs = vim.fn.systemlist({
    "git", "-C", repo,
    "for-each-ref", "--format=%(refname:short)",
    "--sort=-creatordate",
    "refs/heads/" .. arglead .. "*",
    "refs/tags/" .. arglead .. "*",
  })
  if vim.v.shell_error == 0 then add(refs) end

  -- Commits matching message
  local by_msg = vim.fn.systemlist({
    "git", "-C", repo, "log", "--all", "-30",
    "--format=%h %an %s", "--grep=" .. arglead,
  })
  if vim.v.shell_error == 0 then add(by_msg) end

  -- Commits matching author
  local by_author = vim.fn.systemlist({
    "git", "-C", repo, "log", "--all", "-30",
    "--format=%h %an %s", "--author=" .. arglead,
  })
  if vim.v.shell_error == 0 then add(by_author) end

  return out
end

-- Register the VimL wrapper once. Assigning a Lua function to vim.fn[name]
-- does NOT create a getcompletion()-callable function (E117); a real VimL
-- function dispatching via v:lua is required.
vim.cmd([[
  function! GitcheckRevComplete(arglead, cmdline, pos) abort
    return v:lua.require'gitcheck.picker'._complete(a:arglead)
  endfunction
]])

--- Open the interactive per-repo rev picker.
--- @param on_done fun(repos: table<string, string>|nil)
function M.open(on_done)
  local cwd = vim.uv.cwd() or vim.fn.getcwd()
  local repos = M.find_repos()

  if #repos == 0 then
    vim.notify("[gitcheck] no git repos found under cwd", vim.log.levels.WARN)
    on_done(nil)
    return
  end

  local MANUAL_ENTRY = "» Enter rev manually..."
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
    table.insert(refs, 1, MANUAL_ENTRY)

    vim.ui.select(refs, {
      prompt = ("[gitcheck] base rev for '%s' (ESC to skip):"):format(rel_path),
    }, function(choice)
      if choice == MANUAL_ENTRY then
        -- Point the completion callback at this repo, then open input with
        -- getcompletion-driven completion (Snacks reads opts.completion).
        complete_repo = abs_path
        vim.ui.input({
          prompt = ("[gitcheck] rev for '%s': "):format(rel_path),
          completion = "customlist,GitcheckRevComplete",
        }, function(input)
          complete_repo = nil
          if input and input ~= "" then
            local rev = input:match("^(%S+)")
            result[rel_path] = rev
          end
          pick_next()
        end)
      elseif choice then
        -- Extract hash from "abc1234 commit message" oneline format
        local rev = choice:match("^(%S+)")
        result[rel_path] = rev
      end
      if choice ~= MANUAL_ENTRY then
        pick_next()
      end
    end)
  end

  pick_next()
end

return M
