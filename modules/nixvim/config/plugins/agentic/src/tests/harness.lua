-- View test harness: mounts a real View over a real headless split, exposes a
-- flat dispatch surface of UI actions (the fuzzer's alphabet), and an invariant
-- oracle checked after every action. Pure orchestration over the public-ish
-- store/View API — no monkeypatching of the code under test.

local support = require("tests.support")

local M = {}

--- @class tests.Harness
--- @field store table SessionStore
--- @field view table View
--- @field rng table seeded RNG
--- @field _tc_seq integer monotonic tool-call id counter
--- @field _md_ns integer markdown highlight namespace (for the extmark-bound check)
local Harness = {}
Harness.__index = Harness

--- Mount a fresh store + View. Caller supplies the seed so the action stream is
--- reproducible. The View opens a real botright vsplit + component floats.
--- @param seed integer
--- @return tests.Harness
function M.mount(seed)
    -- Collapse the transcript render debounce to ~nothing so a short flush()
    -- drains a full render + its deferred markdown/follow passes. Must run BEFORE
    -- View/transcript are required (transcript captures this into a module local
    -- at load time); harness loads them lazily here, so this is the first use.
    require("agentic.reactive.view.render").TRANSCRIPT_DEBOUNCE_MS = 1

    local SessionStore = require("agentic.reactive.session_store")
    local View = require("agentic.reactive.view")
    local Highlight = require("agentic.reactive.view.highlight")

    local store = SessionStore:new()
    local submitted = {}
    local view = View:new(store, {
        width = 100,
        -- Record submit/steer so we can drive those actions through the View's
        -- real prompt path without an ACP backend behind it.
        on_submit = function(text)
            submitted[#submitted + 1] = { kind = "submit", text = text }
        end,
        on_steer = function(text)
            submitted[#submitted + 1] = { kind = "steer", text = text }
        end,
        on_cancel = function() end,
        on_permission = function(_index) end,
        on_cycle_permission_mode = function()
            store:cycle_permission_mode()
        end,
    })
    view:render()

    local h = setmetatable({
        store = store,
        view = view,
        rng = support.rng(seed),
        _submitted = submitted,
        _tc_seq = 0,
        _md_ns = Highlight.NS,
    }, Harness)

    -- Baseline floating-window count after the initial mount settles. Every
    -- component is a content window + a paired nui border window, so the count
    -- is essentially fixed by the layout tree; the oracle flags growth beyond
    -- this (the stranded-float / leak class) rather than diffing against the
    -- content-window tree (which can't see border windows and false-positives).
    support.flush()
    h.baseline_floats = M.count_floats()
    return h
end

--- Number of currently-open floating windows (content + border + any others).
--- @return integer
function M.count_floats()
    local n = 0
    for _, w in ipairs(vim.api.nvim_list_wins()) do
        if vim.api.nvim_win_get_config(w).relative ~= "" then
            n = n + 1
        end
    end
    return n
end

-- ── Action helpers ──────────────────────────────────────────────────────────

function Harness:_new_tool_call_id()
    self._tc_seq = self._tc_seq + 1
    return "tc-" .. self._tc_seq
end

--- A random already-known tool-call id, or a fresh one if none exist yet.
function Harness:_some_tool_call_id()
    local order = self.store.signal.tool_call_order:get_value()
    if #order > 0 and self.rng:bool(0.7) then
        return self.rng:pick(order)
    end
    return self:_new_tool_call_id()
end

-- ── Dispatch surface ────────────────────────────────────────────────────────
-- name -> fn(self). Each performs ONE user-meaningful mutation/interaction.
-- The fuzzer picks uniformly from the keys; weights come from how many entries
-- map to a behaviour (e.g. agent text appears under two names on purpose).

Harness.ACTIONS = {
    append_agent_text = function(self)
        self.store:append_streaming_text(
            "agent",
            self.rng:pick(support.NASTY_TEXT)
        )
    end,
    append_thought = function(self)
        self.store:append_streaming_text(
            "thought",
            self.rng:pick(support.NASTY_TEXT)
        )
    end,
    append_user = function(self)
        self.store:append_entry({
            kind = "user",
            text = self.rng:pick(support.NASTY_TEXT),
        })
    end,
    upsert_tool_call = function(self)
        local id = self:_some_tool_call_id()
        self.store:upsert_tool_call({
            tool_call_id = id,
            kind = self.rng:pick(support.TOOL_KINDS),
            status = self.rng:pick(support.TOOL_STATUSES),
            file_path = self.rng:pick(support.NASTY_PATH),
            input = self.rng:bool(0.4) and self.rng:pick(support.NASTY_TEXT)
                or nil,
            output = self.rng:bool(0.4) and self.rng:pick(support.NASTY_TEXT)
                or nil,
        })
    end,
    tool_call_with_diff = function(self)
        local id = self:_some_tool_call_id()
        local path = self.rng:pick(support.NASTY_PATH)
        self.store:upsert_tool_call({
            tool_call_id = id,
            kind = "edit",
            status = "completed",
            file_path = path,
            -- render's append_diff_preview reads diff.old / diff.new as line arrays.
            diff = {
                old = vim.split(self.rng:pick(support.NASTY_TEXT), "\n"),
                new = vim.split(self.rng:pick(support.NASTY_TEXT), "\n"),
            },
        })
    end,
    toggle_tool_call = function(self)
        local id = self:_some_tool_call_id()
        self.store:toggle_tool_call(id)
    end,
    expand_all = function(self)
        self.store:set_all_expanded(true)
    end,
    collapse_all = function(self)
        self.store:set_all_expanded(false)
    end,
    toggle_thoughts = function(self)
        self.view._transcript:toggle_preserving("show_thoughts")
    end,
    toggle_diffs = function(self)
        self.view._transcript:toggle_preserving("show_diffs")
    end,
    toggle_conceal = function(self)
        local sv = self.view._ui.conceal_markdown
        self.view._ui.conceal_markdown = not sv:get_value()
    end,
    toggle_follow = function(self)
        local sv = self.view._ui.follow
        self.view._ui.follow = not sv:get_value()
        if self.view._ui.follow:get_value() then
            self.view._transcript:maybe_follow()
        end
    end,
    set_status = function(self)
        self.store:set_status(
            self.rng:pick({ "idle", "thinking", "running", "error" })
        )
    end,
    set_meta = function(self)
        -- Sometimes omit fields entirely (nil) to exercise the partial-meta path.
        self.store:set_meta({
            provider = self.rng:bool(0.7) and "test-provider" or nil,
            agent = self.rng:bool(0.7) and "test-agent" or nil,
            model = self.rng:bool(0.5) and self.rng:pick(support.NASTY_TEXT)
                or nil,
            mode = self.rng:bool(0.5) and "default" or nil,
        })
    end,
    set_plan = function(self)
        local n_tasks = self.rng:int(6) - 1 -- 0..5 tasks
        local entries = {}
        for i = 1, n_tasks do
            entries[i] = {
                content = self.rng:pick(support.NASTY_TEXT),
                status = self.rng:pick({
                    "pending",
                    "in_progress",
                    "completed",
                }),
            }
        end
        self.store:set_plan(entries, "acp")
    end,
    push_permission = function(self)
        -- 0..3 options exercises the "no options" and "many options" extremes.
        local n_opts = self.rng:int(4) - 1
        local options = {}
        for i = 1, n_opts do
            options[i] = {
                optionId = "opt-" .. i,
                name = self.rng:pick(support.NASTY_TEXT),
            }
        end
        local id = self:_some_tool_call_id()
        self.store:enqueue_permission({
            request = {
                toolCall = {
                    toolCallId = id,
                    title = self.rng:pick(support.NASTY_TEXT),
                },
                options = options,
            },
            respond = function(_) end,
        })
    end,
    pop_permission = function(self)
        self.store:pop_permission()
    end,
    cycle_permission_mode = function(self)
        self.store:cycle_permission_mode()
    end,
    enqueue_prompt = function(self)
        self.store:enqueue_prompt(self.rng:pick(support.NASTY_TEXT))
    end,
    submit = function(self)
        local c = self.view._prompt._component
        if c and c.bufnr and vim.api.nvim_buf_is_valid(c.bufnr) then
            vim.api.nvim_buf_set_lines(
                c.bufnr,
                0,
                -1,
                false,
                vim.split(self.rng:pick(support.NASTY_TEXT), "\n")
            )
            self.view._on_submit(
                table.concat(
                    vim.api.nvim_buf_get_lines(c.bufnr, 0, -1, false),
                    "\n"
                )
            )
        end
    end,
    scroll = function(self)
        local win = self.view._transcript._component
            and self.view._transcript._component.winid
        if win and vim.api.nvim_win_is_valid(win) then
            local n_lines = vim.api.nvim_buf_line_count(
                self.view._transcript._component.bufnr
            )
            pcall(
                vim.api.nvim_win_set_cursor,
                win,
                { self.rng:int(math.max(1, n_lines)), 0 }
            )
            self.view._transcript:on_scrolled()
        end
    end,
    resize = function(self)
        -- Drive a real resize through the split window the float docks into.
        -- Vary BOTH dimensions and deliberately straddle the PANEL_MIN_WIDTH(50)
        -- and PANEL_MIN_HEIGHT(10) floors so the floor-enforcement AND the
        -- short-split float-hide/show path both get exercised.
        if
            self.view._split_win
            and vim.api.nvim_win_is_valid(self.view._split_win)
        then
            local w = 20 + self.rng:int(150) -- 21..170, straddles min width
            local h = 3 + self.rng:int(55) -- 4..58, straddles min height
            pcall(vim.api.nvim_win_set_width, self.view._split_win, w)
            pcall(vim.api.nvim_win_set_height, self.view._split_win, h)
            self.view:_sync_size()
            -- nui's set_size has its OWN ~60ms internal debounce before it
            -- repositions/resizes the floats, longer than the default flush. The
            -- oracle reads float GEOMETRY, so drain past that debounce here or it
            -- would measure stale positions (false "spills left of split").
            support.flush(200)
        end
    end,
    new_session = function(self)
        self.store:reset()
    end,
    -- Self-test fault: attaches a persistent treesitter highlighter to the
    -- transcript buffer — the exact crash-class condition the oracle guards.
    -- Only available when AGENTIC_FUZZ_SELFTEST is set, so it never enters the
    -- normal action stream. Used to prove the oracle + shrinker actually fail.
    __fault_ts = function(self)
        if vim.env.AGENTIC_FUZZ_SELFTEST ~= "1" then
            return
        end
        local tc = self.view._transcript._component
        if tc and tc.bufnr and vim.api.nvim_buf_is_valid(tc.bufnr) then
            pcall(vim.treesitter.start, tc.bufnr, "markdown")
        end
    end,
}

-- Stable, sorted list of action names so a seed maps to the same picks across
-- runs (pairs() order is not deterministic in Lua).
-- `__`-prefixed actions (self-test faults) are reachable only via explicit
-- replay, never the random stream.
Harness.ACTION_NAMES = (function()
    local names = {}
    for k in pairs(Harness.ACTIONS) do
        if not k:match("^__") then
            names[#names + 1] = k
        end
    end
    table.sort(names)
    return names
end)()

--- Run one named action. Returns ok, err.
--- @param name string
function Harness:run_action(name)
    local fn = Harness.ACTIONS[name]
    if not fn then
        return false, "unknown action: " .. tostring(name)
    end
    return pcall(fn, self)
end

--- Pick a random action name from the seeded stream.
function Harness:pick_action()
    return self.rng:pick(Harness.ACTION_NAMES)
end

function Harness:teardown()
    pcall(function()
        self.view:close()
    end)
end

return M
