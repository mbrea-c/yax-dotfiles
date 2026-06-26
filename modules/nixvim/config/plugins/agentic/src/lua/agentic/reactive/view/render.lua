-- Pure render projections: SessionStore signals → NuiLine[] / strings for each
-- component (transcript, session, status, hint, plan, permission). No View
-- instance state — these are referentially transparent given (store, ui,
-- accumulators). The View's _main_column/_sidebar bind them to nui paragraphs.

local n = require("nui-components")
local Line = require("nui.line")
local Theme = require("agentic.reactive.view.theme")
local MarkdownTable = require("agentic.reactive.markdown_table")

local STATUS_ICON = Theme.STATUS_ICON
local KIND_ICON = Theme.KIND_ICON
local CHEVRON = Theme.CHEVRON
local ENTRY_PREFIX = Theme.ENTRY_PREFIX
local ENTRY_HL = Theme.ENTRY_HL
local THINKING_TAG_HL = Theme.THINKING_TAG_HL
local HEADER_HL = Theme.HEADER_HL
local KIND_TAG_HL = Theme.KIND_TAG_HL
local USER_MSG_HL = Theme.USER_MSG_HL
local TASK_DONE_HL = Theme.TASK_DONE_HL

local M = {}

--- How long (ms) to coalesce transcript updates. Streaming emits one chunk per
--- token; without debounce nui rewrites the whole transcript buffer per token,
--- which reads as flicker. 40ms batches a token burst into one repaint while
--- staying imperceptible. (Also used by the View's follow/markdown timers.)
M.TRANSCRIPT_DEBOUNCE_MS = 40

--- Column offset of diff code within its rendered buffer line: 4 spaces of
--- indent + 1 gutter char ("+"/"-"/" "). Treesitter parses the code after this.
--- (Used by the View's _refresh_diffs to strip the gutter before parsing.)
M.DIFF_CODE_COL_OFFSET = 5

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
M.tool_title = tool_title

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

--- Render an edit's diff as an always-visible, properly INTERLEAVED unified
--- diff (not the old "all deletions then all additions" dump). vim.diff gives
--- minimal line-level hunks with context and +/-/space gutters; we map each
--- line to a Diff* highlight. Appends to `out`. Capped at DIFF_PREVIEW_MAX_LINES.
---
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
function M.transcript_lines(store, ui, line_map, agent_rows, diff_rows)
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
        :debounce(M.TRANSCRIPT_DEBOUNCE_MS)
        -- Synchronous seed: a signal mutation can race component mount, and a
        -- paragraph with nil lines crashes nui's redraw (ipairs(nil)).
        -- start_with guarantees the binding always has lines at mount.
        :start_with(empty_transcript_lines())
end

--- Session metadata block (provider, agent, model, mode). Header comes from
--- the sidebar's border label.
--- @param store agentic.reactive.SessionStore
--- @return agentic.reactive.SignalValue lines SignalValue producing a string
function M.session_lines(store)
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
function M.status_line(store)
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
function M.hint_lines(store)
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
function M.plan_lines(store)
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
function M.permission_lines(store)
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

return M
