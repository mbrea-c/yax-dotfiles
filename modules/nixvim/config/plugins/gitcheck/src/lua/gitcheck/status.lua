local M = {}

--- Return a statusline section string.
--- @param state table module state
--- @return string
function M.section(state)
  if not state.active then
    return ""
  end

  local parts = {}
  for repo_root, base_rev in pairs(state.repos) do
    local label = vim.fn.fnamemodify(repo_root, ":t")
    local tag = state.tags[repo_root]
    if tag then
      parts[#parts + 1] = ("%s@%s"):format(label, tag)
    else
      local short = #base_rev > 8 and base_rev:sub(1, 8) or base_rev
      parts[#parts + 1] = ("%s@%s"):format(label, short)
    end
  end

  return "GITCHECK: " .. table.concat(parts, ", ")
end

return M
