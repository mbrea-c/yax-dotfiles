-- Reactive view: binds a SessionStore's signals to a nui-components tree.
-- This is the experiment's payload — the entire chat UI is declarative state →
-- render, with zero imperative buffer writes. ACP traffic mutates the store
-- (via acp_bridge); the store's signals drive every line on screen.

local n = require("nui-components")
local BufHelpers = require("agentic.utils.buf_helpers")
local MarkdownTable = require("agentic.reactive.markdown_table")

--- Glyphs for tool-call status. Kept here (not Theme) so the reactive view is
--- self-contained while the experiment lives alongside the legacy UI.
--- `awaiting_permission` is not an ACP status — it's derived in the view when a
--- pending permission request targets the tool call (see effective_status).
--- Note: ACP has no "cancelled" status; the protocol enum is only pending /
--- in_progress / completed / failed.
local STATUS_ICON = {
    pending = "○",
    in_progress = "◐",
    completed = "●",
    failed = "✗",
    awaiting_permission = "",
}

-- One glyph per ACP ToolKind so a tool-call header is self-describing even when
-- the agent sends no title. Unknown kinds fall back to the "other" glyph.
local KIND_ICON = {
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
local CHEVRON = { collapsed = "", expanded = "" }

local ENTRY_PREFIX = {
    user = "❯ ",
    agent = "⏺ ",
    thought = "  ", -- thoughts render dimmed/indented, no marker
}

-- Highlight group per non-thought entry kind. Thoughts render via
-- append_thought_block (a set-apart [thinking] block), not this table.
local ENTRY_HL = {
    user = "Normal",
    agent = "Normal",
}

-- Italic highlight for the [thinking] tag. @comment can't be made italic by
-- link alone, so derive a dedicated group from its colour + italic. Re-applied
-- on ColorScheme so it tracks the active theme.
local THINKING_TAG_HL = "AgenticThinkingTag"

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
local HEADER_HL = {}
--- status -> kind-tag highlight group name (bold, same status colour).
--- @type table<string, string>
local KIND_TAG_HL = {}

local function status_suffix(status)
    return status:gsub("_(%l)", function(c)
        return c:upper()
    end):gsub("^%l", string.upper)
end

for status in pairs(STATUS_DEFAULT_FG) do
    local suffix = status_suffix(status)
    HEADER_HL[status] = "AgenticToolHeader" .. suffix
    KIND_TAG_HL[status] = "AgenticToolKindTag" .. suffix
end

-- Define the user-facing highlight groups ONCE with { default = true }, so an
-- explicit user `:highlight`/`nvim_set_hl` always wins and is never clobbered.
-- No ColorScheme autocmd for these: they are standalone groups owned by the
-- user, not values tracked from the active theme. (The thinking tag below DOES
-- track @comment, since it's dim styling rather than a user-facing state colour.)
for status, fg in pairs(STATUS_DEFAULT_FG) do
    vim.api.nvim_set_hl(0, HEADER_HL[status], { fg = fg, default = true })
    vim.api.nvim_set_hl(
        0,
        KIND_TAG_HL[status],
        { fg = fg, bold = true, default = true }
    )
end

-- Thinking tag: link to @comment as a default so it tracks the theme's comment
-- colour out of the box, while a user override still wins. default = true means
-- no ColorScheme autocmd is needed — the link itself follows the theme.
vim.api.nvim_set_hl(0, THINKING_TAG_HL, { link = "@comment", default = true })

-- User-message highlight: blue italic so the user's own prompts stand out from
-- the agent's replies. Standalone user-owned group (default = true) so it can
-- be re-themed; the hardcoded blue is a sensible default, not theme-tracked.
local USER_MSG_HL = "AgenticUserMessage"
vim.api.nvim_set_hl(0, USER_MSG_HL, { fg = "#7aa2f7", italic = true, default = true })

-- Completed task in the Tasks sidebar: struck through + dimmed. A highlight can't
-- BOTH link and carry its own attrs (the link wins, dropping strikethrough), so
-- derive the dim colour from @comment's fg and set it explicitly with
-- strikethrough. Re-derived on ColorScheme so it tracks the active theme.
-- default = true keeps a user override authoritative. Pending/in_progress tasks
-- render plain.
local TASK_DONE_HL = "AgenticTaskDone"
local function define_task_done_hl()
    local comment = vim.api.nvim_get_hl(0, { name = "@comment", link = false })
    local fg = comment.fg or vim.api.nvim_get_hl(0, { name = "Comment", link = false }).fg
    vim.api.nvim_set_hl(0, TASK_DONE_HL, { fg = fg, strikethrough = true, default = true })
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
local TRANSCRIPT_BG_HL = "AgenticTranscriptBg"
vim.api.nvim_set_hl(0, TRANSCRIPT_BG_HL, { link = "NormalFloat", default = true })

-- Prompt border colour doubles as a PERMISSION-MODE indicator: the input box's
-- border signals at a glance whether tools are being auto-allowed. One standalone
-- group per mode (default = true so each is user-overridable). Normal links to
-- the theme's FloatBorder (looks unchanged); auto is yellow (everything allowed),
-- allow_edits is purple (edits allowed) — reusing the mode palette from
-- STATUS_DEFAULT_FG (amber/purple). Applied per-window via winhighlight so it's
-- per-view (multi-tab safe), never a global recolor. See _apply_prompt_border.
local PROMPT_BORDER_HL = {
    normal = "AgenticPromptBorderNormal",
    auto = "AgenticPromptBorderAuto",
    allow_edits = "AgenticPromptBorderAllowEdits",
}
vim.api.nvim_set_hl(0, PROMPT_BORDER_HL.normal, { link = "FloatBorder", default = true })
vim.api.nvim_set_hl(0, PROMPT_BORDER_HL.auto, { fg = "#e0af68", default = true })
vim.api.nvim_set_hl(0, PROMPT_BORDER_HL.allow_edits, { fg = "#bb9af7", default = true })

local Line = require("nui.line")

--- A nui-components SignalValue (the object returned by signal.<key> and its
--- operators). Methods used here: map, combine_latest, debounce, start_with,
--- get_value. Typed loosely as it is an external (nui-components) type.
--- @alias agentic.reactive.SignalValue table

--- @class agentic.reactive.View
--- @field _store agentic.reactive.SessionStore
--- @field _renderer table nui-components renderer
--- @field _on_submit fun(text: string): nil Called when the user submits the prompt
--- @field _on_steer fun(text: string): nil Called to interrupt the turn and send text
--- @field _on_cancel fun(): nil Called to cancel the in-flight turn
--- @field _on_restore fun(): nil Called to show the session-restore picker
--- @field _on_permission fun(index: integer): nil Respond to the pending permission by 1-based option index
--- @field _on_pick_model fun(): nil Show the model picker
--- @field _on_pick_mode fun(): nil Show the mode picker
--- @field _on_cycle_permission_mode fun(): nil Cycle the permission mode
--- @field _width number Docked panel width in columns
--- @field _sidebar_min_width number Min sidebar width (columns)
--- @field _sidebar_max_width number Max sidebar width (columns)
--- @field _split_win? integer Window id of the real vsplit the float docks into
--- @field _origin_win? integer Window focused before the panel opened
--- @field _augroup? integer Autocmd group for resize/close sync
--- @field _id integer Unique view id (for a per-view augroup name)
--- @field _closing? boolean Guards re-entrant teardown
--- @field _ui table View-owned UI-state signal (show_thoughts/show_diffs/follow).
---  A nui signal object: reads via .key (SignalValue), writes by assigning the
---  raw value — an asymmetry not expressible in LuaCATS, hence `table`.
local View = {}
View.__index = View

--- `completefunc` for the prompt buffer (slash commands). Neovim's completefunc
--- must be a `v:lua` string, so it can't close over a store — it reads the
--- per-buffer command list stashed in `vim.b[bufnr].agentic_slash_commands` by
--- _setup_prompt_completion. Exposed on the module for the v:lua reference.
--- @param findstart integer 1 = find completion start, 0 = return matches
--- @return integer|table start column (findstart=1) or completion items (=0)
function View.slash_complete(findstart, _base)
    if findstart == 1 then
        -- completion starts right after the leading "/"
        return 1
    end
    return vim.b[vim.api.nvim_get_current_buf()].agentic_slash_commands or {}
end

-- Monotonic id generator for per-view unique augroup names. A counter is not
-- per-tab state — it just hands out distinct ids so each View's autocmds live in
-- their OWN augroup. (A single fixed augroup name would make each new view's
-- `clear = true` wipe the previous view's autocmds — fatal with multiple views.)
local next_view_id = 0
local function alloc_view_id()
    next_view_id = next_view_id + 1
    return next_view_id
end

--- Sidebar (Session/Tasks/Permissions) width clamp. nui-components has no
--- min/max sizing — only proportional `flex` and fixed `size` — so the sidebar
--- width is computed as a fraction of the panel width clamped to [min, max] and
--- applied as a fixed `size`, with the main column taking the rest via `flex`.
local SIDEBAR_DEFAULT_RATIO = 0.3
local SIDEBAR_DEFAULT_MIN = 22
local SIDEBAR_DEFAULT_MAX = 40

-- Hard floor on the rendered panel width. Below this, components get too narrow
-- to hold their border labels and nui's truncate_nui_line crashes (indexes a
-- nil `last_part`). Sized to fit the sidebar min (22) + a usable main column +
-- borders, so both columns always render their borders.
local PANEL_MIN_WIDTH = 50

-- Hard floor on the split HEIGHT. The stacked component floats (transcript,
-- status, prompt, sidebar boxes) need a minimum number of rows; below this the
-- center-anchored floats overflow the split and render over adjacent windows.
-- When the split is shorter than this we hide all the panel's float windows
-- until there's room again (see _sync_size / _set_floats_hidden).
local PANEL_MIN_HEIGHT = 10

--- @param store agentic.reactive.SessionStore
--- @param opts { width?: number, sidebar_min_width?: number, sidebar_max_width?: number, on_submit?: fun(text: string): nil, on_steer?: fun(text: string): nil, on_cancel?: fun(): nil, on_restore?: fun(): nil, on_permission?: fun(index: integer): nil, on_pick_model?: fun(): nil, on_pick_mode?: fun(): nil, on_cycle_permission_mode?: fun(): nil }|nil
--- @return agentic.reactive.View view
function View:new(store, opts)
    opts = opts or {}

    -- Wider default than a single column: now hosts a main column + sidebar.
    -- Floored at PANEL_MIN_WIDTH so components always fit their border labels
    -- (below that nui's label truncation crashes — see _sync_size).
    local width = math.max(PANEL_MIN_WIDTH, opts.width or 100)

    local instance = {
        _store = store,
        _on_submit = opts.on_submit or function(_text) end,
        _on_steer = opts.on_steer or function(_text) end,
        _on_cancel = opts.on_cancel or function() end,
        _on_restore = opts.on_restore or function() end,
        _on_permission = opts.on_permission or function(_index) end,
        _on_pick_model = opts.on_pick_model or function() end,
        _on_pick_mode = opts.on_pick_mode or function() end,
        _on_cycle_permission_mode = opts.on_cycle_permission_mode or function() end,
        _width = width,
        _sidebar_min_width = opts.sidebar_min_width or SIDEBAR_DEFAULT_MIN,
        _sidebar_max_width = opts.sidebar_max_width or SIDEBAR_DEFAULT_MAX,
        _split_win = nil,
        _origin_win = nil,
        _augroup = nil,
        -- Whether the component floats are currently hidden (split too short).
        -- Explicitly initialized so _sync_size never reads an undefined state.
        _floats_hidden = false,
        -- Unique per view so each view's autocmds live in their own augroup
        -- (a shared name would let a new view's clear=true wipe earlier views').
        _id = alloc_view_id(),
        -- 1-based transcript buffer row -> tool_call_id, rebuilt on every
        -- transcript render. Lets the per-call toggle key hit-test the tool
        -- call under the cursor without re-deriving the layout.
        _transcript_line_map = {},
        -- 0-indexed buffer rows that are AGENT prose, rebuilt every render. Only
        -- these rows get markdown highlighting (never our chrome); coalesced into
        -- contiguous regions and highlighted viewport-bounded (_refresh_markdown).
        _agent_rows = {},
        -- { row, lang } for each diff CODE line, rebuilt every render. Each is
        -- syntax-highlighted per its file's language, layered over the Diff*
        -- background (_refresh_diffs), viewport-bounded like the markdown pass.
        _diff_rows = {},
        -- UI-only state, separate from the session store (which mirrors ACP).
        -- show_thoughts gates whether thought entries appear in the transcript;
        -- show_diffs gates whether edit tool-call diff previews are rendered;
        -- conceal_markdown hides markdown markers (**, `, _, #) in agent prose;
        -- follow keeps the transcript auto-scrolled to the bottom while content
        -- streams in (all per-view preferences).
        _ui = n.create_signal({
            show_thoughts = true,
            show_diffs = true,
            conceal_markdown = true,
            follow = true,
        }),
        -- nui-components is float-only (every component is a NuiPopup), so a
        -- real split isn't possible. Instead we open a vsplit window and render
        -- this float `relative = "win"` over it: the editor reflows like a true
        -- split while the reactive machinery stays intact. Size is synced to the
        -- split window in render()/the resize autocmd.
        --
        -- nui anchors the float by its CENTER within the relative window
        -- (a wider float extends further left), so the clean fit is simply
        -- width = split - 1: the float stays fully inside the split without
        -- crossing the window separator. _sync_size tracks the live width.
        _renderer = n.create_renderer({
            relative = "win",
            position = { row = 0, col = 0 },
            width = width - 1,
            height = vim.o.lines,
            -- Override the default keymap. nui-components binds <Esc> to close
            -- and <Tab>/<S-Tab> to cycle focus. We DON'T want <Esc> to close the
            -- panel (it's a long-lived dock, not a transient popup) — point the
            -- close action at an inert key the user won't press. <Tab>/<S-Tab>
            -- stay as focus cycle, but only transcript <-> prompt are focusable
            -- (the checkboxes are not), so they cycle just those two.
            keymap = {
                close = "<Plug>(AgenticReactiveNoClose)",
                focus_next = "<Tab>",
                focus_prev = "<S-Tab>",
            },
        }),
    }

    return setmetatable(instance, self)
end

--- How long (ms) to coalesce transcript updates. Streaming emits one chunk per
--- token; without debounce nui rewrites the whole transcript buffer per token,
--- which reads as flicker. 40ms batches a token burst into a single repaint
--- while staying imperceptible. (The renderer also debounces layout at 60ms,
--- but that does not cover per-component buffer content writes.)
local TRANSCRIPT_DEBOUNCE_MS = 40

-- Our OWN extmark namespace for markdown highlights on agent prose. Deliberately
-- NOT vim.treesitter.start: that attaches a persistent async highlighter which,
-- on this wholesale-rewritten + shrinking buffer, re-parsed stale regions and
-- segfaulted the C parser. We instead place extmarks ourselves from a one-shot
-- synchronous query pass (see _highlight_markdown_region), so nothing re-parses
-- behind our back.
local MARKDOWN_NS = vim.api.nvim_create_namespace("agentic_markdown")

-- Markdown extmark priority. nui places its own per-line highlight extmarks at
-- the default 4096; ours must exceed that to colour agent prose (rendered as
-- "Normal" by nui). Layered by language depth so injected fenced-code wins over
-- inline (bold/code spans) which wins over block markdown (headings/lists).
local MARKDOWN_BASE_PRIORITY = 4200
local MARKDOWN_LANG_DEPTH = { markdown = 0, markdown_inline = 1 }

-- How many lines beyond the visible window to also highlight, so a small scroll
-- reveals already-highlighted text before the scroll handler re-fires.
local MARKDOWN_VIEWPORT_MARGIN = 40

-- Trailing-throttle window (ms) for markdown refreshes. A restart-debounce would
-- starve during continuous streaming (it would never fire until the stream
-- paused); a trailing throttle instead guarantees a refresh roughly every this-
-- many ms WHILE content streams, and one final refresh after it settles. Sized
-- just above the transcript debounce so the buffer write has landed first.
local MARKDOWN_THROTTLE_MS = 60

--- A single placeholder NuiLine for the empty transcript.
--- @return table[] lines
local function empty_transcript_lines()
    local l = Line()
    l:append("  (no messages yet)", "@comment")
    return { l }
end

--- Collapse any newlines (and CRs) in `text` to single spaces. A NuiLine must
--- be ONE buffer line — nvim_buf_set_lines rejects a replacement string with an
--- embedded "\n" ("'replacement string' item contains newlines"). Agent-
--- supplied strings (tool titles, file paths, metadata) can contain newlines,
--- so anything appended to a single-line NuiLine must pass through here.
--- @param text string|nil
--- @return string
local function one_line(text)
    return (tostring(text or ""):gsub("[\r\n]+", " "))
end

--- Build a highlighted NuiLine for one text line of an entry. The text is
--- newline-collapsed so a stray "\n" can't crash nvim_buf_set_lines.
--- @param text string
--- @param hl string
--- @return table line
local function hl_line(text, hl)
    local l = Line()
    l:append(one_line(text), hl)
    return l
end

--- Render a thought entry as a set-apart block: blank line, an italic
--- [thinking] tag, the body in @comment, then a blank line. Appends to `out`.
--- @param out table[] accumulator of NuiLines
--- @param entry agentic.reactive.ChatEntry
local function append_thought_block(out, entry)
    out[#out + 1] = Line() -- blank separator above

    local tag = Line()
    tag:append("[thinking]", THINKING_TAG_HL)
    out[#out + 1] = tag

    for _, text in ipairs(vim.split(entry.text, "\n")) do
        out[#out + 1] = hl_line("  " .. text, "@comment")
    end

    out[#out + 1] = Line() -- blank separator below
end

--- Render a user message as a set-apart block: a blank line, the message in
--- USER_MSG_HL (blue italic), then a blank line — so the user's own prompts
--- stand out from the agent's replies.
--- @param out table[] accumulator of NuiLines
--- @param entry agentic.reactive.ChatEntry
local function append_user_block(out, entry)
    out[#out + 1] = Line() -- blank separator above

    for i, text in ipairs(vim.split(entry.text, "\n")) do
        out[#out + 1] = hl_line((i == 1 and "❯ " or "  ") .. text, USER_MSG_HL)
    end

    out[#out + 1] = Line() -- blank separator below
end

--- Human-readable title for a tool call, with a fallback chain so the header is
--- never empty: the agent-supplied title wins; else the file path; else a
--- last-resort id label. The kind is NOT included here — it renders as a
--- separate emphasized [kind] tag prefix (see append_tool_call). Verified
--- against providers that omit `title` (e.g. OpenCode edits arrive with only
--- kind + rawInput).
--- @param tc agentic.ui.MessageWriter.ToolCallBlock
--- @return string title
local function tool_title(tc)
    if tc.argument and tc.argument ~= "" then
        return tc.argument
    end
    if tc.file_path and tc.file_path ~= "" then
        return vim.fn.fnamemodify(tc.file_path, ":~:.")
    end
    return "tool call " .. tc.tool_call_id
end

-- Test hook: the pure title fallback chain, exposed so its never-bare-"tool"
-- guarantee can be unit-tested without mounting the view. See view.test.lua.
View._tool_title = tool_title

--- Max lines rendered for a single raw input/output block when expanded. MCP
--- results can be huge (e.g. a code search dump); cap them so one tool call
--- can't flood the transcript. The full value is always in the store.
--- KNOWN LIMITATION: only line COUNT is capped, not line WIDTH. A value that is
--- one enormous line (e.g. an escaped-JSON blob from an MCP tool) still renders
--- as a single very long line. Per-line width truncation is a future polish.
local RAW_BLOCK_MAX_LINES = 40

--- Append a labeled, indented, truncated dump of an arbitrary tool input/output
--- table. Pretty-printed with vim.inspect, split to lines, capped. No-op when
--- the value is absent. Appends to `out`.
--- @param out table[] accumulator of NuiLines
--- @param label string e.g. "input" / "output"
--- @param value table|nil raw tool input/output
local function append_raw_block(out, label, value)
    if value == nil then
        return
    end

    out[#out + 1] = hl_line("    " .. label .. ":", "@comment")

    local lines = vim.split(vim.inspect(value), "\n")
    local shown = math.min(#lines, RAW_BLOCK_MAX_LINES)
    for i = 1, shown do
        out[#out + 1] = hl_line("    │ " .. lines[i], "Normal")
    end
    if #lines > shown then
        out[#out + 1] = hl_line(
            string.format("    │ … %d more lines", #lines - shown),
            "@comment"
        )
    end
end

--- Max lines rendered for an inline diff preview. Edits can be large; cap the
--- always-visible preview so one edit can't flood the transcript. The full edit
--- is always on disk once applied; this is a preview, not the source of truth.
local DIFF_PREVIEW_MAX_LINES = 60

--- Render an edit's diff as an always-visible, properly INTERLEAVED unified
--- diff (not the old "all deletions then all additions" dump). vim.diff gives
--- minimal line-level hunks with context and +/-/space gutters; we map each
--- line to a Diff* highlight. Appends to `out`. Capped at DIFF_PREVIEW_MAX_LINES.
---
--- Column offset of diff code within its rendered buffer line: 4 spaces of
--- indent + 1 gutter char ("+"/"-"/" "). Treesitter parses the code after this.
local DIFF_CODE_COL_OFFSET = 5

--- Resolve a treesitter language from a file path, or nil if none applies / the
--- parser isn't installed. Used to syntax-highlight diff code by file type.
--- @param path string|nil
--- @return string|nil lang
local function lang_for_path(path)
    if not path or path == "" then
        return nil
    end
    local ft = vim.filetype.match({ filename = path })
    if not ft then
        return nil
    end
    local ok, lang = pcall(vim.treesitter.language.get_lang, ft)
    lang = ok and lang or ft
    -- Only return a language whose parser is actually available.
    if lang and pcall(vim.treesitter.get_string_parser, "", lang) then
        return lang
    end
    return nil
end

--- `diff.old`/`diff.new` are the old/new versions of the edited region (from
--- ACP's oldText/newText, or rawInput fallback). Joining + re-diffing them is
--- what produces the line correspondence; rendering them verbatim would not.
---
--- When `lang` is a known treesitter language, every code line's 0-based buffer
--- row is recorded into `diff_rows` (as { row, lang }) so the view can syntax-
--- highlight it after render (see _refresh_diffs). Hunk headers are excluded.
--- @param out table[] accumulator of NuiLines
--- @param diff { old: string[], new: string[] }
--- @param lang string|nil treesitter language for the edited file (nil = none)
--- @param diff_rows table[] accumulator of { row: integer, lang: string } (mutated)
local function append_diff_preview(out, diff, lang, diff_rows)
    local old_str = table.concat(diff.old or {}, "\n")
    local new_str = table.concat(diff.new or {}, "\n")

    -- ctxlen large enough that small edits show their surrounding region; the
    -- region itself is usually short (ACP sends just the changed slice).
    local unified = vim.diff(old_str, new_str, { result_type = "unified", ctxlen = 3 })
    if not unified or unified == "" then
        return
    end

    local rendered = 0
    for _, raw in ipairs(vim.split(unified, "\n")) do
        -- Skip blank tail and the "\ No newline at end of file" marker.
        if raw ~= "" and raw:sub(1, 1) ~= "\\" then
            if rendered >= DIFF_PREVIEW_MAX_LINES then
                out[#out + 1] = hl_line("    │ … diff truncated", "@comment")
                break
            end
            local c = raw:sub(1, 1)
            local hl, is_code
            if c == "@" then
                hl = "@comment" -- @@ hunk header, dimmed
            elseif c == "+" then
                hl, is_code = "DiffAdd", true
            elseif c == "-" then
                hl, is_code = "DiffDelete", true
            else
                hl, is_code = "Normal", true -- unchanged context line
            end
            out[#out + 1] = hl_line("    " .. raw, hl)
            -- Record this code line for syntax highlighting (0-based row =
            -- #out-1). The Diff* line highlight provides the bg; the treesitter
            -- pass layers syntax fg above it (priority composes — verified).
            if is_code and lang then
                diff_rows[#diff_rows + 1] = { row = #out - 1, lang = lang }
            end
            rendered = rendered + 1
        end
    end
end

--- Append one tool call's lines to `out`: always a rich header (chevron, status
--- glyph, kind glyph, title); plus metadata/input/output/body/diff rows only
--- when expanded. Collapsing emits fewer lines; the nui paragraph patch trims
--- the buffer to the rendered line count, so no stale trailing rows remain.
--- @param out table[] accumulator of NuiLines
--- @param tc agentic.ui.MessageWriter.ToolCallBlock
--- @param is_expanded boolean
--- @param line_map table<integer, string> 1-based row -> tool_call_id (mutated)
--- @param effective_status string Status incl. derived "awaiting_permission"
--- @param diff_rows table[] accumulator of { row, lang } for diff syntax hl (mutated)
--- @param show_diffs boolean Whether to render edit diff previews (UI toggle)
local function append_tool_call(out, tc, is_expanded, line_map, effective_status, diff_rows, show_diffs)
    local status_icon = STATUS_ICON[effective_status] or "○"
    local kind_icon = KIND_ICON[tc.kind or "other"] or KIND_ICON.other
    local chevron = is_expanded and CHEVRON.expanded or CHEVRON.collapsed
    -- Header + [kind] tag share the status colour; the tag is bold so the tool
    -- type stays emphasized while the whole header signals state at a glance.
    local header_hl = HEADER_HL[effective_status] or "Function"
    local tag_hl = KIND_TAG_HL[effective_status] or "Function"

    -- All header segments are single-line: one_line() collapses any newline in
    -- an agent-supplied kind/title so the header can't crash nvim_buf_set_lines.
    local header = Line()
    header:append(chevron .. " ", "@comment")
    header:append(status_icon .. " ", header_hl)
    header:append(kind_icon, header_hl)
    header:append("[" .. one_line(tc.kind or "tool") .. "] ", tag_hl)
    header:append(one_line(tool_title(tc)), header_hl)
    out[#out + 1] = header
    -- Record the header's row so the toggle key can map cursor -> tool call.
    line_map[#out] = tc.tool_call_id

    -- The diff renders inline (not behind the expand toggle) so an edit shows
    -- what changed at a glance — but it's gated by the show_diffs UI toggle
    -- (;;d) so the user can collapse all diffs when they want a compact view.
    -- Expand still reveals the SECONDARY metadata below (kind/file/status/raw I/O).
    if tc.diff and show_diffs then
        append_diff_preview(out, tc.diff, lang_for_path(tc.file_path), diff_rows)
    end

    if not is_expanded then
        return
    end

    if tc.kind then
        out[#out + 1] = hl_line("    kind: " .. tc.kind, "@comment")
    end
    if tc.file_path then
        out[#out + 1] = hl_line("    file: " .. tc.file_path, "@comment")
    end
    out[#out + 1] = hl_line("    status: " .. (tc.status or "pending"), "@comment")

    -- Raw input/output: the only detail MCP/other tools provide (they send no
    -- `content`/`body`). Rendered for every kind that carries them.
    append_raw_block(out, "input", tc.input)
    append_raw_block(out, "output", tc.output)

    for _, body_line in ipairs(tc.body or {}) do
        -- A body element may itself contain newlines (it's content, not a label);
        -- expand each into its own row with the "│" gutter so structure is kept.
        for _, physical in ipairs(vim.split(body_line, "\n")) do
            out[#out + 1] = hl_line("    │ " .. physical, "Normal")
        end
    end
end

--- Render the transcript as a list of highlighted NuiLine objects (not a plain
--- string) so each entry kind carries its own highlight — notably thoughts in
--- @comment so reasoning reads as dimmed/secondary vs the agent's answer.
--- Derived from entries/tool_calls/order signals, gated by show_thoughts.
--- @param store agentic.reactive.SessionStore
--- @param ui table View-owned UI signal object (show_thoughts)
--- @param line_map table<integer, string> tool-call row index (mutated in place each render)
--- @param agent_rows integer[] 0-indexed agent-prose rows (mutated in place each render)
--- @param diff_rows table[] { row, lang } diff-code rows for syntax hl (mutated each render)
--- @return agentic.reactive.SignalValue lines SignalValue producing NuiLine[]
local function transcript_lines(store, ui, line_map, agent_rows, diff_rows)
    -- combine_latest re-emits whenever ANY source signal changes, so the
    -- transcript re-renders on new chunks, new tool calls, status, or when the
    -- show_thoughts toggle flips.
    -- The combinator is the LAST arg (nui-components contract), not a chained map.
    --
    -- debounce() goes AFTER combine_latest, not before: combine_latest emits its
    -- initial value synchronously at mount (so the paragraph gets valid lines
    -- immediately), and only later rapid updates are coalesced. Debouncing the
    -- input `entries` instead delays the first emission past mount, leaving the
    -- paragraph with nil lines → `ipairs(nil)` crash in nui's redraw.
    return store.signal.entries
        :combine_latest(
            store.signal.tool_calls,
            store.signal.permission,
            store.signal.expanded,
            store.signal.queued,
            ui.show_thoughts,
            ui.show_diffs,
            ui.conceal_markdown,
            function(entries, tool_calls, permission, expanded, queued, show_thoughts, show_diffs, conceal_markdown)
                local out = {}

                -- A pending permission request targets one tool call; that call
                -- renders as "awaiting_permission" regardless of its raw status.
                local awaiting_id = permission
                    and permission.request
                    and permission.request.toolCall
                    and permission.request.toolCall.toolCallId

                -- Rebuilt every render: clear stale rows before repopulating so
                -- the toggle never maps a cursor to a tool call that has moved.
                for row in pairs(line_map) do
                    line_map[row] = nil
                end
                -- Likewise reset the agent-prose row list (markdown regions).
                for i = #agent_rows, 1, -1 do
                    agent_rows[i] = nil
                end
                -- And the diff-code row list (diff syntax-highlight regions).
                for i = #diff_rows, 1, -1 do
                    diff_rows[i] = nil
                end

                -- Render the transcript in timeline order. Tool calls appear as
                -- `tool_call` markers at the point they occurred; their data is
                -- looked up in the keyed `tool_calls` table so live updates show.
                for _, entry in ipairs(entries) do
                    if entry.kind == "tool_call" then
                        local tc = tool_calls[entry.tool_call_id]
                        if tc then
                            local effective_status = (
                                awaiting_id == entry.tool_call_id
                            )
                                    and "awaiting_permission"
                                or (tc.status or "pending")
                            append_tool_call(
                                out,
                                tc,
                                expanded[entry.tool_call_id] == true,
                                line_map,
                                effective_status,
                                diff_rows,
                                show_diffs
                            )
                        end
                    elseif entry.kind == "thought" then
                        -- thoughts only render when the toggle is on, as a
                        -- set-apart [thinking] block
                        if show_thoughts then
                            append_thought_block(out, entry)
                        end
                    elseif entry.kind == "user" then
                        -- user messages render as a set-apart, bg-highlighted
                        -- block so the user's own prompts stand out from replies
                        append_user_block(out, entry)
                    elseif entry.kind == "agent" then
                        -- Agent prose is rendered FLUSH-LEFT (no marker/indent)
                        -- so markdown block elements (headings, lists, fenced
                        -- code) parse at column 0. Each row is recorded for the
                        -- markdown treesitter region (see _refresh_markdown).
                        --
                        -- When conceal_markdown is on, GFM tables are column-
                        -- aligned (pure text transform, valid markdown out) so
                        -- Claude's ragged tables stay readable. Line COUNT is
                        -- unchanged by alignment, so agent_rows tracking is intact.
                        local agent_lines = vim.split(entry.text, "\n")
                        if conceal_markdown then
                            -- conceal=true: measure cell widths by VISIBLE width so
                            -- columns align to what the user sees once markdown
                            -- markers (**, `, _) inside cells are concealed.
                            agent_lines = MarkdownTable.format_lines(agent_lines, true)
                        end
                        for _, text in ipairs(agent_lines) do
                            out[#out + 1] = hl_line(text, ENTRY_HL.agent or "Normal")
                            agent_rows[#agent_rows + 1] = #out - 1
                        end
                    else
                        local prefix = ENTRY_PREFIX[entry.kind] or ""
                        local hl = ENTRY_HL[entry.kind] or "Normal"
                        for i, text in ipairs(vim.split(entry.text, "\n")) do
                            -- only the first line of an entry carries the marker
                            out[#out + 1] =
                                hl_line((i == 1 and prefix or "  ") .. text, hl)
                        end
                    end
                end

                -- Queued prompts (held while a turn is in flight) render after
                -- the timeline, dimmed with a marker, so the user sees what will
                -- be sent automatically when the current turn ends.
                for _, text in ipairs(queued) do
                    for i, line in ipairs(vim.split(text, "\n")) do
                        out[#out + 1] = hl_line(
                            (i == 1 and "⏳ " or "  ") .. line,
                            "@comment"
                        )
                    end
                end

                if #out == 0 then
                    return empty_transcript_lines()
                end

                return out
            end
        )
        :debounce(TRANSCRIPT_DEBOUNCE_MS)
        -- Synchronous seed: a signal mutation can race component mount, and a
        -- paragraph with nil lines crashes nui's redraw (ipairs(nil)).
        -- start_with guarantees the binding always has lines at mount.
        :start_with(empty_transcript_lines())
end

--- Session metadata block (provider, agent, model, mode). Header comes from
--- the sidebar's border label.
--- @param store agentic.reactive.SessionStore
--- @return agentic.reactive.SignalValue lines SignalValue producing a string
local function session_lines(store)
    return store.signal.meta
        :map(function(meta)
            if not meta or vim.tbl_isempty(meta) then
                return "(connecting…)"
            end
            local out = {}
            if meta.provider then
                table.insert(out, "Provider: " .. meta.provider)
            end
            if meta.agent then
                table.insert(out, "Agent: " .. meta.agent)
            end
            if meta.model then
                table.insert(out, "Model: " .. meta.model)
            end
            if meta.mode then
                table.insert(out, "Mode: " .. meta.mode)
            end
            return table.concat(out, "\n")
        end)
        :start_with("(connecting…)")
end

--- The status line ("thinking…", "generating…", idle shows nothing).
--- @param store agentic.reactive.SessionStore
--- @return agentic.reactive.SignalValue lines SignalValue producing a string
local function status_line(store)
    return store.signal.status
        :map(function(status)
            if status == "idle" then
                return ""
            end
            return "  ⟳ " .. status .. "…"
        end)
        :start_with("")
end

--- The rotating hint block. Wraps in its window (the hint component sets wrap)
--- and the box is `size`-fixed, so the sentence shows across a few rows. Header
--- comes from the sidebar's border label.
--- @param store agentic.reactive.SessionStore
--- @return agentic.reactive.SignalValue lines SignalValue producing a string
local function hint_lines(store)
    -- Seed start_with from the store's current hint (set at construction) so the
    -- Hint box is populated at mount, not blank until the first rotation.
    return store.signal.hint
        :map(function(hint)
            return hint or ""
        end)
        :start_with(store.signal.hint:get_value() or "")
end

--- The plan/tasks block. Returns NuiLine[] (not a plain string) so COMPLETED
--- tasks render struck-through + dimmed (TASK_DONE_HL) while pending/in_progress
--- stay plain. Header comes from the sidebar's border label.
--- @param store agentic.reactive.SessionStore
--- @return agentic.reactive.SignalValue lines SignalValue producing NuiLine[]
local function plan_lines(store)
    return store.signal.plan
        :map(function(entries)
            if not entries or #entries == 0 then
                return { hl_line("(no tasks)", "@comment") }
            end
            local out = {}
            for _, e in ipairs(entries) do
                local icon = STATUS_ICON[e.status] or "○"
                local text = icon .. " " .. (e.content or "")
                -- Completed tasks are dimmed + struck through; the icon goes in
                -- the same group so the whole line reads as "done".
                local hl = (e.status == "completed") and TASK_DONE_HL or "Normal"
                out[#out + 1] = hl_line(text, hl)
            end
            return out
        end)
        :start_with({ hl_line("(no tasks)", "@comment") })
end

--- The permission block. Always shows the active permission MODE (so the user
--- can see whether requests are auto-allowed, and toggle it with ;;p); plus the
--- HEAD request's tool + options when one is pending, with a "1 of N" line when
--- more are queued (see the queue-pattern note in session_store.lua). Header
--- label comes from the sidebar border.
--- @param store agentic.reactive.SessionStore
--- @return agentic.reactive.SignalValue lines SignalValue producing a string
local function permission_lines(store)
    local SessionStore = require("agentic.reactive.session_store")
    return store.signal.permission
        :combine_latest(
            store.signal.permission_count,
            store.signal.permission_mode,
            function(perm, count, mode)
                local out = {
                    "Mode: " .. (SessionStore.PERMISSION_MODE_LABEL[mode] or mode)
                        .. "  (;;p)",
                }
                if not perm then
                    return table.concat(out, "\n")
                end
                if (count or 1) > 1 then
                    table.insert(out, string.format("(1 of %d pending)", count))
                end
                local tc = perm.request.toolCall
                table.insert(out, tc.title or tc.toolCallId or "tool call")
                for i, opt in ipairs(perm.request.options) do
                    table.insert(out, string.format("[%d] %s", i, opt.name))
                end
                return table.concat(out, "\n")
            end
        )
        :start_with("Mode: " .. SessionStore.PERMISSION_MODE_LABEL.normal .. "  (;;p)")
end

--- Coalesce a sorted list of 0-based rows into contiguous [start, end] runs.
--- Markdown is block-structured: a heading/list/fenced-code block must be parsed
--- as ONE multi-line range or the parser squashes disjoint single-line ranges
--- into one document and a heading "bleeds" onto following lines. So contiguous
--- agent rows become a single region.
--- @param rows integer[] sorted, 0-based
--- @return integer[][] list of { start_row, end_row }
local function coalesce_rows(rows)
    local runs = {}
    local i = 1
    while i <= #rows do
        local start_row = rows[i]
        local end_row = start_row
        while i + 1 <= #rows and rows[i + 1] == end_row + 1 do
            i = i + 1
            end_row = rows[i]
        end
        runs[#runs + 1] = { start_row, end_row }
        i = i + 1
    end
    return runs
end

--- Highlight a contiguous buffer region [start_row, end_row] (0-based,
--- inclusive) with treesitter, crash-safely: extract its text, parse with a
--- DETACHED string parser (no buffer attachment, no persistent highlighter),
--- and place highlight extmarks in MARKDOWN_NS, offset back to buffer rows.
--- Clears the namespace over the region first so a re-highlight never stacks
--- duplicate marks. Walks every tree (the language + any injected children),
--- layering priority by depth.
---
--- `col_offset` shifts every extmark's columns right — used for diff code lines,
--- where the buffer line has a gutter prefix (e.g. "    +") but only the code
--- after it was parsed. `language` defaults to markdown (the agent-prose caller).
--- @param buf integer transcript buffer
--- @param start_row integer 0-based inclusive
--- @param end_row integer 0-based inclusive
--- @param language string|nil treesitter language (default "markdown")
--- @param col_offset integer|nil columns to shift extmarks right (default 0)
--- @param conceal boolean|nil when true, hide markdown markers (**, `, _, #) via
---  conceal extmarks on @conceal captures (needs conceallevel>=2 on the window).
local function highlight_region(buf, start_row, end_row, language, col_offset, conceal)
    language = language or "markdown"
    col_offset = col_offset or 0

    local raw_lines = vim.api.nvim_buf_get_lines(buf, start_row, end_row + 1, false)
    -- When col_offset is set, the gutter prefix is identical on every line and
    -- must be stripped before parsing so the code parses at column 0.
    if col_offset > 0 then
        for i, l in ipairs(raw_lines) do
            raw_lines[i] = l:sub(col_offset + 1)
        end
    end
    local text = table.concat(raw_lines, "\n")
    if text == "" then
        return
    end

    local ok, parser = pcall(vim.treesitter.get_string_parser, text, language)
    if not ok or not parser then
        return
    end
    pcall(parser.parse, parser, true)

    -- Re-highlight is idempotent: drop this region's prior marks before placing.
    vim.api.nvim_buf_clear_namespace(buf, MARKDOWN_NS, start_row, end_row + 1)

    -- Replicate nvim's own treesitter highlighter ordering so overlapping captures
    -- resolve EXACTLY as in a normal markdown buffer. The highlighter places marks
    -- with priority + an incrementing `_subpriority`, so a capture iterated LATER
    -- wins its cell over an earlier one of equal priority (e.g. @markup.heading.marker
    -- over @markup.heading.1 on the `#`). Our marks are PERSISTENT (not ephemeral),
    -- so without an explicit subpriority they tie-break by extmark id — which our
    -- clear+re-place-per-refresh churn reassigns unpredictably, causing the
    -- non-deterministic "heading.1 overrides the marker" we saw. An incrementing
    -- _subpriority in iteration order removes that dependence on id entirely.
    -- (See nvim runtime lua/vim/treesitter/highlighter.lua: _subpriority.)
    local subpriority = 0
    parser:for_each_tree(function(tstree, langtree)
        local lang = langtree:lang()
        local query = vim.treesitter.query.get(lang, "highlights")
        if not query then
            return
        end
        -- Deeper language layers (injected inline/code) sit above the block layer.
        local base = MARKDOWN_BASE_PRIORITY + (MARKDOWN_LANG_DEPTH[lang] or 2) * 1000
        local root = tstree:root()
        -- Line texts of the parsed region, for clamping multi-row captures below.
        local region_lines = vim.split(text, "\n")
        for id, node in query:iter_captures(root, text, 0, -1) do
            local name = query.captures[id]
            local sr, sc, er, ec = node:range()
            subpriority = subpriority + 1
            -- ENCODE "later capture wins" VIA PRIORITY. nvim's own highlighter
            -- resolves overlapping captures so the one emitted LATER by the query
            -- wins (e.g. @markup.heading.marker over @markup.heading.1 on the `#`).
            -- It does this with ephemeral extmarks + an internal _subpriority, which
            -- does NOT reliably carry over to our PERSISTENT extmarks (verified: at
            -- equal priority our marks tie-break by extmark id, which our
            -- clear+re-place churn reorders — giving the wrong, non-deterministic
            -- winner). Priority is the only DOCUMENTED, reliable lever ("highest
            -- priority drawn last"), so we make priority strictly increase in
            -- emission order: a later capture always outranks the earlier ones it
            -- overlaps. This reproduces canonical "last wins" deterministically.
            local priority = base + subpriority
            -- CLAMP multi-row captures to their start line so a heading body
            -- highlight can't bleed onto the next line (it spans to next-row col 0
            -- when a body line follows).
            if er > sr then
                er = sr
                ec = #(region_lines[sr + 1] or "")
            end
            -- SUPPRESS injected-language captures on a code FENCE line. The
            -- markdown injection range for a fenced block can include the closing
            -- ``` line, so the embedded language parses the fence as code (e.g.
            -- python reads ``` as an unterminated string → @string.python on the
            -- fence). Markdown's own @markup.raw.delimiter should own the fence, so
            -- drop any non-markdown capture landing on a fence row.
            local is_injected = lang ~= "markdown" and lang ~= "markdown_inline"
            if is_injected then
                local line_text = region_lines[sr + 1] or ""
                if line_text:match("^%s*```") or line_text:match("^%s*~~~") then
                    goto continue
                end
            end
            if name:find("^conceal") then
                -- @conceal marks the syntax markers (**, `, _, #). Hide them with
                -- a conceal extmark when the toggle is on; otherwise ignore (they
                -- carry no visible styling of their own).
                if conceal then
                    pcall(vim.api.nvim_buf_set_extmark, buf, MARKDOWN_NS, start_row + sr, sc + col_offset, {
                        end_row = start_row + er,
                        end_col = ec + col_offset,
                        conceal = "",
                        priority = priority,
                    })
                end
            elseif not (name:find("^spell") or name:find("^nospell")) then
                -- @spell/@nospell are not visible styling here; skip them so they
                -- don't bloat the extmark count.
                pcall(vim.api.nvim_buf_set_extmark, buf, MARKDOWN_NS, start_row + sr, sc + col_offset, {
                    end_row = start_row + er,
                    end_col = ec + col_offset,
                    hl_group = "@" .. name .. "." .. lang,
                    priority = priority,
                })
            end
            ::continue::
        end
    end)
end

--- The main column: conversation transcript, status line, and prompt input.
--- @return table component
function View:_main_column()
    local store = self._store
    local on_submit = self._on_submit
    local on_steer = self._on_steer

    -- flex = 1 fills whatever the fixed-size sidebar leaves (see _sidebar_width).
    return n.rows(
        { flex = 1 },
        n.paragraph({
            id = "transcript",
            flex = 1,
            -- No trailing-space fill: the bg is painted by winhighlight (below),
            -- not padding, and padded lines wrap into spurious blank rows when the
            -- window shrinks (on_update doesn't re-run on a pure resize). Without
            -- fill, line length is width-independent so `wrap` reflows live. See
            -- the fill adaptation in nui-components/paragraph.lua.
            fill = false,
            lines = transcript_lines(
                store,
                self._ui,
                self._transcript_line_map,
                self._agent_rows,
                self._diff_rows
            ),
            -- focusable so <Tab>/<S-Tab> can navigate between the
            -- transcript and the prompt (nui-components' built-in cycle).
            is_focusable = true,
            -- No border (saves 2 rows + 2 cols and a redundant "Agentic" label);
            -- a darker background delimits the transcript instead. winhighlight
            -- maps the float's Normal (and its edges) to the panel-bg group.
            border_style = "none",
            window = {
                highlight = {
                    Normal = TRANSCRIPT_BG_HL,
                    FloatBorder = TRANSCRIPT_BG_HL,
                    NormalFloat = TRANSCRIPT_BG_HL,
                },
            },
            -- No prepare_lines padding needed: our nui-components paragraph patch
            -- truncates the buffer to the rendered line count, so shrinking
            -- content (collapsing a tool call, hiding thoughts) no longer leaves
            -- stale trailing lines. See paragraph.lua on_update.
        }),
        n.paragraph({
            id = "status",
            size = 1,
            lines = status_line(store),
            is_focusable = false,
        }),
        -- text_input (not prompt): prompt hard-forces max_lines=1, so a
        -- growing multiline field needs text_input. No placeholder prop —
        -- it would render as inline virtual text, which we don't want.
        -- Submit keys: <CR> in NORMAL mode, or <C-s> in either mode (queues
        -- mid-turn). <C-x> steers: interrupt the current turn and send now.
        -- Insert-mode <CR> stays a newline so multiline entry is unhindered.
        n.text_input({
            id = "prompt",
            size = 3,
            autoresize = true,
            max_lines = 10,
            border_label = "Prompt",
            is_focusable = true,
            -- Seed the border highlight (FloatBorder → the normal-mode group) so
            -- the prompt window starts WITH a winhighlight. nui's
            -- Border:set_highlight parses the existing winhighlight, which crashes
            -- on nil — so the border must be seeded here for the mode-driven
            -- recolour (_apply_prompt_border) to work. Also sets the initial colour.
            window = {
                highlight = {
                    FloatBorder = PROMPT_BORDER_HL.normal,
                },
            },
            mappings = function(component)
                -- Send the prompt's value via `action` (submit or steer), then
                -- clear the buffer. The value is buffer-backed (an on_lines
                -- listener syncs buffer -> value), so emptying it clears both.
                local function send_with(action)
                    local value = component:get_current_value()
                    if not value or value == "" then
                        return
                    end
                    action(value)
                    if component.bufnr
                        and vim.api.nvim_buf_is_valid(component.bufnr)
                    then
                        vim.api.nvim_buf_set_lines(
                            component.bufnr,
                            0,
                            -1,
                            false,
                            { "" }
                        )
                    end
                end

                return {
                    {
                        mode = { "n" },
                        key = "<CR>",
                        handler = function()
                            send_with(on_submit)
                        end,
                    },
                    {
                        mode = { "i", "n" },
                        key = "<C-s>",
                        handler = function()
                            send_with(on_submit)
                        end,
                    },
                    {
                        mode = { "i", "n" },
                        key = "<C-x>",
                        handler = function()
                            send_with(on_steer)
                        end,
                    },
                }
            end,
        })
    )
end

--- The right metadata sidebar (OpenCode-style): session info, a thoughts
--- toggle, tasks/plan, and permission prompts. Read-only except the toggle,
--- which is focusable (<Tab>) and flips with <CR>/<Space>.
--- @return table component
--- Sidebar width in columns: a fraction of the panel width clamped to the
--- configured [min, max]. nui-components has no min/max, so we resolve to a
--- fixed `size` and let the main column flex into the remaining space. Clamped
--- so it can never exceed the panel (leaving at least a usable main column).
--- @return integer width
function View:_sidebar_width()
    local desired = math.floor(self._width * SIDEBAR_DEFAULT_RATIO)
    local clamped =
        math.max(self._sidebar_min_width, math.min(self._sidebar_max_width, desired))
    -- Never starve the main column: cap the sidebar at half the panel.
    return math.min(clamped, math.floor(self._width / 2))
end

function View:_sidebar()
    local store = self._store
    local ui = self._ui

    return n.rows(
        { size = self:_sidebar_width() },
        n.paragraph({
            id = "session",
            -- Grows to fit however many metadata lines are present (max 4 +
            -- border). Provider/agent/model/mode.
            size = store.signal.meta:map(function(meta)
                local n_lines = 0
                for _ in pairs(meta or {}) do
                    n_lines = n_lines + 1
                end
                -- session_id is stored but not displayed; clamp to shown fields
                return math.min(math.max(n_lines, 1), 4) + 2
            end):start_with(3),
            lines = session_lines(store),
            is_focusable = false,
            border_label = "Session",
        }),
        n.checkbox({
            id = "toggle_thoughts",
            size = 1,
            label = "Show thinking",
            -- Two-way bind to the UI signal: the checkbox reflects it and
            -- on_change writes it, so the transcript filter reacts live.
            value = ui.show_thoughts,
            on_change = function(checked)
                ui.show_thoughts = checked
            end,
            -- Not focusable: <Tab> should cycle only transcript <-> prompt. The
            -- checkbox stays a live indicator; toggle it with ;;t (and ;;d/;;f).
            is_focusable = false,
        }),
        n.checkbox({
            id = "toggle_diffs",
            size = 1,
            label = "Show edit diffs",
            -- Two-way bound like show_thoughts; gates edit diff previews in the
            -- transcript (see append_tool_call). Toggle with ;;d.
            value = ui.show_diffs,
            on_change = function(checked)
                ui.show_diffs = checked
            end,
            is_focusable = false,
        }),
        n.checkbox({
            id = "toggle_conceal",
            size = 1,
            label = "Prettify markdown",
            -- Two-way bound; hides markdown markers (**, `, _, #) AND column-aligns
            -- GFM tables in agent prose. A change re-renders the transcript (it's a
            -- combine_latest input) and re-runs the conceal pass (_setup_conceal). ;;c.
            value = ui.conceal_markdown,
            on_change = function(checked)
                ui.conceal_markdown = checked
            end,
            is_focusable = false,
        }),
        n.checkbox({
            id = "toggle_follow",
            size = 1,
            label = "Follow streaming",
            -- When on, the transcript auto-scrolls to the bottom as content
            -- streams in (see _maybe_follow). Two-way bound like show_thoughts.
            value = ui.follow,
            on_change = function(checked)
                ui.follow = checked
            end,
            -- Not focusable (see toggle_thoughts); toggle with ;;f.
            is_focusable = false,
        }),
        n.paragraph({
            id = "hint",
            -- Wraps (wrap set at mount); no fill so a resize doesn't leave
            -- stale-width padding that wraps into blank rows (see transcript).
            fill = false,
            -- Fixed-height strip above Tasks. A hint is one sentence that wraps
            -- (wrap set on this window at render) across ~2 rows; size = 4 =
            -- border + 2 content rows. Relies on our nui-components Size patch
            -- that honours fixed `size` for leaf paragraphs (upstream ignores it
            -- in favour of content height — see size.lua).
            size = 4,
            lines = hint_lines(store),
            is_focusable = false,
            border_label = "Hint",
        }),
        n.paragraph({
            id = "plan",
            flex = 1,
            lines = plan_lines(store),
            is_focusable = false,
            border_label = "Tasks",
        }),
        n.paragraph({
            id = "permission",
            -- Always shows the mode line (+border); grows to fit the active
            -- prompt's options when one is pending, then collapses back so Tasks
            -- reclaims the space. +1 over the prompt count vs. before to account
            -- for the always-present mode line.
            size = store.signal.permission:map(function(perm)
                if not perm then
                    return 3 -- border + the mode line
                end
                return #perm.request.options + 5
            end):start_with(3),
            lines = permission_lines(store),
            is_focusable = false,
            border_label = "Permissions",
        })
    )
end

--- Build the component tree bound to the store's signals.
--- Two-column layout: main conversation column (left) + metadata sidebar (right).
--- @return fun(): table body
function View:_body()
    return function()
        return n.columns(self:_main_column(), self:_sidebar())
    end
end

--- Size the docked float to fit inside the current split window. One column
--- narrower than the split so the center-anchored float never crosses the
--- window separator (see the create_renderer comment).
---
--- PANEL_MIN_WIDTH is a hard floor for BOTH the split and the float, kept in
--- sync: below it nui's border-label truncation crashes (truncate_nui_line
--- indexes a nil `last_part`). If a drag took the split below the floor, the
--- split is pushed back up first — flooring only the float would let the
--- center-anchored float overflow its split and spill over the editor.
function View:_sync_size()
    if not (self._split_win and vim.api.nvim_win_is_valid(self._split_win)) then
        return
    end

    -- Enforce the floor on the SPLIT itself so the editor reflows around a
    -- panel that won't shrink past the minimum, keeping split and float aligned.
    local split_width = vim.api.nvim_win_get_width(self._split_win)
    if split_width < PANEL_MIN_WIDTH + 1 then
        vim.api.nvim_win_set_width(self._split_win, PANEL_MIN_WIDTH + 1)
        split_width = PANEL_MIN_WIDTH + 1
    end

    local width = split_width - 1
    local height = vim.api.nvim_win_get_height(self._split_win)

    -- Too short to contain the stacked floats: hide them so they don't overflow
    -- the split and render over adjacent windows. Re-shown once there's room.
    if height < PANEL_MIN_HEIGHT then
        self:_set_floats_hidden(true)
        self._floats_hidden = true
        return
    end
    if self._floats_hidden then
        self:_set_floats_hidden(false)
        self._floats_hidden = false
    end

    -- Always issue the relayout — do NOT short-circuit on a width/height memo.
    -- A memo that records "set_size was called" lies: rapid resizes (esp. with
    -- wrapped content) outpace nui's own 60ms-debounced redraw, so the memo
    -- could mark a size "synced" while nui's layout was still behind, leaving
    -- the transcript stuck at a stale width that only close/reopen fixed. The
    -- lag this guard once prevented is already handled by _schedule_sync_size's
    -- debounce (coalesces a drag's burst) + nui's internal redraw debounce.
    self._renderer:set_size({ width = width, height = height })
end

--- Hide or show every component float of this panel via the window `hide`
--- config (Neovim 0.11+). Used when the split is too short to contain the
--- floats (they would otherwise overflow into neighbouring windows). Enumerates
--- the renderer's component tree generically, like _owns_window.
--- @param hidden boolean
function View:_set_floats_hidden(hidden)
    local tree = self._renderer:get_component_tree()
    local root = tree and tree[1]
    if not root then
        return
    end

    local function apply(winid)
        if winid and vim.api.nvim_win_is_valid(winid) then
            pcall(vim.api.nvim_win_set_config, winid, { hide = hidden })
        end
    end

    apply(root.winid)
    for _, component in ipairs(root:get_flatten_children()) do
        apply(component.winid)
    end
end

--- Debounced _sync_size for resize autocmds. A window drag emits a burst of
--- WinResized events; coalesce them into one relayout after motion settles so
--- shrinking the split doesn't stutter. Render-time sizing stays synchronous.
function View:_schedule_sync_size()
    if self._sync_timer then
        self._sync_timer:stop()
    end
    self._sync_timer = vim.defer_fn(function()
        self._sync_timer = nil
        if not self._closing then
            self:_sync_size()
        end
    end, 30)
end

--- Open the panel: a real right-side vsplit with the reactive float docked over
--- it. The editor reflows like a true split; resize/close stay in sync.
function View:render()
    self._origin_win = vim.api.nvim_get_current_win()

    -- A real vsplit is what makes the rest of the editor reflow. The float is
    -- rendered relative to this window and tracks its geometry.
    vim.cmd("botright vsplit")
    self._split_win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_width(self._split_win, self._width)

    -- Scratch buffer to hold the split; the float's component buffers sit over it.
    local scratch = vim.api.nvim_create_buf(false, true)
    vim.bo[scratch].bufhidden = "wipe"
    vim.api.nvim_win_set_buf(self._split_win, scratch)

    self._renderer:render(self:_body())
    self:_sync_size()

    -- Panel keymaps, all under the `;;` (leader-leader) chord to keep AI
    -- bindings grouped. (`za`/`zR`/`zM`/<C-c> are the familiar exceptions.)
    local mappings = {
        {
            mode = { "n" },
            key = ";;t",
            handler = function()
                -- Toggle thinking, preserving the reading position (a naive flip
                -- would jump the cursor/scroll on a long transcript — see
                -- _toggle_preserving_view).
                self:_toggle_preserving_view("show_thoughts")
            end,
        },
        {
            mode = { "n" },
            key = ";;d",
            handler = function()
                -- Toggle edit diffs, preserving the reading position.
                self:_toggle_preserving_view("show_diffs")
            end,
        },
        {
            mode = { "n" },
            key = ";;c",
            handler = function()
                -- Toggle markdown conceal. No position preservation needed:
                -- conceal hides chars WITHIN lines, so line counts don't change.
                -- The _setup_conceal subscription re-runs the markdown pass.
                local sv = self._ui.conceal_markdown --[[@as agentic.reactive.SignalValue]]
                self._ui.conceal_markdown = not sv:get_value()
            end,
        },
        {
            mode = { "n" },
            key = ";;f",
            handler = function()
                -- Toggle "Follow streaming"; flipping it on jumps to the bottom.
                local sv = self._ui.follow --[[@as agentic.reactive.SignalValue]]
                local now = not sv:get_value()
                self._ui.follow = now
                if now then
                    self:_maybe_follow()
                end
            end,
        },
        -- Tool-call folds are store state, not Neovim folds (the transcript
        -- buffer is rewritten on every render, which would lose native folds).
        -- za toggles the call under the cursor; zR/zM expand/contract all —
        -- the familiar fold keys, re-bound to store mutations.
        {
            mode = { "n" },
            key = "za",
            handler = function()
                self:_toggle_tool_call_under_cursor()
            end,
        },
        {
            mode = { "n" },
            key = "zR",
            handler = function()
                self._store:set_all_expanded(true)
            end,
        },
        {
            mode = { "n" },
            key = "zM",
            handler = function()
                self._store:set_all_expanded(false)
            end,
        },
        -- Explicitly cancel the in-flight turn (stop the agent). Distinct from
        -- steer (<C-x> in the prompt), which cancels AND resends a new prompt.
        {
            mode = { "n" },
            key = "<C-c>",
            handler = function()
                self._on_cancel()
            end,
        },
        -- Show the session-restore picker. `;;r` chord matches `;;t` (thoughts).
        {
            mode = { "n" },
            key = ";;r",
            handler = function()
                self._on_restore()
            end,
        },
        -- Model / mode pickers. `;;m` model, `;;M` mode.
        {
            mode = { "n" },
            key = ";;m",
            handler = function()
                self._on_pick_model()
            end,
        },
        {
            mode = { "n" },
            key = ";;M",
            handler = function()
                self._on_pick_mode()
            end,
        },
        -- Cycle the permission mode (Normal → Auto → Allow-edits). Shown in the
        -- Permissions sidebar block; governs whether requests are auto-allowed.
        {
            mode = { "n" },
            key = ";;p",
            handler = function()
                self._on_cycle_permission_mode()
            end,
        },
    }

    -- <C-w> window motions from inside the panel. The component floats aren't in
    -- the real window tree, so Neovim can't resolve a direction from them and
    -- <C-w>k/j/l jump arbitrarily. Resolve the motion AS IF standing in the
    -- backing split window (which IS in the tree, with correct neighbours) and
    -- focus that target — so <C-w>h/j/k/l behave exactly like they would from
    -- the split. (<Tab>/<S-Tab> still cycle components within the panel.)
    for _, dir in ipairs({ "h", "j", "k", "l" }) do
        table.insert(mappings, {
            mode = { "n" },
            key = "<C-w>" .. dir,
            handler = function()
                self:_window_move(dir)
            end,
        })
    end

    -- Permission response: `;;1`..`;;9` select the matching option from the
    -- pending permission, numbered as shown in the sidebar's Permissions block.
    -- The controller resolves the index against the live request's options.
    for i = 1, 9 do
        table.insert(mappings, {
            mode = { "n" },
            key = ";;" .. i,
            handler = function()
                self._on_permission(i)
            end,
        })
    end

    self._renderer:add_mappings(mappings)

    -- Focus the prompt so the cursor lands in the input, not the empty split
    -- scratch window behind the float. Deferred: components mount on schedule.
    vim.schedule(function()
        -- The view may have been closed between render() and this scheduled
        -- callback (rapid toggle, tab close). Bail so we don't touch torn-down
        -- component windows. (Inner ops also guard validity as a backstop.)
        if self._closing then
            return
        end

        self:_focus_prompt()

        -- Wrap long transcript lines (agent prose, wide tool output) instead of
        -- letting them run off-screen. `[0]` is the setlocal sentinel so the
        -- option doesn't leak to buffers that later cohabit the window (AGENTS.md
        -- window-local rule). linebreak wraps at word boundaries for prose.
        local transcript = self._renderer:get_component_by_id("transcript")
        if transcript and transcript.winid
            and vim.api.nvim_win_is_valid(transcript.winid)
        then
            vim.wo[transcript.winid][0].wrap = true
            vim.wo[transcript.winid][0].linebreak = true
            -- conceallevel 2 hides markdown markers carrying a conceal extmark
            -- (set by the markdown pass when conceal_markdown is on). concealcursor
            -- "nvic" keeps them hidden even on the cursor's line — the transcript
            -- cursor isn't the user's focus (they're in the prompt), so revealing
            -- on the cursor line would just show stray markers mid-conversation.
            vim.wo[transcript.winid][0].conceallevel = 2
            vim.wo[transcript.winid][0].concealcursor = "nvic"
            self:_harden_transcript_buffer(transcript.bufnr)
            self:_setup_follow()
            self:_setup_conceal()
            -- Highlight whatever markdown / diff code is already on screen (e.g.
            -- a restored session renders its full transcript before streaming).
            self:_refresh_markdown()
            self:_refresh_diffs()
        end

        -- Hints are full sentences in a narrow sidebar; wrap so they're legible.
        local hint = self._renderer:get_component_by_id("hint")
        if hint and hint.winid and vim.api.nvim_win_is_valid(hint.winid) then
            vim.wo[hint.winid][0].wrap = true
            vim.wo[hint.winid][0].linebreak = true
        end

        -- Slash-command completion on the prompt buffer.
        local prompt = self._renderer:get_component_by_id("prompt")
        if prompt and prompt.bufnr then
            self:_setup_prompt_completion(prompt.bufnr)
        end

        -- Colour the prompt border by permission mode, and keep it in sync.
        self:_apply_prompt_border(self._store:get_permission_mode())
        self:_setup_prompt_border()
    end)

    -- Float closed on its own (e.g. <Esc> close keymap) → close the split too,
    -- so the docked window never lingers empty. close()'s _closing guard makes
    -- the renderer:close() → on_unmount → close() path safe against recursion.
    self._renderer:on_unmount(function()
        self:close()
    end)

    self._augroup =
        vim.api.nvim_create_augroup(
            "AgenticReactiveView" .. self._id,
            { clear = true }
        )

    -- Whole-editor resize (terminal size change) → re-fit (debounced).
    vim.api.nvim_create_autocmd("VimResized", {
        group = self._augroup,
        callback = function()
            self:_schedule_sync_size()
        end,
    })

    -- Per-window resize (<C-w>>, <C-w>=, mouse-drag, sibling split open/close)
    -- does NOT fire VimResized. WinResized reports the affected windows in
    -- v:event.windows; re-fit only when our split is among them. Debounced: a
    -- drag fires a burst of these, and each full relayout is what caused lag.
    vim.api.nvim_create_autocmd("WinResized", {
        group = self._augroup,
        callback = function()
            local windows = vim.v.event.windows or {}
            for _, win in ipairs(windows) do
                if win == self._split_win then
                    self:_schedule_sync_size()
                    return
                end
            end
        end,
    })

    -- Scrolling the transcript into not-yet-highlighted territory: re-fire the
    -- viewport-bounded markdown refresh. Cheap because already-highlighted
    -- regions keep their extmarks (minimal-update patch) — this only colours
    -- newly-revealed prose. Throttled like the streaming path.
    vim.api.nvim_create_autocmd("WinScrolled", {
        group = self._augroup,
        callback = function()
            if self._closing then
                return
            end
            local transcript = self._renderer:get_component_by_id("transcript")
            local winid = transcript and transcript.winid
            -- v:event is keyed by window id; only react to our transcript's scroll.
            if winid and vim.v.event[tostring(winid)] then
                self:_schedule_markdown()
            end
        end,
    })

    -- Tear the whole panel down when the user closes ANY of its windows —
    -- the split itself, or a component window via :q / <C-w>q (which bypass
    -- the renderer's own close path, so on_unmount never fires for them).
    vim.api.nvim_create_autocmd("WinClosed", {
        group = self._augroup,
        callback = function(ev)
            local closed = tonumber(ev.match)
            if not closed then
                return
            end
            if closed == self._split_win or self:_owns_window(closed) then
                -- Defer: closing mid-WinClosed for the same window can error;
                -- schedule the teardown after the current close settles.
                vim.schedule(function()
                    self:close()
                end)
            end
        end,
    })

    -- Safety net: the float components aren't real windows, so <C-w> commands
    -- fall through to the background split scratch window — where Tab and the
    -- panel keymaps are dead. The scratch must be "transparent": never rest on
    -- it. Forward off it DIRECTIONALLY by where focus came from, so leaving the
    -- panel (<C-w>h) isn't yanked back:
    --   * came from a panel component → user is LEAVING → go to the editor.
    --   * came from outside → user is ENTERING → go to the prompt.
    -- (Within the panel, cycle components with <Tab>/<S-Tab>, not <C-w>.)
    vim.api.nvim_create_autocmd("WinEnter", {
        group = self._augroup,
        callback = function()
            if self._closing then
                return
            end
            if vim.api.nvim_get_current_win() ~= self._split_win then
                return
            end

            -- winnr("#") is the window focused before this enter (the source).
            local from = vim.fn.win_getid(vim.fn.winnr("#"))
            local target = self:_split_redirect_target(self:_owns_window(from))

            vim.schedule(function()
                if
                    target == "editor"
                    and self._origin_win
                    and vim.api.nvim_win_is_valid(self._origin_win)
                then
                    vim.api.nvim_set_current_win(self._origin_win)
                else
                    self:_focus_prompt()
                end
            end)
        end,
    })
end

--- Pure decision for the transparent-split safety net: given whether focus
--- arrived from one of the panel's own component windows, return where to
--- forward off the background split. Came-from-component means the user is
--- leaving the panel ("editor"); otherwise they're entering it ("prompt").
--- Extracted so the directional logic is unit-testable without real windows.
--- @param came_from_owned boolean
--- @return "editor" | "prompt" target
function View:_split_redirect_target(came_from_owned)
    if came_from_owned then
        return "editor"
    end
    return "prompt"
end

--- Handle a <C-w>{h,j,k,l} motion from inside the panel by resolving it as if
--- the cursor were in the backing split window. The floats have no position in
--- the real window layout, so a native motion from them is undefined; the split
--- does, so winnr({dir}) evaluated in its context gives the correct neighbour.
--- Focuses that neighbour (or no-ops if the direction has none / is the split).
--- @param dir "h" | "j" | "k" | "l"
function View:_window_move(dir)
    if not (self._split_win and vim.api.nvim_win_is_valid(self._split_win)) then
        return
    end
    -- winnr("{dir}") in the split's context = the window number in that
    -- direction, or the split's own number when there's no neighbour.
    local target_nr = vim.api.nvim_win_call(self._split_win, function()
        return vim.fn.winnr(dir)
    end)
    local target_win = vim.fn.win_getid(target_nr)
    if
        target_win ~= 0
        and target_win ~= self._split_win
        and vim.api.nvim_win_is_valid(target_win)
    then
        vim.api.nvim_set_current_win(target_win)
    end
    -- No neighbour in that direction → stay put (native <C-w> does the same).
end

--- Move focus to the prompt component window, if valid. Shared by the initial
--- focus and the WinEnter safety net.
function View:_focus_prompt()
    if self._closing then
        return
    end
    local prompt = self._renderer:get_component_by_id("prompt")
    if prompt and prompt.winid and vim.api.nvim_win_is_valid(prompt.winid) then
        vim.api.nvim_set_current_win(prompt.winid)
    end
end

--- Subscribe to transcript content so that, when "Follow streaming" is on, the
--- transcript scrolls to the bottom as content streams in. Driven by the same
--- `entries` signal that feeds the transcript; the scroll is scheduled so it
--- runs AFTER the paragraph's (also-scheduled) buffer write.
function View:_setup_follow()
    if self._follow_subscribed then
        return
    end
    self._follow_subscribed = true
    self._store.signal.entries
        :get_observable()
        :subscribe(function()
            -- Defer past the paragraph's own scheduled buffer write + the
            -- transcript binding's debounce (TRANSCRIPT_DEBOUNCE_MS) so we scroll
            -- to the freshly-rendered bottom, not a stale line count. A plain
            -- vim.schedule can run before the write lands. Coalesced via a timer.
            if self._follow_timer then
                self._follow_timer:stop()
            end
            self._follow_timer = vim.defer_fn(function()
                self._follow_timer = nil
                self:_maybe_follow()
            end, TRANSCRIPT_DEBOUNCE_MS + 20)
            -- Re-highlight visible markdown as prose streams in. Throttled and
            -- viewport-bounded (see _refresh_markdown), so it stays sub-ms even
            -- on a thousand-line transcript. Independent of follow: markdown
            -- should update whether or not the view is pinned to the bottom.
            self:_schedule_markdown()
        end)
end

--- Re-run the markdown pass when the conceal toggle flips, so markers appear /
--- disappear immediately. conceal_markdown isn't a transcript-render input (it
--- doesn't change the text, only extmarks), so it needs its own subscription.
--- Idempotent — wired once at mount.
--- @private
function View:_setup_conceal()
    if self._conceal_subscribed then
        return
    end
    self._conceal_subscribed = true
    self._ui.conceal_markdown
        :get_observable()
        :subscribe(function()
            if not self._closing then
                self:_schedule_markdown()
            end
        end)
end

--- Re-highlight the agent-prose markdown that is CURRENTLY VISIBLE (plus a small
--- margin). Crash-safe and scale-safe:
---
---   * Crash-safe: no vim.treesitter.start. Each region is parsed by a DETACHED
---     string parser and we place the extmarks ourselves (highlight_region). The
---     original SIGSEGV was a persistent attached highlighter re-parsing a
---     shrinking buffer with stale included_regions; nothing of that exists here.
---
---   * Scale-safe: sessions reach thousands of lines (1M-token context). We only
---     ever highlight the agent regions intersecting the viewport (+margin), so
---     the per-refresh cost is bounded by WINDOW HEIGHT, not transcript length.
---     This is viable precisely because the minimal-update paragraph patch keeps
---     extmarks on unchanged lines — so a region highlighted once stays
---     highlighted while it scrolls off and back, and we never redo it. A scroll
---     into fresh territory re-fires this via the WinScrolled autocmd.
---
--- Agent rows are rendered flush-left, so block elements (headings/lists/fenced
--- code) parse at column 0. _agent_rows is rebuilt every transcript render.
--- @private
function View:_refresh_markdown()
    if self._closing then
        return
    end
    local transcript = self._renderer:get_component_by_id("transcript")
    if
        not (
            transcript
            and transcript.bufnr
            and vim.api.nvim_buf_is_valid(transcript.bufnr)
            and transcript.winid
            and vim.api.nvim_win_is_valid(transcript.winid)
        )
    then
        return
    end
    local buf = transcript.bufnr
    local win = transcript.winid

    -- Visible row band (0-based, inclusive), padded by the margin and clamped.
    -- getwininfo reads topline/botline WITHOUT entering the window — important so
    -- this hot-path (every streaming frame) doesn't trigger a global-statusline
    -- recompute (the flicker that nvim_win_call caused). See _maybe_follow.
    local line_count = vim.api.nvim_buf_line_count(buf)
    local info = vim.fn.getwininfo(win)[1]
    if not info then
        return
    end

    -- Drop extmarks stranded PAST the buffer end. When content shrinks (hiding
    -- thoughts/diffs, collapsing a tool call), nvim_buf_set_lines truncation
    -- collapses extmarks on deleted lines onto the last line instead of removing
    -- them — they'd otherwise accumulate and mis-highlight if the buffer regrew.
    -- Cheap and runs before both highlight passes (markdown then diffs).
    vim.api.nvim_buf_clear_namespace(buf, MARKDOWN_NS, line_count, -1)

    local view_top = math.max(0, info.topline - 1 - MARKDOWN_VIEWPORT_MARGIN)
    local view_bot = math.min(line_count - 1, info.botline - 1 + MARKDOWN_VIEWPORT_MARGIN)

    -- Agent rows within the visible band, coalesced into contiguous regions so
    -- block markdown isn't squashed. A region is highlighted whole if ANY of it
    -- is visible (it was added to `rows` only for its visible portion, but
    -- coalescing reconnects a run that straddles the band edge — acceptable: the
    -- margin already over-covers, and a region is at most a single agent reply).
    local rows = {}
    for _, r in ipairs(self._agent_rows) do
        if r >= view_top and r <= view_bot and r < line_count then
            rows[#rows + 1] = r
        end
    end
    if #rows == 0 then
        return
    end
    table.sort(rows)

    local conceal = self._ui.conceal_markdown:get_value()
    for _, run in ipairs(coalesce_rows(rows)) do
        highlight_region(buf, run[1], run[2], "markdown", 0, conceal)
    end
end

--- Syntax-highlight the diff CODE lines currently visible (+ margin). Unlike
--- markdown, diff lines are INTERLEAVED (+/-/context), so they can't be parsed
--- as one block — each line is highlighted individually via a detached parser
--- in its file's language, at DIFF_CODE_COL_OFFSET (past the indent + gutter).
--- The Diff* line highlight supplies the background; this layers syntax fg above
--- it (priorities compose). Viewport-bounded and crash-safe, like _refresh_markdown.
--- @private
function View:_refresh_diffs()
    if self._closing then
        return
    end
    local transcript = self._renderer:get_component_by_id("transcript")
    if
        not (
            transcript
            and transcript.bufnr
            and vim.api.nvim_buf_is_valid(transcript.bufnr)
            and transcript.winid
            and vim.api.nvim_win_is_valid(transcript.winid)
        )
    then
        return
    end
    local buf = transcript.bufnr
    local win = transcript.winid

    -- Viewport band via getwininfo (no window-enter, no statusline flicker).
    local line_count = vim.api.nvim_buf_line_count(buf)
    local info = vim.fn.getwininfo(win)[1]
    if not info then
        return
    end
    local view_top = math.max(0, info.topline - 1 - MARKDOWN_VIEWPORT_MARGIN)
    local view_bot = math.min(line_count - 1, info.botline - 1 + MARKDOWN_VIEWPORT_MARGIN)

    for _, entry in ipairs(self._diff_rows) do
        local r = entry.row
        if r >= view_top and r <= view_bot and r < line_count then
            -- Single-line region; gutter prefix stripped via the col offset.
            highlight_region(buf, r, r, entry.lang, DIFF_CODE_COL_OFFSET)
        end
    end
end

--- Toggle a view UI signal (show_thoughts / show_diffs) while PRESERVING the
--- reading position. A naive toggle shifts line counts above the viewport, so
--- the cursor's line number points elsewhere — and if the cursor sat on a line
--- that the toggle removes (a thought/diff line), nvim clamps it to the buffer
--- end, dumping the user far from where they were.
---
--- Fix: anchor on STABLE CONTENT, not a line number. Before the toggle, record
--- the text of the first non-blank line at-or-above the viewport top that will
--- SURVIVE the toggle (agent prose, tool-call headers, user messages — never a
--- thought/diff line), plus the cursor's row offset below the viewport top.
--- After the re-render (async — the transcript binding debounces), find that
--- text again and restore topline + cursor offset. Best-effort: if the anchor
--- can't be relocated, leave the view as-is rather than guess.
--- @param key "show_thoughts" | "show_diffs"
function View:_toggle_preserving_view(key)
    local transcript = self._renderer:get_component_by_id("transcript")
    if
        not (
            transcript
            and transcript.winid
            and vim.api.nvim_win_is_valid(transcript.winid)
            and transcript.bufnr
            and vim.api.nvim_buf_is_valid(transcript.bufnr)
        )
    then
        -- No window to preserve against; just flip the signal.
        local sv = self._ui[key] --[[@as agentic.reactive.SignalValue]]
        self._ui[key] = not sv:get_value()
        return
    end
    local win, buf = transcript.winid, transcript.bufnr

    -- A line is a stable anchor if it's non-blank and survives the toggle. Diff
    -- preview rows (indented "@/+/-/│" gutter) and thought rows ("[thinking]" tag
    -- or its indented body) are toggle-volatile; plain agent prose, user "❯" and
    -- tool "●" markers survive.
    local function is_stable(text)
        if text == "" then
            return false
        end
        if text:match("^    [@%+%-]") or text:match("^    │") or text:match("^%[thinking%]") then
            return false
        end
        return true
    end

    -- Anchor on the CURSOR's line if it's stable; else the nearest stable line
    -- ABOVE it (so after re-render we put that same content back under the cursor).
    -- Record the cursor's offset below the viewport top to keep its screen row.
    local info = vim.fn.getwininfo(win)[1]
    local topline = info and info.topline or 1
    local cursor_row = vim.api.nvim_win_get_cursor(win)[1]
    local cursor_screen_offset = cursor_row - topline

    local anchor_text, anchor_to_cursor
    for ln = cursor_row, 1, -1 do
        local text = vim.api.nvim_buf_get_lines(buf, ln - 1, ln, false)[1] or ""
        if is_stable(text) then
            anchor_text = text
            anchor_to_cursor = cursor_row - ln -- rows from anchor down to cursor
            break
        end
    end

    -- Flip the signal (drives the async re-render).
    local sv = self._ui[key] --[[@as agentic.reactive.SignalValue]]
    self._ui[key] = not sv:get_value()

    if not anchor_text then
        return -- nothing stable to anchor to; leave the view alone
    end

    -- After the re-render settles, relocate the anchor and restore the view.
    -- Deferred past the transcript debounce + paragraph write (same budget the
    -- follow timer uses).
    vim.defer_fn(function()
        if self._closing or not vim.api.nvim_win_is_valid(win) then
            return
        end
        local lc = vim.api.nvim_buf_line_count(buf)
        local found
        for ln = 1, lc do
            if (vim.api.nvim_buf_get_lines(buf, ln - 1, ln, false)[1] or "") == anchor_text then
                found = ln
                break
            end
        end
        if not found then
            return
        end
        -- Cursor returns to the anchor (+ its original distance below it, if the
        -- in-between lines survived — clamped to the buffer). Topline keeps the
        -- cursor on the same screen row it was on before the toggle.
        local new_cursor = math.min(lc, found + anchor_to_cursor)
        local new_topline = math.max(1, new_cursor - cursor_screen_offset)
        pcall(vim.api.nvim_win_set_cursor, win, { new_cursor, 0 })
        pcall(vim.api.nvim_win_call, win, function()
            vim.fn.winrestview({ topline = new_topline, lnum = new_cursor, leftcol = 0 })
        end)
    end, TRANSCRIPT_DEBOUNCE_MS + 30)
end

--- Throttled _refresh_markdown for the streaming/scroll hot paths. A trailing
--- throttle (not a restart-debounce): during continuous streaming a restart-
--- debounce would never fire until the stream paused, so prose would stay
--- uncoloured for the whole turn. This guarantees a refresh ~every
--- MARKDOWN_THROTTLE_MS while content flows, plus a final one after it settles.
--- @private
function View:_schedule_markdown()
    if self._md_timer then
        return -- a refresh is already pending within this throttle window
    end
    self._md_timer = vim.defer_fn(function()
        self._md_timer = nil
        if not self._closing then
            self:_refresh_markdown()
            self:_refresh_diffs()
        end
    end, MARKDOWN_THROTTLE_MS)
end

--- Recolour the prompt's border to reflect the permission `mode` (the border
--- doubles as a mode indicator). The border is rendered in a SEPARATE window
--- from the content (nui Border), with its own winhighlight — so setting the
--- content window's winhighlight does nothing to the border. nui's
--- Border:set_highlight is the correct API: it remaps FloatBorder on the border
--- window (and the popup's stored win_options). Per-component, so it never
--- recolours a shared group globally — safe with multiple views.
--- @param mode agentic.reactive.PermissionMode
function View:_apply_prompt_border(mode)
    if self._closing then
        return
    end
    local prompt = self._renderer:get_component_by_id("prompt")
    if not (prompt and prompt.border and type(prompt.border.set_highlight) == "function") then
        return
    end
    local group = PROMPT_BORDER_HL[mode] or PROMPT_BORDER_HL.normal
    pcall(function()
        prompt.border:set_highlight(group)
    end)
end

--- Subscribe the prompt border to the permission-mode signal so it recolours
--- live when the mode is cycled (;;p). Idempotent — wired once at mount.
--- @private
function View:_setup_prompt_border()
    if self._prompt_border_subscribed then
        return
    end
    self._prompt_border_subscribed = true
    self._store.signal.permission_mode
        :get_observable()
        :subscribe(function(mode)
            -- Scheduled: the subscribe may fire before the prompt window exists
            -- at mount, and winhighlight must be set on a valid window.
            vim.schedule(function()
                self:_apply_prompt_border(mode)
            end)
        end)
end

--- If follow is on, scroll the transcript window to its last line. Sets the
--- cursor in the transcript window WITHOUT focusing it (nvim_win_set_cursor on
--- another window moves its view), so streaming keeps the latest content
--- visible while the user stays in the prompt. No-op when follow is off or the
--- user has scrolled up themselves is NOT distinguished — follow is an explicit
--- toggle, so when on it always pins to the bottom.
function View:_maybe_follow()
    if self._closing then
        return
    end
    local follow = self._ui.follow --[[@as agentic.reactive.SignalValue]]
    if not follow:get_value() then
        return
    end
    local transcript = self._renderer:get_component_by_id("transcript")
    if
        not (
            transcript
            and transcript.winid
            and vim.api.nvim_win_is_valid(transcript.winid)
            and transcript.bufnr
            and vim.api.nvim_buf_is_valid(transcript.bufnr)
        )
    then
        return
    end
    -- Scroll the transcript to the bottom by placing its cursor at the END of
    -- the last line. nvim_win_set_cursor does NOT enter the window (unlike a
    -- `nvim_win_call(... "normal! G")`), which matters: entering the window —
    -- even transiently — makes a global statusline (laststatus=3 / lualine)
    -- recompute, and during streaming this fires ~every frame, reading as a
    -- statusline flicker. Targeting the last COLUMN (not col 0) reveals the
    -- final wrapped screen-row of a long line, matching `G`'s wrap-aware scroll
    -- (verified: cursor lands on the window's last row for a line that wraps).
    -- This moves the transcript window's own cursor, not the user's (they're in
    -- the prompt), so it's invisible.
    local buf, win = transcript.bufnr, transcript.winid
    local last = vim.api.nvim_buf_line_count(buf)
    local last_text = vim.api.nvim_buf_get_lines(buf, last - 1, last, false)[1] or ""
    pcall(vim.api.nvim_win_set_cursor, win, { last, math.max(0, #last_text - 1) })
end

--- Wire slash-command completion on the prompt buffer: native completefunc fed
--- from the store's command list (kept in a buffer-local var so the v:lua
--- completefunc can read it), plus auto-trigger on `/` at the start of line 1.
--- The command list is reactive — a store update re-syncs the buffer var.
--- @param bufnr integer prompt input buffer
function View:_setup_prompt_completion(bufnr)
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
    vim.bo[bufnr].completefunc =
        "v:lua.require'agentic.reactive.view'.slash_complete"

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

--- Whether `winid` is one of this panel's component windows. Enumerates the
--- renderer's component tree generically (not a hardcoded id list) so adding
--- components later cannot silently reintroduce orphaned-split bugs.
--- @param winid integer
--- @return boolean owns
function View:_owns_window(winid)
    local tree = self._renderer:get_component_tree()
    local root = tree and tree[1]
    if not root then
        return false
    end
    if root.winid == winid then
        return true
    end
    for _, component in ipairs(root:get_flatten_children()) do
        if component.winid == winid then
            return true
        end
    end
    return false
end

--- Toggle the tool call whose header is on the cursor's row. No-op when the
--- cursor isn't on a tool-call row (the line map only records header rows).
--- Cursor row is 1-based, matching the line-map keys built during render.
function View:_toggle_tool_call_under_cursor()
    local component = self._renderer:get_component_by_id("transcript")
    if not (component and component.winid) then
        return
    end
    if not vim.api.nvim_win_is_valid(component.winid) then
        return
    end

    local row = vim.api.nvim_win_get_cursor(component.winid)[1]
    local tool_call_id = self._transcript_line_map[row]
    if tool_call_id then
        self._store:toggle_tool_call(tool_call_id)
    end
end

--- Make the read-only transcript buffer inert to editing, fixing two errors:
---   * E21 "Cannot make changes": the transcript is focusable (so <Tab> can
---     reach it), so edit/insert keys land on the nomodifiable buffer. Map the
---     common ones to <Nop> in this buffer so they're silently ignored.
---   * Undo churn ("N fewer lines / Already at oldest change"): each nui render
---     rewrites the buffer, building undo history; `u` then undoes our renders.
---     undolevels = -1 stops the buffer from recording any undo at all.
--- @param bufnr integer transcript display buffer
function View:_harden_transcript_buffer(bufnr)
    if not (bufnr and vim.api.nvim_buf_is_valid(bufnr)) then
        return
    end

    -- No undo history: nui owns this buffer's contents, the user never edits it.
    vim.bo[bufnr].undolevels = -1

    -- Swallow edit-entry and undo keys so they can't raise E21 / churn renders.
    for _, key in ipairs({ "i", "a", "o", "O", "I", "A", "c", "d", "x", "p", "u", "<C-r>" }) do
        BufHelpers.keymap_set(bufnr, "n", key, "<Nop>", { silent = true })
    end
end

--- Read the transcript component's current rendered text. Test/inspection hook.
--- @param id string|nil Component id, defaults to "transcript"
--- @return string text
function View:rendered_text(id)
    local component = self._renderer:get_component_by_id(id or "transcript")
    if not component or not component.bufnr then
        return ""
    end
    if not vim.api.nvim_buf_is_valid(component.bufnr) then
        return ""
    end
    local lines = vim.api.nvim_buf_get_lines(component.bufnr, 0, -1, false)
    return table.concat(lines, "\n")
end

--- Tear down the panel: float, autocmds, split window, and restore focus.
--- Guarded against re-entry (WinClosed → close() → win_close → WinClosed).
function View:close()
    if self._closing then
        return
    end
    self._closing = true

    if self._sync_timer then
        self._sync_timer:stop()
        self._sync_timer = nil
    end

    if self._follow_timer then
        self._follow_timer:stop()
        self._follow_timer = nil
    end

    if self._md_timer then
        self._md_timer:stop()
        self._md_timer = nil
    end

    if self._augroup then
        pcall(vim.api.nvim_del_augroup_by_id, self._augroup)
        self._augroup = nil
    end

    -- Snapshot the component windows BEFORE renderer:close() tears the tree
    -- down (after which the tree is gone and we can't enumerate them). The
    -- renderer normally closes them itself; the snapshot is a fallback sweep
    -- for cases where it doesn't — e.g. a hot-reload that detached this view
    -- from the module instance that built it, or a partial mount — which would
    -- otherwise strand the floats as orphans.
    local component_wins = {}
    do
        local ok, tree = pcall(function()
            return self._renderer:get_component_tree()
        end)
        local root = ok and tree and tree[1]
        if root then
            if root.winid then
                component_wins[#component_wins + 1] = root.winid
            end
            for _, c in ipairs(root:get_flatten_children()) do
                if c.winid then
                    component_wins[#component_wins + 1] = c.winid
                end
            end
        end
    end

    pcall(function()
        self._renderer:close()
    end)

    -- Fallback sweep: close any component window the renderer left open.
    for _, winid in ipairs(component_wins) do
        if vim.api.nvim_win_is_valid(winid) then
            pcall(vim.api.nvim_win_close, winid, true)
        end
    end

    if self._split_win and vim.api.nvim_win_is_valid(self._split_win) then
        pcall(vim.api.nvim_win_close, self._split_win, true)
    end
    self._split_win = nil

    if self._origin_win and vim.api.nvim_win_is_valid(self._origin_win) then
        pcall(vim.api.nvim_set_current_win, self._origin_win)
    end

    self._closing = false
end

return View
