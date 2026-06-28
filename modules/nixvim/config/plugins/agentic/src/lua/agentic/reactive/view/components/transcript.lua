-- Transcript component: a Paragraph subclass that owns ALL of its own effects.
--
-- Everything that needs the transcript's window/buffer is wired in on_mount,
-- where winid/bufnr are available — the React "effects run after mount" model.
-- The Panel shell delegates user actions (;;t/;;d/;;c/;;f, za, scroll) to the
-- methods here and owns nothing transcript-specific itself.

local Paragraph = require("nui-components.paragraph")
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

--- @class agentic.reactive.view.TranscriptComponent: nui-components.Paragraph
--- @field _store agentic.reactive.SessionStore
--- @field _ui table View-owned UI signal (show_thoughts/show_diffs/conceal_markdown/follow)
--- @field _line_map table<integer,string> 1-based row -> tool_call_id (rebuilt each render)
--- @field _agent_rows integer[] 0-based agent-prose rows (rebuilt each render)
--- @field _diff_rows table[] { row, lang } diff-code rows (rebuilt each render)
--- @field _closing boolean
--- @field _follow_subscribed boolean?
--- @field _conceal_subscribed boolean?
--- @field _follow_timer table?
--- @field _md_timer table?
local TranscriptComponent = Paragraph:extend("TranscriptComponent")

--- @param props { store: agentic.reactive.SessionStore, ui: table }
function TranscriptComponent:init(props)
  self._store = props.store
  self._ui = props.ui
  self._line_map = {}
  self._agent_rows = {}
  self._diff_rows = {}
  self._closing = false

  TranscriptComponent.super.init(self, {
    id = "transcript",
    flex = 1,
    fill = false,
    lines = Render.transcript_lines(self._store, self._ui, self._line_map, self._agent_rows, self._diff_rows),
    is_focusable = true,
    border_style = "none",
    window = {
      highlight = {
        Normal = TRANSCRIPT_BG_HL,
        FloatBorder = TRANSCRIPT_BG_HL,
        NormalFloat = TRANSCRIPT_BG_HL,
      },
    },
  })
end

--- @return { store: string, ui: string, lines: string|string[], align: string, truncate: string, max_lines: string, fill: string }
function TranscriptComponent:prop_types()
  local pt = Paragraph.prop_types(self)
  pt.store = "table"
  pt.ui = "table"
  return pt
end

--- Wire all transcript effects once the paragraph window/buffer exist.
--- Overrides Paragraph:on_mount (which is a no-op).
function TranscriptComponent:on_mount()
  if not (self.winid and vim.api.nvim_win_is_valid(self.winid)) then
    return
  end

  vim.wo[self.winid][0].wrap = true
  vim.wo[self.winid][0].linebreak = true
  vim.wo[self.winid][0].conceallevel = 2
  vim.wo[self.winid][0].concealcursor = "nvic"

  self:_harden_buffer(self.bufnr)
  self:_setup_follow()
  self:_setup_conceal()
  self:_refresh_markdown()
  self:_refresh_diffs()
end

--- Whether `winid` is the transcript's window (for the shell's owns/scroll checks).
--- @param winid integer
--- @return boolean
function TranscriptComponent:is(winid)
  return self.winid == winid
end

--- Make the read-only transcript buffer inert to editing (E21 + undo churn).
--- @param bufnr integer
function TranscriptComponent:_harden_buffer(bufnr)
  if not (bufnr and vim.api.nvim_buf_is_valid(bufnr)) then
    return
  end
  vim.bo[bufnr].undolevels = -1
  for _, key in ipairs({ "i", "a", "o", "O", "I", "A", "c", "d", "x", "p", "u", "<C-r>" }) do
    BufHelpers.keymap_set(bufnr, "n", key, "<Nop>", { silent = true })
  end
end

--- Subscribe so that, when "Follow streaming" is on, the transcript scrolls to
--- the bottom as content streams in. Driven by the `entries` signal; the scroll
--- is deferred past the paragraph's own write + the transcript debounce.
function TranscriptComponent:_setup_follow()
  if self._follow_subscribed then
    return
  end
  self._follow_subscribed = true
  self._store.signal.entries:get_observable():subscribe(function()
    if self._follow_timer then
      self._follow_timer:stop()
    end
    self._follow_timer = vim.defer_fn(function()
      self._follow_timer = nil
      self:maybe_follow()
    end, TRANSCRIPT_DEBOUNCE_MS + 20)
    self:_schedule_refresh()
  end)
end

--- Re-run the markdown pass when the conceal toggle flips (it changes extmarks,
--- not the text, so it isn't a transcript-render input). Idempotent.
function TranscriptComponent:_setup_conceal()
  if self._conceal_subscribed then
    return
  end
  self._conceal_subscribed = true
  self._ui.conceal_markdown:get_observable():subscribe(function()
    if not self._closing then
      self:_schedule_refresh()
    end
  end)
end

--- React to scrolling the transcript into not-yet-highlighted territory: re-fire
--- the viewport-bounded refresh. The Panel's WinScrolled autocmd calls this when
--- the scrolled window is ours.
function TranscriptComponent:on_scrolled()
  if not self._closing then
    self:_schedule_refresh()
  end
end

--- Throttled markdown+diff refresh for the streaming/scroll hot paths. Trailing
--- throttle (not restart-debounce): a restart-debounce would never fire during
--- continuous streaming until it paused, leaving prose uncoloured all turn.
function TranscriptComponent:_schedule_refresh()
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
--- @return integer? win, integer? buf
function TranscriptComponent:_win_buf()
  if self.winid and vim.api.nvim_win_is_valid(self.winid) and self.bufnr and vim.api.nvim_buf_is_valid(self.bufnr) then
    return self.winid, self.bufnr
  end
end

--- Re-highlight the agent-prose markdown CURRENTLY VISIBLE (+margin). Crash-safe
--- (detached string parser, own namespace; no vim.treesitter.start) and scale-
--- safe (viewport-bounded, so cost is window-height-bound not transcript-length).
function TranscriptComponent:_refresh_markdown()
  if self._closing then
    return
  end
  local win, buf = self:_win_buf()
  if not win then
    return
  end

  local line_count = vim.api.nvim_buf_line_count(buf --[[@as integer]])
  local info = vim.fn.getwininfo(win)[1]
  if not info then
    return
  end

  vim.api.nvim_buf_clear_namespace(buf --[[@as integer]], MARKDOWN_NS, line_count, -1)

  local view_top = math.max(0, info.topline - 1 - MARKDOWN_VIEWPORT_MARGIN)
  local view_bot = math.min(line_count - 1, info.botline - 1 + MARKDOWN_VIEWPORT_MARGIN)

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

--- Syntax-highlight the diff CODE lines currently visible (+margin).
function TranscriptComponent:_refresh_diffs()
  if self._closing then
    return
  end
  local win, buf = self:_win_buf()
  if not win then
    return
  end

  local line_count = vim.api.nvim_buf_line_count(buf --[[@as integer]])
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
--- at the END of the last line.
function TranscriptComponent:maybe_follow()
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
  local last = vim.api.nvim_buf_line_count(buf --[[@as integer]])
  local last_text = vim.api.nvim_buf_get_lines(buf --[[@as integer]], last - 1, last, false)[1] or ""
  pcall(vim.api.nvim_win_set_cursor, win, { last, math.max(0, #last_text - 1) })
end

--- Toggle a UI signal (show_thoughts / show_diffs) while PRESERVING the reading
--- position. A naive toggle shifts line counts above the viewport, so the cursor
--- points elsewhere — and if it sat on a removed line (thought/diff), nvim clamps
--- it to the buffer end. Fix: anchor on STABLE content (the cursor's line if it
--- survives, else the nearest stable line above), then after the async re-render
--- relocate that content and restore topline + cursor screen-row.
--- @param key "show_thoughts" | "show_diffs"
function TranscriptComponent:toggle_preserving(key)
  local win, buf = self:_win_buf()
  if not win then
    local sv = self._ui[key] --[[@as agentic.reactive.SignalValue]]
    self._ui[key] = not sv:get_value()
    return
  end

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
  local cursor_row = vim.api.nvim_win_get_cursor(win)[1] --[[@as integer]]
  local cursor_screen_offset = cursor_row - topline

  local anchor_text, anchor_to_cursor
  for ln = cursor_row, 1, -1 do
    local text = vim.api.nvim_buf_get_lines(buf --[[@as integer]], ln - 1, ln, false)[1] or ""
    if is_stable(text) then
      anchor_text = text
      anchor_to_cursor = cursor_row - ln
      break
    end
  end

  local sv = self._ui[key] --[[@as agentic.reactive.SignalValue]]
  self._ui[key] = not sv:get_value()

  if not anchor_text then
    return
  end

  vim.defer_fn(function()
    if self._closing or not vim.api.nvim_win_is_valid(win) then
      return
    end
    local lc = vim.api.nvim_buf_line_count(buf --[[@as integer]])
    local found
    for ln = 1, lc do
      if
        (
          vim.api.nvim_buf_get_lines(buf --[[@as integer]], ln - 1, ln, false)[1] or ""
        ) == anchor_text
      then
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
function TranscriptComponent:toggle_tool_call_under_cursor()
  if not (self.winid and vim.api.nvim_win_is_valid(self.winid)) then
    return
  end
  local row = vim.api.nvim_win_get_cursor(self.winid)[1]
  local tool_call_id = self._line_map[row]
  if tool_call_id then
    self._store:toggle_tool_call(tool_call_id)
  end
end

--- Current rendered transcript text (test/inspection hook).
--- @return string
function TranscriptComponent:rendered_text()
  if not (self.bufnr and vim.api.nvim_buf_is_valid(self.bufnr)) then
    return ""
  end
  return table.concat(vim.api.nvim_buf_get_lines(self.bufnr, 0, -1, false), "\n")
end

--- Stop the component's timers (called from the Panel's teardown).
function TranscriptComponent:close()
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

return TranscriptComponent
