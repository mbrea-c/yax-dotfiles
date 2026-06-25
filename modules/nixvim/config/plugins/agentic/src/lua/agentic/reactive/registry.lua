-- Multi-session / multi-view registry for the reactive UI. The only module that
-- holds reactive runtime state, and it does so keyed by id (tab / session) — no
-- single "active" instance — so it is multi-tab safe (AGENTS.md).
--
-- Model:
--   * Default: ONE shared session; every tab that opens the panel is a VIEW
--     onto it. A single store mutation fans out to all views (verified: nui
--     signals support multiple subscribers).
--   * Multiple sessions only on explicit request (new_session). A tab points at
--     one session; switching is by command (an in-panel switcher is deferred).
--   * Closing a tab drops that tab's VIEW, never the session. Sessions live
--     until explicit stop() or Neovim exit (orphan-friendly: a future picker can
--     re-attach a tab to an orphaned session).

local Session = require("agentic.reactive.session")
local View = require("agentic.reactive.view")

--- @class agentic.reactive.Registry
local Registry = {}

--- All live sessions (the default + any explicitly created). Insertion-ordered.
--- @type agentic.reactive.Session[]
local sessions = {}

--- The shared session every tab views unless explicitly pointed elsewhere.
--- Created lazily on first open.
--- @type agentic.reactive.Session|nil
local default_session = nil

--- tab_page_id -> View. At most one view per tab.
--- @type table<integer, agentic.reactive.View>
local views = {}

--- tab_page_id -> Session. Which session a tab's view shows.
--- @type table<integer, agentic.reactive.Session>
local tab_session = {}

--- Whether the TabClosed cleanup autocmd is installed (once, globally).
local autocmd_installed = false

--- Ensure the default shared session exists, creating + starting it on first
--- use. Provider comes from opts only when creating it.
--- @param opts { provider?: string }|nil
--- @return agentic.reactive.Session
local function ensure_default_session(opts)
    if default_session then
        return default_session
    end
    default_session = Session:new(opts)
    table.insert(sessions, default_session)
    default_session:start()
    return default_session
end

--- Install the global TabClosed autocmd once: when a tab closes, drop its view.
--- Sessions are intentionally left alive.
local function ensure_autocmd()
    if autocmd_installed then
        return
    end
    autocmd_installed = true
    vim.api.nvim_create_autocmd("TabClosed", {
        group = vim.api.nvim_create_augroup("AgenticReactiveRegistry", {
            clear = true,
        }),
        callback = function()
            -- TabClosed fires after the tab is gone, so reconcile: drop views
            -- whose tab handle is no longer valid.
            for tab, view in pairs(views) do
                if not vim.api.nvim_tabpage_is_valid(tab) then
                    pcall(function()
                        view:close()
                    end)
                    views[tab] = nil
                    tab_session[tab] = nil
                end
            end
        end,
    })
end

--- The session a tab should view: its assigned one, else the default.
--- @param tab integer
--- @param opts { provider?: string }|nil
--- @return agentic.reactive.Session
local function session_for_tab(tab, opts)
    local existing = tab_session[tab]
    if existing then
        return existing
    end
    local session = ensure_default_session(opts)
    tab_session[tab] = session
    return session
end

--- Create + render a view in `tab` bound to `session`, replacing any existing
--- view in that tab. Width and other view-only opts pass through; session
--- action handlers come from the session.
--- @param tab integer
--- @param session agentic.reactive.Session
--- @param opts { width?: number }|nil
local function open_view(tab, session, opts)
    opts = opts or {}

    local previous = views[tab]
    if previous then
        pcall(function()
            previous:close()
        end)
    end

    local handlers = session:view_handlers()
    handlers.width = opts.width
    local view = View:new(session:get_store(), handlers)
    views[tab] = view
    tab_session[tab] = session
    view:render()
end

--- Open (or re-open) the panel in the current tab, viewing the tab's session
--- (the shared default unless the tab was pointed elsewhere).
--- @param opts { provider?: string, width?: number }|nil
function Registry.open(opts)
    ensure_autocmd()
    local tab = vim.api.nvim_get_current_tabpage()
    local session = session_for_tab(tab, opts)
    open_view(tab, session, opts)
end

--- Close the current tab's view. The session keeps running.
function Registry.close()
    local tab = vim.api.nvim_get_current_tabpage()
    local view = views[tab]
    if view then
        pcall(function()
            view:close()
        end)
        views[tab] = nil
    end
end

--- Toggle the current tab's view.
--- @param opts { provider?: string, width?: number }|nil
function Registry.toggle(opts)
    local tab = vim.api.nvim_get_current_tabpage()
    if views[tab] then
        Registry.close()
    else
        Registry.open(opts)
    end
end

--- Create a fresh session, point the current tab at it, and open a view. The
--- previously-viewed session keeps running (orphan-friendly). Use this for an
--- explicitly separate conversation.
--- @param opts { provider?: string, width?: number }|nil
function Registry.new_session(opts)
    ensure_autocmd()
    local tab = vim.api.nvim_get_current_tabpage()
    local session = Session:new(opts)
    table.insert(sessions, session)
    session:start()
    open_view(tab, session, opts)
end

--- Stop the current tab's session (cancel ACP) and close every view onto it.
--- The default session can be stopped too; a later open recreates one.
function Registry.stop()
    local tab = vim.api.nvim_get_current_tabpage()
    local session = tab_session[tab]
    if not session then
        return
    end

    session:stop()

    -- Close all views pointing at this session, and unassign their tabs.
    for t, s in pairs(tab_session) do
        if s == session then
            local view = views[t]
            if view then
                pcall(function()
                    view:close()
                end)
                views[t] = nil
            end
            tab_session[t] = nil
        end
    end

    -- Drop it from the live list; recreate the default lazily on next open.
    for i, s in ipairs(sessions) do
        if s == session then
            table.remove(sessions, i)
            break
        end
    end
    if session == default_session then
        default_session = nil
    end
end

--- The current tab's session, if any (test/inspection hook).
--- @return agentic.reactive.Session|nil
function Registry.current_session()
    return tab_session[vim.api.nvim_get_current_tabpage()]
end

--- The current tab's view, if any (test/inspection hook).
--- @return agentic.reactive.View|nil
function Registry.current_view()
    return views[vim.api.nvim_get_current_tabpage()]
end

--- Reset all registry state (test hook). Closes any open views first so their
--- windows don't linger as orphans; does NOT cancel sessions' ACP clients.
function Registry._reset()
    for tab, view in pairs(views) do
        pcall(function()
            view:close()
        end)
        views[tab] = nil
    end
    sessions = {}
    default_session = nil
    views = {}
    tab_session = {}
end

return Registry
