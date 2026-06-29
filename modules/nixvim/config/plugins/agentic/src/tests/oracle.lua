-- Invariant oracle: the set of properties that must hold after EVERY action.
-- A violation returns a structured failure (the fuzzer records it + the action
-- sequence that produced it). The single most valuable check is the treesitter
-- one: re-introducing a persistent highlighter on the (shrinking) transcript
-- buffer is exactly the bug that hard-crashed nvim, and it's invisible to pcall.
--
-- NOTE: a SIGSEGV cannot be caught here at all — it kills the process. That
-- class is caught by the PARENT runner observing the child's signal-death. This
-- oracle catches the *recoverable* corruptions (silent errors, orphan windows,
-- unbounded extmark growth, broken follow).

local M = {}

-- Soft ceiling on markdown-namespace extmarks. The transcript is viewport-bound
-- (height ~60 + 2*margin(40) ≈ 140 rows, a few captures each); a few hundred is
-- normal, thousands means stale extmarks are accumulating (the dup-highlight
-- buildup the minimal-update patch prevents).
local MAX_MD_EXTMARKS = 4000

-- Mirror of the View's layout floors (view/init.lua locals, not exported). Below
-- PANEL_MIN_HEIGHT the View hides every float; the geometry checks below respect
-- that contract.
local PANEL_MIN_HEIGHT = 10

-- Slack (cells) allowed when testing float containment within the split. nui
-- center-anchors floats and sizes the panel to split_width-1, so a float can sit
-- flush to an edge; a couple cells absorbs border/rounding without masking a real
-- overflow (a float rendering tens of cells outside the split).
local CONTAIN_SLACK = 2

--- @param h tests.Harness
--- @return string[] violations  empty = all invariants hold
function M.check(h)
    local v = {}
    local view = h.view

    -- 1. No silent Lua error surfaced via a scheduled/deferred callback. Those
    --    don't propagate to pcall at the call site; v:errmsg / :messages catch
    --    them. (E5108 is the deferred-callback error class.)
    if vim.v.errmsg ~= nil and vim.v.errmsg ~= "" then
        v[#v + 1] = "v:errmsg set: " .. vim.v.errmsg
        vim.v.errmsg = ""
    end
    local msgs = vim.fn.execute("messages")
    if msgs:match("E%d+:") or msgs:match("stack traceback") then
        local first = msgs:match("(E%d+:[^\n]*)")
            or msgs:match("(stack traceback[^\n]*)")
        v[#v + 1] = "error in :messages: " .. (first or "?")
        vim.cmd("messages clear")
    end

    -- 2. Crash-safety invariant: NO persistent treesitter highlighter attached
    --    to the transcript buffer. The whole markdown strategy is detached
    --    string-parser passes in our own namespace; an active highlighter on a
    --    buffer that is wholesale-rewritten + shrunk every render is the SIGSEGV
    --    trigger. This must hold for the transcript AND every component buffer.
    local active = vim.treesitter.highlighter.active or {}
    local tc = view._transcript and view._transcript._component
    if tc and tc.bufnr and active[tc.bufnr] then
        v[#v + 1] =
            "treesitter highlighter attached to transcript buffer (crash risk)"
    end

    -- 3a. Every component CONTENT window in the renderer tree is valid (the
    --     "Invalid window id" layout corruption surfaces as a stale winid still
    --     referenced by the tree). Border windows aren't exposed on the tree, so
    --     they're covered by the count invariant below, not here.
    local ok_tree, tree = pcall(function()
        return view._renderer:get_component_tree()
    end)
    local root = ok_tree and tree and tree[1]
    if root then
        if root.winid and not vim.api.nvim_win_is_valid(root.winid) then
            v[#v + 1] = "component window invalid: " .. root.winid
        end
        for _, c in ipairs(root:get_flatten_children()) do
            if c.winid and not vim.api.nvim_win_is_valid(c.winid) then
                v[#v + 1] = "component window invalid: " .. c.winid
            end
        end
    end

    -- 3b. Float leak: the panel's layout is fixed, so the floating-window count
    --     (content + paired border windows) should stay near the post-mount
    --     baseline. Sustained growth = stranded floats (a render that opened
    --     windows without closing the previous set). A small slack absorbs
    --     transient double-buffering during a relayout.
    if h.baseline_floats then
        local now = require("tests.harness").count_floats()
        if now > h.baseline_floats + 4 then
            v[#v + 1] = string.format(
                "float count grew: %d (baseline %d)",
                now,
                h.baseline_floats
            )
        end
    end

    -- 3c. Resize geometry. After any resize the floats must (a) stay on screen,
    --     (b) not spill left onto the neighbour window beyond nui's 1-col border
    --     overhang, and (c) honour the hide contract: when the split is shorter
    --     than PANEL_MIN_HEIGHT every component float is hidden (else it would
    --     render over adjacent windows). Only VISIBLE floats are bounds-checked —
    --     a hidden float's geometry is irrelevant.
    if view._split_win and vim.api.nvim_win_is_valid(view._split_win) then
        local split_pos = vim.api.nvim_win_get_position(view._split_win)
        local split_col = split_pos[2]
        local split_h = vim.api.nvim_win_get_height(view._split_win)
        local cols, lines = vim.o.columns, vim.o.lines
        local short = split_h < PANEL_MIN_HEIGHT

        -- Enumerate the component CONTENT windows (the tree) for the hide check,
        -- and ALL floats for the on-screen bounds check.
        local ok_t, tree = pcall(function()
            return view._renderer:get_component_tree()
        end)
        local rt = ok_t and tree and tree[1]
        if rt then
            local comp_wins = {}
            if rt.winid then
                comp_wins[#comp_wins + 1] = rt.winid
            end
            for _, c in ipairs(rt:get_flatten_children()) do
                if c.winid then
                    comp_wins[#comp_wins + 1] = c.winid
                end
            end
            local visible = 0
            for _, w in ipairs(comp_wins) do
                if vim.api.nvim_win_is_valid(w)
                    and not vim.api.nvim_win_get_config(w).hide
                then
                    visible = visible + 1
                    local pos = vim.api.nvim_win_get_position(w)
                    local right = pos[2] + vim.api.nvim_win_get_width(w)
                    local bottom = pos[1] + vim.api.nvim_win_get_height(w)
                    if pos[2] < split_col - CONTAIN_SLACK then
                        v[#v + 1] = string.format(
                            "float %d spills left of split (col %d < %d)",
                            w, pos[2], split_col)
                    end
                    if right > cols + CONTAIN_SLACK then
                        v[#v + 1] = string.format(
                            "float %d right edge %d off-screen (cols %d)",
                            w, right, cols)
                    end
                    if bottom > lines + CONTAIN_SLACK then
                        v[#v + 1] = string.format(
                            "float %d bottom %d off-screen (lines %d)",
                            w, bottom, lines)
                    end
                end
            end
            if short and visible > 0 then
                v[#v + 1] = string.format(
                    "split too short (h=%d < %d) but %d float(s) still visible",
                    split_h, PANEL_MIN_HEIGHT, visible)
            end
        end
    end

    -- 4. Transcript buffer is well-formed: finite line count, and rendered_text
    --    round-trips without error.
    if tc and tc.bufnr and vim.api.nvim_buf_is_valid(tc.bufnr) then
        local n = vim.api.nvim_buf_line_count(tc.bufnr)
        if type(n) ~= "number" or n < 1 then
            v[#v + 1] = "transcript line count invalid: " .. tostring(n)
        end
        local ok_rt = pcall(function()
            return view:rendered_text("transcript")
        end)
        if not ok_rt then
            v[#v + 1] = "rendered_text(transcript) errored"
        end

        -- 5. Markdown extmarks bounded (no stale-highlight accumulation).
        local marks =
            vim.api.nvim_buf_get_extmarks(tc.bufnr, h._md_ns, 0, -1, {})
        if #marks > MAX_MD_EXTMARKS then
            v[#v + 1] = "markdown extmarks unbounded: " .. #marks
        end
    end

    return v
end

return M
