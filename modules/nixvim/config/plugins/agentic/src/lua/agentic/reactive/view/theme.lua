-- Highlight groups + glyph tables for the reactive view.
--
-- Pure data + one-time highlight-group setup (no View instance state). Extracted
-- from view/init.lua so the controller doesn't carry ~150 lines of theme wiring.
-- Defining the groups at module load is intentional: it runs once when the view
-- is first required, and every group uses `default = true` so a user's explicit
-- :highlight always wins.

local M = {}

--- Glyphs for tool-call status. `awaiting_permission` is not an ACP status — it's
--- derived in the view when a pending permission request targets the tool call.
--- ACP has no "cancelled" status; the protocol enum is pending / in_progress /
--- completed / failed.
M.STATUS_ICON = {
    pending = "○",
    in_progress = "◐",
    completed = "●",
    failed = "✗",
    awaiting_permission = "",
}

-- One glyph per ACP ToolKind so a tool-call header is self-describing even when
-- the agent sends no title. Unknown kinds fall back to the "other" glyph.
M.KIND_ICON = {
    read = " ",
    edit = " ",
    delete = " ",
    move = " ",
    search = " ",
    execute = " ",
    think = " ",
    fetch = " ",
    other = " ",
}

-- Collapsed/expanded affordance drawn at the head of every tool-call row.
M.CHEVRON = { collapsed = "", expanded = "" }

M.ENTRY_PREFIX = {
    user = "❯ ",
    agent = "⏺ ",
    thought = "  ", -- thoughts render dimmed/indented, no marker
}

-- Highlight group per non-thought entry kind. Thoughts render via
-- append_thought_block (a set-apart [thinking] block), not this table.
M.ENTRY_HL = {
    user = "Normal",
    agent = "Normal",
}

-- Italic highlight for the [thinking] tag. @comment can't be made italic by
-- link alone, so derive a dedicated group from its colour + italic. Re-applied
-- on ColorScheme so it tracks the active theme.
M.THINKING_TAG_HL = "AgenticThinkingTag"

-- Default foreground per tool-call status. These seed the standalone
-- AgenticToolHeader*/AgenticToolKindTag* highlight groups below; they are NOT
-- linked to or derived from Diagnostic* (a theme's DiagnosticInfo is often
-- ~Normal fg, which read as white). Users are expected to set these groups
-- explicitly — the defaults are just sensible initial colours.
local STATUS_DEFAULT_FG = {
    pending = "#7aa2f7", -- blue
    in_progress = "#e0af68", -- amber
    completed = "#9ece6a", -- green
    failed = "#f7768e", -- red
    awaiting_permission = "#bb9af7", -- purple
}

--- status -> header highlight group name (plain, status colour).
--- @type table<string, string>
M.HEADER_HL = {}
--- status -> kind-tag highlight group name (bold, same status colour).
--- @type table<string, string>
M.KIND_TAG_HL = {}

local function status_suffix(status)
    return status:gsub("_(%l)", function(c)
        return c:upper()
    end):gsub("^%l", string.upper)
end

for status in pairs(STATUS_DEFAULT_FG) do
    local suffix = status_suffix(status)
    M.HEADER_HL[status] = "AgenticToolHeader" .. suffix
    M.KIND_TAG_HL[status] = "AgenticToolKindTag" .. suffix
end

-- Define the user-facing highlight groups ONCE with { default = true }, so an
-- explicit user `:highlight`/`nvim_set_hl` always wins and is never clobbered.
-- No ColorScheme autocmd for these: they are standalone groups owned by the
-- user, not values tracked from the active theme. (The thinking tag below DOES
-- track @comment, since it's dim styling rather than a user-facing state colour.)
for status, fg in pairs(STATUS_DEFAULT_FG) do
    vim.api.nvim_set_hl(0, M.HEADER_HL[status], { fg = fg, default = true })
    vim.api.nvim_set_hl(
        0,
        M.KIND_TAG_HL[status],
        { fg = fg, bold = true, default = true }
    )
end

-- Thinking tag: link to @comment as a default so it tracks the theme's comment
-- colour out of the box, while a user override still wins. default = true means
-- no ColorScheme autocmd is needed — the link itself follows the theme.
vim.api.nvim_set_hl(0, M.THINKING_TAG_HL, { link = "@comment", default = true })

-- User-message highlight: blue italic so the user's own prompts stand out from
-- the agent's replies. Standalone user-owned group (default = true) so it can
-- be re-themed; the hardcoded blue is a sensible default, not theme-tracked.
M.USER_MSG_HL = "AgenticUserMessage"
vim.api.nvim_set_hl(0, M.USER_MSG_HL, { fg = "#7aa2f7", italic = true, default = true })

-- Completed task in the Tasks sidebar: struck through + dimmed. A highlight can't
-- BOTH link and carry its own attrs (the link wins, dropping strikethrough), so
-- derive the dim colour from @comment's fg and set it explicitly with
-- strikethrough. Re-derived on ColorScheme so it tracks the active theme.
-- default = true keeps a user override authoritative. Pending/in_progress tasks
-- render plain.
M.TASK_DONE_HL = "AgenticTaskDone"
local function define_task_done_hl()
    local comment = vim.api.nvim_get_hl(0, { name = "@comment", link = false })
    local fg = comment.fg or vim.api.nvim_get_hl(0, { name = "Comment", link = false }).fg
    vim.api.nvim_set_hl(0, M.TASK_DONE_HL, { fg = fg, strikethrough = true, default = true })
end
define_task_done_hl()
vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("AgenticTaskDoneHl", { clear = true }),
    callback = define_task_done_hl,
})

-- Transcript background: a darker panel fill that visually delimits the
-- conversation now that the transcript has no border (saves the 2 border rows/
-- cols). Default-links to NormalFloat (the standard, theme-aware "darker than
-- Normal" float bg); user-overridable. Applied via the component's winhighlight
-- (Normal + the borderless float's edges).
M.TRANSCRIPT_BG_HL = "AgenticTranscriptBg"
vim.api.nvim_set_hl(0, M.TRANSCRIPT_BG_HL, { link = "NormalFloat", default = true })

-- Prompt border colour doubles as a PERMISSION-MODE indicator: the input box's
-- border signals at a glance whether tools are being auto-allowed. One standalone
-- group per mode (default = true so each is user-overridable). Normal links to
-- the theme's FloatBorder (looks unchanged); auto is yellow (everything allowed),
-- allow_edits is purple (edits allowed) — reusing the mode palette from
-- STATUS_DEFAULT_FG (amber/purple). Applied per-window via winhighlight so it's
-- per-view (multi-tab safe), never a global recolor. See _apply_prompt_border.
M.PROMPT_BORDER_HL = {
    normal = "AgenticPromptBorderNormal",
    auto = "AgenticPromptBorderAuto",
    allow_edits = "AgenticPromptBorderAllowEdits",
}
vim.api.nvim_set_hl(0, M.PROMPT_BORDER_HL.normal, { link = "FloatBorder", default = true })
vim.api.nvim_set_hl(0, M.PROMPT_BORDER_HL.auto, { fg = "#e0af68", default = true })
vim.api.nvim_set_hl(0, M.PROMPT_BORDER_HL.allow_edits, { fg = "#bb9af7", default = true })

return M
