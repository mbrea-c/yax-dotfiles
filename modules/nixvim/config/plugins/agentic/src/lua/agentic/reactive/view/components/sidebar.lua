-- Sidebar component: the right metadata column — session info, the UI-toggle
-- checkboxes (thinking / diffs / prettify / follow), rotating hint, Tasks/plan,
-- and the permission block. Almost entirely pure: it binds render.lua
-- projections + two-way-binds the checkboxes to the View's _ui signal. Its only
-- effect is wrapping the hint window (on_mount).
--
-- nui-components has no min/max sizing, so the sidebar width is resolved to a
-- fixed `size` (clamped fraction of the panel width) and the main column flexes
-- into the rest.

local n = require("nui-components")
local Render = require("agentic.reactive.view.render")

local SIDEBAR_DEFAULT_RATIO = 0.3

local M = {}

--- @class agentic.reactive.view.Sidebar
--- @field _store agentic.reactive.SessionStore
--- @field _ui table View-owned UI signal
--- @field _width integer panel width (columns)
--- @field _min integer sidebar min width
--- @field _max integer sidebar max width
local Sidebar = {}
Sidebar.__index = Sidebar
M.Sidebar = Sidebar

--- @param ctx { store: agentic.reactive.SessionStore, ui: table, width: integer, min_width: integer, max_width: integer }
--- @return agentic.reactive.view.Sidebar
function Sidebar.new(ctx)
    return setmetatable({
        _store = ctx.store,
        _ui = ctx.ui,
        _width = ctx.width,
        _min = ctx.min_width,
        _max = ctx.max_width,
    }, Sidebar)
end

--- Sidebar width in columns: a fraction of the panel width clamped to [min, max],
--- and never more than half the panel (so the main column stays usable).
--- @return integer
function Sidebar:width()
    local desired = math.floor(self._width * SIDEBAR_DEFAULT_RATIO)
    local clamped = math.max(self._min, math.min(self._max, desired))
    return math.min(clamped, math.floor(self._width / 2))
end

--- The sidebar subtree.
--- @return table component
function Sidebar:component()
    local store = self._store
    local ui = self._ui

    return n.rows(
        { size = self:width() },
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
            lines = Render.session_lines(store),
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
            -- transcript. Toggle with ;;d.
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
            -- combine_latest input) and re-runs the transcript's conceal pass. ;;c.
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
            -- streams in. Two-way bound like show_thoughts.
            value = ui.follow,
            on_change = function(checked)
                ui.follow = checked
            end,
            -- Not focusable (see toggle_thoughts); toggle with ;;f.
            is_focusable = false,
        }),
        n.paragraph({
            id = "hint",
            -- Wraps (wrap set in on_mount); no fill so a resize doesn't leave
            -- stale-width padding that wraps into blank rows (see transcript).
            fill = false,
            -- Fixed-height strip above Tasks. A hint is one sentence that wraps
            -- across ~2 rows; size = 4 = border + 2 content rows. Relies on our
            -- nui-components Size patch that honours fixed `size` for leaf
            -- paragraphs (upstream prefers content height — see size.lua).
            size = 4,
            lines = Render.hint_lines(store),
            is_focusable = false,
            border_label = "Hint",
            on_mount = function(component)
                -- Hints are full sentences in a narrow box; wrap so they're legible.
                if component.winid and vim.api.nvim_win_is_valid(component.winid) then
                    vim.wo[component.winid][0].wrap = true
                    vim.wo[component.winid][0].linebreak = true
                end
            end,
        }),
        n.paragraph({
            id = "plan",
            flex = 1,
            lines = Render.plan_lines(store),
            is_focusable = false,
            border_label = "Tasks",
        }),
        n.paragraph({
            id = "permission",
            -- Always shows the mode line (+border); grows to fit the active
            -- prompt's options when one is pending, then collapses back so Tasks
            -- reclaims the space.
            size = store.signal.permission:map(function(perm)
                if not perm then
                    return 3 -- border + the mode line
                end
                return #perm.request.options + 5
            end):start_with(3),
            lines = Render.permission_lines(store),
            is_focusable = false,
            border_label = "Permissions",
        })
    )
end

return M
