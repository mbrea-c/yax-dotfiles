-- Prompt component: a TextInput subclass with slash-command completion,
-- permission-mode border colouring, submit/steer mappings. Self-contained:
-- on_mount wires the completion engine and the live border recolour.

local TextInput = require("nui-components.text-input")
local Theme = require("agentic.reactive.view.theme")

local PROMPT_BORDER_HL = Theme.PROMPT_BORDER_HL

--- `completefunc` for the prompt buffer (slash commands). Neovim's completefunc
--- must be a `v:lua` string, so it can't close over a store — it reads the
--- per-buffer command list stashed in `vim.b[bufnr].agentic_slash_commands` by
--- `_setup_completion`. Attached to the class so the v:lua reference works.
--- @param findstart integer 1 = find completion start, 0 = return matches
--- @return integer|table start column (findstart=1) or completion items (=0)
local function slash_complete(findstart, _base)
  if findstart == 1 then
    return 1
  end
  return vim.b[vim.api.nvim_get_current_buf()].agentic_slash_commands or {}
end

--- @class agentic.reactive.view.PromptComponent: nui-components.TextInput
--- @field _store agentic.reactive.SessionStore
--- @field _on_submit fun(text: string)
--- @field _on_steer fun(text: string)
--- @field _closing boolean
--- @field _border_subscribed boolean
--- @field slash_complete fun(findstart: integer, _base: string): integer|table
local PromptComponent = TextInput:extend("PromptComponent")

--- @param props { store: agentic.reactive.SessionStore, on_submit: fun(text: string), on_steer: fun(text: string) }
function PromptComponent:init(props)
  self._store = props.store
  self._on_submit = props.on_submit
  self._on_steer = props.on_steer
  self._closing = false
  self._border_subscribed = false

  PromptComponent.super.init(self, {
    id = "prompt",
    size = 3,
    autoresize = true,
    max_lines = 10,
    border_label = "Prompt",
    is_focusable = true,
    window = {
      highlight = {
        FloatBorder = PROMPT_BORDER_HL.normal,
      },
    },
  })
end

--- @return { store: string, on_submit: string, on_steer: string }
function PromptComponent:prop_types()
  return {
    store = "table",
    on_submit = "function",
    on_steer = "function",
  }
end

--- @return table[]
function PromptComponent:mappings()
  local result = TextInput.mappings(self)
  local self_ = self

  local function send_with(action)
    return function()
      local value = self_:get_current_value()
      if not value or value == "" then
        return
      end
      action(value)
      if self_.bufnr and vim.api.nvim_buf_is_valid(self_.bufnr) then
        vim.api.nvim_buf_set_lines(self_.bufnr, 0, -1, false, { "" })
      end
    end
  end

  table.insert(result, { mode = { "n" }, key = "<CR>", handler = send_with(self_._on_submit) })
  table.insert(result, { mode = { "i", "n" }, key = "<C-s>", handler = send_with(self_._on_submit) })
  table.insert(result, { mode = { "i", "n" }, key = "<C-x>", handler = send_with(self_._on_steer) })
  return result
end

--- Wires completion, border colour, and border subscription after the parent
--- (TextInput) has set up its buffer, change listener, and placeholder.
--- Overrides TextInput:on_mount.
function PromptComponent:on_mount()
  TextInput.on_mount(self)
  self:_setup_completion(self.bufnr)
  self:_apply_border(self._store:get_permission_mode())
  self:_setup_border_subscription()
end

--- Recolour the prompt's border to reflect the permission `mode`. The border is a
--- SEPARATE window from the content (nui Border) with its own winhighlight, so
--- setting the content window's winhighlight does nothing — nui's
--- Border:set_highlight remaps FloatBorder on the border window.
--- @param mode agentic.reactive.PermissionMode
function PromptComponent:_apply_border(mode)
  if self._closing then
    return
  end
  if not (self.border and type(self.border.set_highlight) == "function") then
    return
  end
  local group = PROMPT_BORDER_HL[mode] or PROMPT_BORDER_HL.normal
  pcall(function()
    self.border:set_highlight(group)
  end)
end

--- Subscribe the border to the permission-mode signal so it recolours live when
--- the mode is cycled (;;p). Idempotent.
--- @return nil
function PromptComponent:_setup_border_subscription()
  if self._border_subscribed then
    return
  end
  self._border_subscribed = true
  self._store.signal.permission_mode:get_observable():subscribe(function(mode)
    vim.schedule(function()
      self:_apply_border(mode)
    end)
  end)
end

--- Wire slash-command completion on the prompt buffer: native completefunc fed
--- from the store's command list (kept in a buffer-local var so the v:lua
--- completefunc can read it), plus auto-trigger on `/` at the start of line 1.
--- The command list is reactive — a store update re-syncs the buffer var.
--- @param bufnr integer prompt input buffer
function PromptComponent:_setup_completion(bufnr)
  if not (bufnr and vim.api.nvim_buf_is_valid(bufnr)) then
    return
  end

  vim.b[bufnr].agentic_slash_commands = self._store:get_commands()
  self._store.signal.commands:get_observable():subscribe(function(items)
    if vim.api.nvim_buf_is_valid(bufnr) then
      vim.b[bufnr].agentic_slash_commands = items
    end
  end)

  vim.bo[bufnr].completeopt = "menu,menuone,noinsert,popup,fuzzy"
  vim.bo[bufnr].iskeyword = vim.bo[bufnr].iskeyword .. ",-"
  vim.bo[bufnr].completefunc = "v:lua.require'agentic.reactive.view.components.prompt'.slash_complete"

  vim.api.nvim_create_autocmd("TextChangedI", {
    buffer = bufnr,
    callback = function()
      local commands = vim.b[bufnr].agentic_slash_commands or {}
      if #commands == 0 then
        return
      end
      local cursor = vim.api.nvim_win_get_cursor(0)
      if cursor[1] ~= 1 or cursor[2] < 1 then
        return
      end
      local line = vim.api.nvim_get_current_line()
      if not line:match("^/") or line:match("%s") then
        return
      end
      vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<C-x><C-u>", true, false, true), "n", false)
    end,
  })
end

PromptComponent.slash_complete = slash_complete

return PromptComponent
