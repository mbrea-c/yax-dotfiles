-- Prompt component: the text_input + its own effects (slash-command completion,
-- permission-mode border colour). A self-contained sub-controller like the
-- transcript: it returns its subtree and wires its effects in on_mount.
--
-- Submit keys: <CR> in NORMAL mode, or <C-s> in either mode (queues mid-turn).
-- <C-x> steers (interrupt the turn + resend). Insert-mode <CR> stays a newline.

local n = require("nui-components")
local Theme = require("agentic.reactive.view.theme")

local PROMPT_BORDER_HL = Theme.PROMPT_BORDER_HL

local M = {}

--- `completefunc` for the prompt buffer (slash commands). Neovim's completefunc
--- must be a `v:lua` string, so it can't close over a store — it reads the
--- per-buffer command list stashed in `vim.b[bufnr].agentic_slash_commands` by
--- Prompt:_setup_completion. Exposed on the module for the v:lua reference (see
--- the completefunc string below, which names this module).
--- @param findstart integer 1 = find completion start, 0 = return matches
--- @return integer|table start column (findstart=1) or completion items (=0)
function M.slash_complete(findstart, _base)
    if findstart == 1 then
        -- completion starts right after the leading "/"
        return 1
    end
    return vim.b[vim.api.nvim_get_current_buf()].agentic_slash_commands or {}
end

--- @class agentic.reactive.view.Prompt
--- @field _store agentic.reactive.SessionStore
--- @field _on_submit fun(text: string): nil
--- @field _on_steer fun(text: string): nil
--- @field _component table|nil the mounted text_input (set in on_mount)
--- @field _closing boolean
local Prompt = {}
Prompt.__index = Prompt
M.Prompt = Prompt

--- @param ctx { store: agentic.reactive.SessionStore, on_submit: fun(text:string), on_steer: fun(text:string) }
--- @return agentic.reactive.view.Prompt
function Prompt.new(ctx)
    return setmetatable({
        _store = ctx.store,
        _on_submit = ctx.on_submit,
        _on_steer = ctx.on_steer,
        _component = nil,
        _closing = false,
        _border_subscribed = false,
    }, Prompt)
end

--- The nui text_input subtree. on_mount captures the component + wires completion
--- and the permission-mode border.
--- @return table component
function Prompt:component()
    local self_ = self
    local on_submit = self._on_submit
    local on_steer = self._on_steer

    return n.text_input({
        id = "prompt",
        size = 3,
        autoresize = true,
        max_lines = 10,
        border_label = "Prompt",
        is_focusable = true,
        -- Seed the border highlight (FloatBorder → the normal-mode group) so the
        -- prompt window starts WITH a winhighlight. nui's Border:set_highlight
        -- parses the existing winhighlight, which crashes on nil — so the border
        -- must be seeded here for the mode-driven recolour to work. Also sets the
        -- initial colour.
        window = {
            highlight = {
                FloatBorder = PROMPT_BORDER_HL.normal,
            },
        },
        mappings = function(component)
            -- Send the prompt's value via `action` (submit or steer), then clear
            -- the buffer. The value is buffer-backed (an on_lines listener syncs
            -- buffer -> value), so emptying it clears both.
            local function send_with(action)
                local value = component:get_current_value()
                if not value or value == "" then
                    return
                end
                action(value)
                if component.bufnr and vim.api.nvim_buf_is_valid(component.bufnr) then
                    vim.api.nvim_buf_set_lines(component.bufnr, 0, -1, false, { "" })
                end
            end

            return {
                { mode = { "n" }, key = "<CR>", handler = function() send_with(on_submit) end },
                { mode = { "i", "n" }, key = "<C-s>", handler = function() send_with(on_submit) end },
                { mode = { "i", "n" }, key = "<C-x>", handler = function() send_with(on_steer) end },
            }
        end,
        on_mount = function(component)
            self_._component = component
            self_:_setup_completion(component.bufnr)
            -- Colour the border by the current permission mode + keep it in sync.
            self_:_apply_border(self_._store:get_permission_mode())
            self_:_setup_border_subscription()
        end,
    })
end

--- Recolour the prompt's border to reflect the permission `mode`. The border is a
--- SEPARATE window from the content (nui Border) with its own winhighlight, so
--- setting the content window's winhighlight does nothing — nui's
--- Border:set_highlight remaps FloatBorder on the border window. Per-component,
--- never a global recolour (multi-view safe).
--- @param mode agentic.reactive.PermissionMode
function Prompt:_apply_border(mode)
    if self._closing then
        return
    end
    local c = self._component
    if not (c and c.border and type(c.border.set_highlight) == "function") then
        return
    end
    local group = PROMPT_BORDER_HL[mode] or PROMPT_BORDER_HL.normal
    pcall(function()
        c.border:set_highlight(group)
    end)
end

--- Subscribe the border to the permission-mode signal so it recolours live when
--- the mode is cycled (;;p). Idempotent.
--- @private
function Prompt:_setup_border_subscription()
    if self._border_subscribed then
        return
    end
    self._border_subscribed = true
    self._store.signal.permission_mode
        :get_observable()
        :subscribe(function(mode)
            -- Scheduled: the subscribe may fire before the window exists, and
            -- winhighlight must be set on a valid window.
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
--- @private
function Prompt:_setup_completion(bufnr)
    if not (bufnr and vim.api.nvim_buf_is_valid(bufnr)) then
        return
    end

    -- Keep the buffer-local command list in sync with the store signal.
    vim.b[bufnr].agentic_slash_commands = self._store:get_commands()
    self._store.signal.commands
        :get_observable()
        :subscribe(function(items)
            if vim.api.nvim_buf_is_valid(bufnr) then
                vim.b[bufnr].agentic_slash_commands = items
            end
        end)

    vim.bo[bufnr].completeopt = "menu,menuone,noinsert,popup,fuzzy"
    -- `-` as a keyword char so hyphenated command names don't end completion.
    vim.bo[bufnr].iskeyword = vim.bo[bufnr].iskeyword .. ",-"
    -- The completefunc is a v:lua string naming THIS module's slash_complete.
    vim.bo[bufnr].completefunc =
        "v:lua.require'agentic.reactive.view.components.prompt'.slash_complete"

    -- Auto-trigger: feed <C-x><C-u> when the line begins with `/` (a command),
    -- only on line 1 and only while there are commands to offer.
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
            vim.api.nvim_feedkeys(
                vim.api.nvim_replace_termcodes("<C-x><C-u>", true, false, true),
                "n",
                false
            )
        end,
    })
end

return M
