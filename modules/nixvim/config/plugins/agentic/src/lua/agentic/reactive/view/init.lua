-- Reactive view: binds a SessionStore's signals to a nui-components tree.
-- This is the experiment's payload — the entire chat UI is declarative state →
-- render, with zero imperative buffer writes. ACP traffic mutates the store
-- (via acp_bridge); the store's signals drive every line on screen.

local n = require("nui-components")
local Transcript = require("agentic.reactive.view.components.transcript")
-- prompt.lua's module exposes both the v:lua completefunc (slash_complete) and
-- the Prompt class; the shell instantiates the class.
local Prompt = require("agentic.reactive.view.components.prompt").Prompt
local Sidebar = require("agentic.reactive.view.components.sidebar").Sidebar

-- Highlight groups + the render/highlight engines live in their own view/*
-- modules, owned by the components that use them. The shell builds the layout
-- tree and orchestrates window/lifecycle concerns only.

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

-- Monotonic id generator for per-view unique augroup names. A counter is not
-- per-tab state — it just hands out distinct ids so each View's autocmds live in
-- their OWN augroup. (A single fixed augroup name would make each new view's
-- `clear = true` wipe the previous view's autocmds — fatal with multiple views.)
local next_view_id = 0
local function alloc_view_id()
    next_view_id = next_view_id + 1
    return next_view_id
end

--- Default sidebar width clamp (columns). The width fraction + clamping live in
--- components/sidebar.lua; these are just the [min, max] defaults the shell
--- passes when no explicit override is given.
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

    local view = setmetatable(instance, self)
    -- Self-contained components owning their own subtree + effects. The transcript
    -- owns highlight/follow/conceal/toggles; the prompt owns completion + the
    -- permission-mode border. Both need the store (+ UI signal / callbacks).
    view._transcript = Transcript.new({ store = store, ui = view._ui })
    view._prompt = Prompt.new({
        store = store,
        on_submit = view._on_submit,
        on_steer = view._on_steer,
    })
    view._sidebar_component = Sidebar.new({
        store = store,
        ui = view._ui,
        width = width,
        min_width = view._sidebar_min_width,
        max_width = view._sidebar_max_width,
    })
    return view
end


-- Pure store→NuiLine projections live in view/render.lua. Aliased for the
-- sidebar/status component-tree builders below. (The transcript + its highlight
-- engine are now owned by components/transcript.lua.)
local Render = require("agentic.reactive.view.render")
local session_lines = Render.session_lines
local status_line = Render.status_line
local hint_lines = Render.hint_lines
local plan_lines = Render.plan_lines
local permission_lines = Render.permission_lines

-- Test hook: the pure title fallback chain, exposed so its never-bare-"tool"
-- guarantee can be unit-tested without mounting the view. See view.test.lua.
View._tool_title = Render.tool_title


--- The main column: conversation transcript, status line, and prompt input.
--- @return table component
function View:_main_column()
    local store = self._store

    -- flex = 1 fills whatever the fixed-size sidebar leaves (see _sidebar_width).
    return n.rows(
        { flex = 1 },
        -- The transcript is a self-contained component (subtree + its own
        -- highlight/follow/conceal/toggle effects). See components/transcript.lua.
        self._transcript:component(),
        n.paragraph({
            id = "status",
            size = 1,
            lines = status_line(store),
            is_focusable = false,
        }),
        -- The prompt is a self-contained component (text_input + completion +
        -- permission-mode border). See components/prompt.lua.
        self._prompt:component()
    )
end

--- Build the component tree bound to the store's signals.
--- Two-column layout: main conversation column (left) + metadata sidebar (right).
--- @return fun(): table body
function View:_body()
    return function()
        return n.columns(self:_main_column(), self._sidebar_component:component())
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
                -- Toggle thinking, preserving the reading position. The transcript
                -- component owns the position-preserving logic.
                self._transcript:toggle_preserving("show_thoughts")
            end,
        },
        {
            mode = { "n" },
            key = ";;d",
            handler = function()
                self._transcript:toggle_preserving("show_diffs")
            end,
        },
        {
            mode = { "n" },
            key = ";;c",
            handler = function()
                -- Toggle markdown conceal. No position preservation needed:
                -- conceal hides chars WITHIN lines, so line counts don't change.
                -- The transcript's conceal subscription re-runs the markdown pass.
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
                    self._transcript:maybe_follow()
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
                self._transcript:toggle_tool_call_under_cursor()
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
        -- Each component wires its own window options + effects in its on_mount
        -- (transcript: wrap/conceallevel/harden/follow/conceal/highlight; prompt:
        -- completion + permission-mode border; sidebar: hint wrap). The shell only
        -- focuses the prompt here.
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
            -- v:event is keyed by window id; only react to the transcript's scroll.
            for win in pairs(vim.v.event) do
                if win ~= "all" and self._transcript:is(tonumber(win)) then
                    self._transcript:on_scrolled()
                    return
                end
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

--- Read a component's current rendered text. Test/inspection hook. Defaults to
--- the transcript (delegated to its component); other ids (plan/permission/…)
--- are looked up on the renderer.
--- @param id string|nil Component id, defaults to "transcript"
--- @return string text
function View:rendered_text(id)
    if id == nil or id == "transcript" then
        return self._transcript:rendered_text()
    end
    local component = self._renderer:get_component_by_id(id)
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

    -- The transcript component owns its follow/markdown timers; stop them.
    if self._transcript then
        self._transcript:close()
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
