local M = {}

local autocmd_group = vim.api.nvim_create_augroup("GitcheckSigns", { clear = true })

--- Apply gitsigns base for all open buffers and future buffers.
--- @param state table module state
function M.apply(state)
  vim.api.nvim_clear_autocmds({ group = autocmd_group })

  -- Apply to currently open buffers
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then
      M.apply_to_buffer(buf, state)
    end
  end

  -- Enable inline diff highlighting. Set show_deleted through the config
  -- object's __newindex (M.config, not the module table) so gitsigns fires
  -- its re-render subscribers; toggle_deleted() is deprecated.
  local ok, actions = pcall(require, "gitsigns.actions")
  if ok then
    pcall(actions.toggle_word_diff, true)
  end
  local cok, cfg = pcall(require, "gitsigns.config")
  if cok and cfg.config then
    cfg.config.show_deleted = true
  end

  -- Apply to future buffers. BufEnter alone races with gitsigns attach (which
  -- is async); change_base is a no-op until gitsigns has its cache ready. Hook
  -- GitSignsUpdate — gitsigns fires it once attach + initial diff complete.
  vim.api.nvim_create_autocmd("User", {
    group = autocmd_group,
    pattern = "GitSignsUpdate",
    callback = function(ev)
      if ev.data and ev.data.buffer then
        M.apply_to_buffer(ev.data.buffer, state)
      end
    end,
  })
end

--- Reset gitsigns base for all buffers.
function M.reset()
  vim.api.nvim_clear_autocmds({ group = autocmd_group })

  local ok, actions = pcall(require, "gitsigns.actions")
  if not ok then return end

  -- Disable inline diff highlighting
  pcall(actions.toggle_word_diff, false)
  local cok, cfg = pcall(require, "gitsigns.config")
  if cok and cfg.config then
    cfg.config.show_deleted = false
  end

  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then
      vim.api.nvim_buf_call(buf, function()
        pcall(actions.reset_base, false)
      end)
    end
  end
end

--- Apply gitsigns change_base for a single buffer based on its repo.
--- @param buf number buffer handle
--- @param state table module state
function M.apply_to_buffer(buf, state)
  local ok, actions = pcall(require, "gitsigns.actions")
  if not ok then return end

  local bufname = vim.api.nvim_buf_get_name(buf)
  if bufname == "" then return end

  for repo_root, base_rev in pairs(state.repos) do
    if bufname:find(repo_root, 1, true) == 1 then
      vim.api.nvim_buf_call(buf, function()
        pcall(actions.change_base, base_rev, false)
      end)
      return
    end
  end
end

return M
