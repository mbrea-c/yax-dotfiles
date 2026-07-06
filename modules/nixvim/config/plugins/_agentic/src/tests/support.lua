-- Shared test scaffolding for the headless fuzzer: a portable seeded RNG, an
-- adversarial payload corpus, a synchronous timer-flush, and a harness that
-- mounts a real View over a real (headless) split and exposes a flat dispatch
-- surface of UI actions. The fuzzer drives the View ONLY through this surface,
-- so the same actions double as the alphabet for deterministic integration
-- tests later.

local M = {}

-- ── Seeded RNG ──────────────────────────────────────────────────────────────
-- Park–Miller minimal-standard LCG. We do NOT use math.random: its sequence
-- isn't guaranteed stable across LuaJIT builds, and a fuzzer's whole value is a
-- (seed -> identical run) contract for reproduction.

--- @param seed integer
--- @return { int: fun(self, n: integer): integer, pick: fun(self, t: table): any, bool: fun(self, p?: number): boolean }
function M.rng(seed)
    -- Keep state in (0, 2147483647); seed 0 would stick the generator at 0.
    local state = seed % 2147483647
    if state <= 0 then
        state = state + 2147483646
    end
    local r = {}
    function r:_next()
        state = (state * 16807) % 2147483647
        return state
    end
    --- Uniform integer in [1, n].
    function r:int(n)
        return (self:_next() % n) + 1
    end
    --- Random element of array `t` (returns nil for empty).
    function r:pick(t)
        if #t == 0 then
            return nil
        end
        return t[self:int(#t)]
    end
    --- True with probability `p` (default 0.5).
    function r:bool(p)
        return (self:_next() / 2147483647) < (p or 0.5)
    end
    return r
end

-- ── Adversarial payload corpus ──────────────────────────────────────────────
-- Strings chosen to stress width math, wrapping, treesitter region bounds, and
-- markdown/table parsing — the things that have historically broken the panel.

M.NASTY_TEXT = {
    "", -- empty
    "plain ascii line",
    "# Heading with **bold** and `inline code`",
    "- a\n- b\n- c", -- list (multi-line in one entry)
    "你好世界 こんにちは 안녕하세요", -- wide CJK
    "emoji 🎉🔥👨‍👩‍👧‍👦 and ZWJ sequences", -- multi-codepoint graphemes
    "zero\u{200b}width\u{200b}spaces", -- zero-width spaces
    "combining: a\u{0301}e\u{0301}i\u{0301} (acute)",
    "tab\tseparated\tvalues",
    "trailing spaces        ",
    "a really long line " .. string.rep("x", 400), -- overflow / wrap
    "| col a | col b |\n|---|---|\n| 1 | 2 |\n| longer cell | y |", -- GFM table
    "ragged | table | no pipes\nrow without trailing pipe",
    "```lua\nlocal x = 1\nprint(x)\n```", -- fenced code
    "```\nunclosed fence", -- malformed fence
    "* mixed\n  - nested\n    + deep", -- nested list
    "line1\nline2\nline3\nline4\nline5", -- many lines
    "ANSI \27[31mred\27[0m escape", -- embedded control bytes
    "</xml> & <html> entities",
    string.rep("nested ", 100), -- one very long word-ish run
}

M.NASTY_PATH = {
    "/tmp/foo.lua",
    "src/deeply/nested/path/to/a/file.py",
    "file with spaces.txt",
    "no_extension",
    "你好/路径.md",
    "",
    "../../escape.sh",
}

M.TOOL_KINDS = { "read", "edit", "execute", "search", "other", "fetch", nil }
M.TOOL_STATUSES =
    { "pending", "in_progress", "completed", "failed", "awaiting_permission" }

-- ── Timer flush ─────────────────────────────────────────────────────────────
-- Renders + markdown/follow refreshes run on libuv timers (vim.defer_fn). Block
-- until they've all fired and the loop is quiet, so the oracle never races a
-- pending repaint. Returns true if it settled, false on timeout.

--- Drain pending timers by waiting out a fixed window. The longest chained
--- debounce is ~TRANSCRIPT_DEBOUNCE_MS(40) + follow/diff offset(~30) ≈ 70ms, so
--- the default comfortably covers a render + its deferred markdown/follow passes.
--- `vim.wait` runs the event loop, so deferred callbacks actually fire here.
--- @param max_ms? integer drain window (default 25)
function M.flush(max_ms)
    -- With the test debounce collapsed to ~1ms (see harness.mount), the chained
    -- render -> deferred markdown/follow passes settle in a few ms; 25ms is ample
    -- and keeps a 200-step episode well under a second of waiting.
    vim.wait(max_ms or 25, function()
        return false
    end)
end

return M
