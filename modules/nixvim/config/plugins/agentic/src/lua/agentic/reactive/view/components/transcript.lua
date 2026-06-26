-- Transcript component: the conversation paragraph + ALL of its own effects.
--
-- This is a self-contained sub-controller (not just a factory). It owns:
--   * the n.paragraph subtree (markdown/diff/chrome rendered via render.lua),
--   * its render accumulators (line_map / agent_rows / diff_rows),
--   * the markdown + diff highlight refresh (viewport-bounded, throttled),
--   * the follow-on-stream scroll, the conceal re-highlight, the scroll re-fire,
--   * the position-preserving show_thoughts/show_diffs toggle,
--   * per-window option setup (wrap, conceallevel, edit-hardening).
--
-- Everything that needs the transcript's window/buffer is wired in on_mount,
-- where the mounted component (and thus winid/bufnr) is available — the React
-- "effects run after mount" model. The Panel shell delegates user actions
-- (;;t/;;d/;;c/;;f, za, scroll) to the methods here and owns nothing transcript-
-- specific itself.

local n = require("nui-components")
local BufHelpers = require("agentic.utils.buf_helpers")
local Render = require("agentic.reactive.view.render")
local Highlight = require("agentic.reactive.view.highlight")
local Theme = require("agentic.reactive.view.theme")

local TRANSCRIPT_BG_HL = Theme.TRANSCRIPT_BG_HL
local TRANSCRIPT_DEBOUNCE_MS = Render.TRANSCRIPT_DEBOUNCE_MS
local DIFF_CODE_COL_OFFSET = Render.DIFF_CODE_COL_OFFSET
local MARKDOWN_VIEWPORT_MARGIN = Highlight.VIEWPORT_MARGIN
local MARKDOWN_THROTTLE_MS = Highlight.THROTTLE_MS
local MARKDOWN_NS = Highlight.NS
local coalesce_rows = Highlight.coalesce_rows
local highlight_region = Highlight.highlight_region

--- @class agentic.reactive.view.Transcript
--- @field _store agentic.reactive.SessionStore
--- @field _ui table View-owned UI signal (show_thoughts/show_diffs/conceal_markdown/follow)
--- @field _component table|nil the mounted nui paragraph (set in on_mount)
--- @field _line_map table<integer,string> 1-based row -> tool_call_id (rebuilt each render)
--- @field _agent_rows integer[] 0-based agent-prose rows (rebuilt each render)
--- @field _diff_rows table[] { row, lang } diff-code rows (rebuilt each render)
--- @field _closing boolean
local Transcript = {}
Transcript.__index = Transcript

--- @param ctx { store: agentic.reactive.SessionStore, ui: table }
--- @return agentic.reactive.view.Transcript
function Transcript.new(ctx)
    return setmetatable({
        _store = ctx.store,
        _ui = ctx.ui,
        _component = nil,
        -- Mutated in place each render by render.transcript_lines.
        _line_map = {},
        _agent_rows = {},
        _diff_rows = {},
        _closing = false,
    }, Transcript)
end

--- The nui paragraph subtree. on_mount captures the mounted component and wires
--- every transcript-owned effect.
--- @return table component
function Transcript:component()
    local self_ = self
    return n.paragraph({
        id = "transcript",
        flex = 1,
        -- No trailing-space fill: the bg is painted by winhighlight (below), not
        -- padding, and padded lines wrap into spurious blank rows when the window
        -- shrinks (on_update doesn't re-run on a pure resize). Without fill, line
        -- length is width-independent so `wrap` reflows live. See the fill
        -- adaptation in nui-components/paragraph.lua.
        fill = false,
        lines = Render.transcript_lines(
            self._store,
            self._ui,
            self._line_map,
            self._agent_rows,
            self._diff_rows
        ),
        -- focusable so <Tab>/<S-Tab> can navigate between transcript and prompt.
        is_focusable = true,
        -- No border (saves 2 rows + 2 cols + a redundant label); a darker bg
        -- delimits the transcript. winhighlight maps the float's Normal + edges.
        border_style = "none",
        window = {
            highlight = {
                Normal = TRANSCRIPT_BG_HL,
                FloatBorder = TRANSCRIPT_BG_HL,
                NormalFloat = TRANSCRIPT_BG_HL,
            },
        },
        on_mount = function(component)
            self_._component = component
            self_:_on_mount()
        end,
    })
end

--- Wire all transcript effects once the paragraph window/buffer exist.
--- @private
function Transcript:_on_mount()
    local c = self._component
    if not (c and c.winid and vim.api.nvim_win_is_valid(c.winid)) then
        return
    end
    -- Wrap long lines (prose, wide tool output) at word boundaries. `[0]` is the
    -- setlocal sentinel so the option doesn't leak to buffers that later cohabit
    -- the window (AGENTS.md window-local rule).
    vim.wo[c.winid][0].wrap = true
    vim.wo[c.winid][0].linebreak = true
    -- conceallevel 2 hides markdown markers carrying a conceal extmark (set by
    -- the markdown pass when conceal_markdown is on). concealcursor "nvic" keeps
    -- them hidden even on the cursor's line — the transcript cursor isn't the
    -- user's focus (they're in the prompt), so revealing on it would just show
    -- stray markers mid-conversation.
    vim.wo[c.winid][0].conceallevel = 2
    vim.wo[c.winid][0].concealcursor = "nvic"

    self:_harden_buffer(c.bufnr)
    self:_setup_follow()
    self:_setup_conceal()
    -- Highlight whatever markdown / diff code is already on screen (e.g. a
    -- restored session renders its full transcript before streaming).
    self:_refresh_markdown()
    self:_refresh_diffs()
end

--- Whether `winid` is the transcript's window (for the shell's owns/scroll checks).
--- @param winid integer
--- @return boolean
function Transcript:is(winid)
    local c = self._component
    return c ~= nil and c.winid == winid
end

--- Make the read-only transcript buffer inert to editing (E21 + undo churn).
--- @param bufnr integer
--- @private
function Transcript:_harden_buffer(bufnr)
    if not (bufnr and vim.api.nvim_buf_is_valid(bufnr)) then
        return
    end
    -- No undo history: nui owns this buffer's contents, the user never edits it.
    vim.bo[bufnr].undolevels = -1
    -- Swallow edit-entry/undo keys so they can't raise E21 / churn renders.
    for _, key in ipairs({ "i", "a", "o", "O", "I", "A", "c", "d", "x", "p", "u", "<C-r>" }) do
        BufHelpers.keymap_set(bufnr, "n", key, "<Nop>", { silent = true })
    end
end

--- Subscribe so that, when "Follow streaming" is on, the transcript scrolls to
--- the bottom as content streams in. Driven by the `entries` signal; the scroll
--- is deferred past the paragraph's own write + the transcript debounce.
--- @private
function Transcript:_setup_follow()
    if self._follow_subscribed then
        return
    end
    self._follow_subscribed = true
    self._store.signal.entries
        :get_observable()
        :subscribe(function()
            -- Defer past the paragraph's scheduled buffer write + the transcript
            -- binding's debounce so we scroll to the freshly-rendered bottom, not
            -- a stale line count. A plain vim.schedule can run before the write
            -- lands. Coalesced via a timer.
            if self._follow_timer then
                self._follow_timer:stop()
            end
            self._follow_timer = vim.defer_fn(function()
                self._follow_timer = nil
                self:maybe_follow()
            end, TRANSCRIPT_DEBOUNCE_MS + 20)
            -- Re-highlight visible markdown as prose streams in. Throttled +
            -- viewport-bounded, so sub-ms even on a thousand-line transcript.
            -- Independent of follow: markdown updates whether pinned or not.
            self:_schedule_refresh()
        end)
end

--- Re-run the markdown pass when the conceal toggle flips (it changes extmarks,
--- not the text, so it isn't a transcript-render input). Idempotent.
--- @private
function Transcript:_setup_conceal()
    if self._conceal_subscribed then
        return
    end
    self._conceal_subscribed = true
    self._ui.conceal_markdown
        :get_observable()
        :subscribe(function()
            if not self._closing then
                self:_schedule_refresh()
            end
        end)
end

--- React to scrolling the transcript into not-yet-highlighted territory: re-fire
--- the viewport-bounded refresh. The Panel's WinScrolled autocmd calls this when
--- the scrolled window is ours. Cheap (already-highlighted regions keep marks).
function Transcript:on_scrolled()
    if not self._closing then
        self:_schedule_refresh()
    end
end

--- Throttled markdown+diff refresh for the streaming/scroll hot paths. Trailing
--- throttle (not restart-debounce): a restart-debounce would never fire during
--- continuous streaming until it paused, leaving prose uncoloured all turn. This
--- guarantees a refresh ~every MARKDOWN_THROTTLE_MS while content flows, plus one
--- after it settles.
--- @private
function Transcript:_schedule_refresh()
    if self._md_timer then
        return
    end
    self._md_timer = vim.defer_fn(function()
        self._md_timer = nil
        if not self._closing then
            self:_refresh_markdown()
            self:_refresh_diffs()
        end
    end, MARKDOWN_THROTTLE_MS)
end

--- The transcript's window+buffer if both are valid, else nil.
--- @private
--- @return integer? win, integer? buf
function Transcript:_win_buf()
    local c = self._component
    if
        c
        and c.winid
        and vim.api.nvim_win_is_valid(c.winid)
        and c.bufnr
        and vim.api.nvim_buf_is_valid(c.bufnr)
    then
        return c.winid, c.bufnr
    end
end

--- Re-highlight the agent-prose markdown CURRENTLY VISIBLE (+margin). Crash-safe
--- (detached string parser, own namespace; no vim.treesitter.start) and scale-
--- safe (viewport-bounded, so cost is window-height-bound not transcript-length;
--- viable because the minimal-update paragraph patch keeps extmarks on unchanged
--- lines). _agent_rows is rebuilt every render by render.transcript_lines.
--- @private
function Transcript:_refresh_markdown()
    if self._closing then
        return
    end
    local win, buf = self:_win_buf()
    if not win then
        return
    end

    -- Visible row band (0-based, inclusive), padded by margin and clamped.
    -- getwininfo reads topline/botline WITHOUT entering the window — important so
    -- this hot path doesn't trigger a global-statusline recompute (the flicker
    -- that nvim_win_call caused). See maybe_follow.
    local line_count = vim.api.nvim_buf_line_count(buf)
    local info = vim.fn.getwininfo(win)[1]
    if not info then
        return
    end

    -- Drop extmarks stranded PAST the buffer end. When content shrinks (hiding
    -- thoughts/diffs, collapsing a tool call), nvim_buf_set_lines truncation
    -- collapses extmarks on deleted lines onto the last line instead of removing
    -- them — they'd accumulate + mis-highlight if the buffer regrew. Runs before
    -- both highlight passes.
    vim.api.nvim_buf_clear_namespace(buf, MARKDOWN_NS, line_count, -1)

    local view_top = math.max(0, info.topline - 1 - MARKDOWN_VIEWPORT_MARGIN)
    local view_bot = math.min(line_count - 1, info.botline - 1 + MARKDOWN_VIEWPORT_MARGIN)

    -- Agent rows within the visible band, coalesced into contiguous regions so
    -- block markdown isn't squashed.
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

--- Syntax-highlight the diff CODE lines currently visible (+margin). Diff lines
--- are INTERLEAVED (+/-/context) so each is highlighted individually in its
--- file's language at DIFF_CODE_COL_OFFSET (past the indent+gutter). The Diff*
--- line highlight supplies the bg; this layers syntax fg above it.
--- @private
function Transcript:_refresh_diffs()
    if self._closing then
        return
    end
    local win, buf = self:_win_buf()
    if not win then
        return
    end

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
            highlight_region(buf, r, r, entry.lang, DIFF_CODE_COL_OFFSET)
        end
    end
end

--- If follow is on, scroll the transcript to its last line by placing its cursor
--- at the END of the last line. nvim_win_set_cursor does NOT enter the window
--- (unlike nvim_win_call(... "normal! G")), which matters: entering it — even
--- transiently — makes a global statusline (laststatus=3 / lualine) recompute,
--- and during streaming that reads as flicker. Targeting the last COLUMN reveals
--- the final wrapped screen-row of a long line (matching G's wrap-aware scroll).
--- Moves the transcript's own cursor, not the user's (they're in the prompt).
function Transcript:maybe_follow()
    if self._closing then
        return
    end
    if not self._ui.follow:get_value() then
        return
    end
    local win, buf = self:_win_buf()
    if not win then
        return
    end
    local last = vim.api.nvim_buf_line_count(buf)
    local last_text = vim.api.nvim_buf_get_lines(buf, last - 1, last, false)[1] or ""
    pcall(vim.api.nvim_win_set_cursor, win, { last, math.max(0, #last_text - 1) })
end

--- Toggle a UI signal (show_thoughts / show_diffs) while PRESERVING the reading
--- position. A naive toggle shifts line counts above the viewport, so the cursor
--- points elsewhere — and if it sat on a removed line (thought/diff), nvim clamps
--- it to the buffer end. Fix: anchor on STABLE content (the cursor's line if it
--- survives, else the nearest stable line above), then after the async re-render
--- relocate that content and restore topline + cursor screen-row.
--- @param key "show_thoughts" | "show_diffs"
function Transcript:toggle_preserving(key)
    local win, buf = self:_win_buf()
    if not win then
        -- No window to preserve against; just flip the signal.
        local sv = self._ui[key] --[[@as agentic.reactive.SignalValue]]
        self._ui[key] = not sv:get_value()
        return
    end

    -- A line is a stable anchor if non-blank and survives the toggle. Diff rows
    -- (indented "@/+/-/│" gutter) and thought rows ("[thinking]" / indented body)
    -- are volatile; plain agent prose, user "❯" and tool "●" markers survive.
    local function is_stable(text)
        if text == "" then
            return false
        end
        if text:match("^    [@%+%-]") or text:match("^    │") or text:match("^%[thinking%]") then
            return false
        end
        return true
    end

    local info = vim.fn.getwininfo(win)[1]
    local topline = info and info.topline or 1
    local cursor_row = vim.api.nvim_win_get_cursor(win)[1]
    local cursor_screen_offset = cursor_row - topline

    local anchor_text, anchor_to_cursor
    for ln = cursor_row, 1, -1 do
        local text = vim.api.nvim_buf_get_lines(buf, ln - 1, ln, false)[1] or ""
        if is_stable(text) then
            anchor_text = text
            anchor_to_cursor = cursor_row - ln
            break
        end
    end

    -- Flip the signal (drives the async re-render).
    local sv = self._ui[key] --[[@as agentic.reactive.SignalValue]]
    self._ui[key] = not sv:get_value()

    if not anchor_text then
        return
    end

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
        local new_cursor = math.min(lc, found + anchor_to_cursor)
        local new_topline = math.max(1, new_cursor - cursor_screen_offset)
        pcall(vim.api.nvim_win_set_cursor, win, { new_cursor, 0 })
        pcall(vim.api.nvim_win_call, win, function()
            vim.fn.winrestview({ topline = new_topline, lnum = new_cursor, leftcol = 0 })
        end)
    end, TRANSCRIPT_DEBOUNCE_MS + 30)
end

--- Toggle the tool call whose header is on the cursor's row (za). No-op when the
--- cursor isn't on a tool-call header row (line_map only records header rows).
function Transcript:toggle_tool_call_under_cursor()
    local c = self._component
    if not (c and c.winid and vim.api.nvim_win_is_valid(c.winid)) then
        return
    end
    local row = vim.api.nvim_win_get_cursor(c.winid)[1]
    local tool_call_id = self._line_map[row]
    if tool_call_id then
        self._store:toggle_tool_call(tool_call_id)
    end
end

--- Current rendered transcript text (test/inspection hook).
--- @return string
function Transcript:rendered_text()
    local c = self._component
    if not (c and c.bufnr and vim.api.nvim_buf_is_valid(c.bufnr)) then
        return ""
    end
    return table.concat(vim.api.nvim_buf_get_lines(c.bufnr, 0, -1, false), "\n")
end

--- Stop the component's timers (called from the Panel's teardown).
function Transcript:close()
    self._closing = true
    if self._follow_timer then
        self._follow_timer:stop()
        self._follow_timer = nil
    end
    if self._md_timer then
        self._md_timer:stop()
        self._md_timer = nil
    end
end

return Transcript
