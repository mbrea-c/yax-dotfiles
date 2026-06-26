-- Crash-safe, viewport-bounded treesitter highlighting for the reactive
-- transcript. Pure functions over a buffer (no View instance state) — the View's
-- _refresh_markdown / _refresh_diffs drive these. See agentic-reactive-markdown
-- memory for the full design rationale (no vim.treesitter.start; detached
-- string-parser; priority-encoded capture precedence; fence/heading handling).

local M = {}

-- Our OWN extmark namespace for markdown highlights on agent prose. Deliberately
-- NOT vim.treesitter.start: that attaches a persistent async highlighter which,
-- on this wholesale-rewritten + shrinking buffer, re-parsed stale regions and
-- segfaulted the C parser. We instead place extmarks ourselves from a one-shot
-- synchronous query pass (highlight_region), so nothing re-parses behind our back.
M.NS = vim.api.nvim_create_namespace("agentic_markdown")

-- Markdown extmark priority. nui places its own per-line highlight extmarks at
-- the default 4096; ours must exceed that to colour agent prose (rendered as
-- "Normal" by nui). Layered by language depth so injected fenced-code wins over
-- inline (bold/code spans) which wins over block markdown (headings/lists).
local BASE_PRIORITY = 4200
local LANG_DEPTH = { markdown = 0, markdown_inline = 1 }

-- How many lines beyond the visible window to also highlight, so a small scroll
-- reveals already-highlighted text before the scroll handler re-fires.
M.VIEWPORT_MARGIN = 40

-- Trailing-throttle window (ms) for markdown refreshes. A restart-debounce would
-- starve during continuous streaming (it would never fire until the stream
-- paused); a trailing throttle instead guarantees a refresh roughly every this-
-- many ms WHILE content streams, and one final refresh after it settles. Sized
-- just above the transcript debounce so the buffer write has landed first.
M.THROTTLE_MS = 60

--- Coalesce a sorted list of 0-based rows into contiguous [start, end] runs.
--- Markdown is block-structured: a heading/list/fenced-code block must be parsed
--- as ONE multi-line range or the parser squashes disjoint single-line ranges
--- into one document and a heading "bleeds" onto following lines. So contiguous
--- agent rows become a single region.
--- @param rows integer[] sorted, 0-based
--- @return integer[][] list of { start_row, end_row }
function M.coalesce_rows(rows)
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
--- and place highlight extmarks in M.NS, offset back to buffer rows.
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
function M.highlight_region(buf, start_row, end_row, language, col_offset, conceal)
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
    vim.api.nvim_buf_clear_namespace(buf, M.NS, start_row, end_row + 1)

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
        local base = BASE_PRIORITY + (LANG_DEPTH[lang] or 2) * 1000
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
                    pcall(vim.api.nvim_buf_set_extmark, buf, M.NS, start_row + sr, sc + col_offset, {
                        end_row = start_row + er,
                        end_col = ec + col_offset,
                        conceal = "",
                        priority = priority,
                    })
                end
            elseif not (name:find("^spell") or name:find("^nospell")) then
                -- @spell/@nospell are not visible styling here; skip them so they
                -- don't bloat the extmark count.
                pcall(vim.api.nvim_buf_set_extmark, buf, M.NS, start_row + sr, sc + col_offset, {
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

return M
