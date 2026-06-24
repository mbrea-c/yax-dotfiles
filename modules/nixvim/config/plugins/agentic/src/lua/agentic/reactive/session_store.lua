-- Reactive session state container.
-- Holds nui-components signals that mirror an ACP session's observable state.
-- The ACP bridge mutates this store; the nui-components view subscribes to it.
-- This replaces session_manager's direct buffer writes with declarative state.

local n = require("nui-components")

--- A chat entry as rendered by the reactive view. Tool calls keep their data in
--- the parallel keyed `tool_calls` table (so live updates are O(1)), but appear
--- in this ordered list as a lightweight `tool_call` marker so they render at
--- the point in the conversation where they occurred — not bunched at the end.
--- @class agentic.reactive.ChatEntry
--- @field kind "user" | "agent" | "thought" | "tool_call"
--- @field text? string Present for user/agent/thought entries
--- @field tool_call_id? string Present for tool_call markers; key into tool_calls

--- @class agentic.reactive.SessionStore.Data
--- @field entries agentic.reactive.ChatEntry[] Ordered chat transcript
--- @field tool_calls table<string, agentic.ui.MessageWriter.ToolCallBlock> Keyed by tool_call_id
--- @field tool_call_order string[] Insertion order for stable rendering
--- @field expanded table<string, boolean> Per-tool-call expansion state, keyed by tool_call_id (absent/false = collapsed)
--- @field plan agentic.acp.PlanEntry[] Latest plan snapshot
--- @field status "idle" | "thinking" | "generating" | "busy" Spinner/activity state
--- @field permission agentic.reactive.PendingPermission|nil Active permission prompt
--- @field queued string[] Prompts queued while a turn is in flight (sent in order on turn end)
--- @field hint string Rotating UI hint shown in the sidebar (rotated each turn)
--- @field commands agentic.acp.CompletionItem[] Slash-command completion items (always includes /new)
--- @field meta agentic.reactive.SessionMeta Provider/agent/model/mode metadata

--- @class agentic.reactive.SessionMeta
--- @field provider? string Provider display name (e.g. "Kiro ACP")
--- @field agent? string Agent name + version (e.g. "Kiro CLI Agent v2.8.1")
--- @field model? string Current model id
--- @field mode? string Current mode / agent id
--- @field session_id? string

--- @class agentic.reactive.PendingPermission
--- @field request agentic.acp.RequestPermission
--- @field respond fun(option_id: string|nil): nil

--- Rotating sidebar hints. Short, keybind-oriented tips; one is shown at a time
--- and rotated each turn (see rotate_hint / the controller's turn-end handler).
local HINTS = {
    "Tab / Shift-Tab cycle focus — <C-w> won't reach the floats",
    "za toggles a tool call · zR expand all · zM collapse all",
    "<C-s> submits · <C-x> steers (interrupts the current turn)",
    "<C-c> cancels the running turn",
    ";;t toggles thinking · ;;r restores a past session",
    "Prompts sent mid-turn are queued and run when the turn ends",
    ";;1..;;9 answer a permission prompt by its option number",
    ";;m picks the model · ;;M picks the mode",
}

--- @class agentic.reactive.SessionStore
--- @field signal table The nui-components signal object (one key per Data field)
local SessionStore = {}
SessionStore.__index = SessionStore

--- A random hint from HINTS. Varying by call (not deterministic) is intended —
--- this is UI flavour, not workflow logic.
--- @return string hint
local function random_hint()
    return HINTS[math.random(#HINTS)]
end

--- The always-present `/new` command, in Neovim completion-item shape. Agents
--- may also send `new`; set_commands dedupes so it appears once.
--- @type agentic.acp.CompletionItem
local NEW_COMMAND = {
    word = "new",
    menu = "Start a new session",
    info = "Start a new session",
    kind = "/",
    icase = 1,
}

--- Normalise ACP available-commands into Neovim completion items, mirroring the
--- legacy SlashCommands.setCommands rules: require name+description, skip names
--- with spaces and the agent-internal `clear`, and guarantee `/new` is present.
--- @param available agentic.acp.AvailableCommand[]
--- @return agentic.acp.CompletionItem[]
local function to_completion_items(available)
    local items = {}
    local has_new = false
    for _, cmd in ipairs(available or {}) do
        if
            cmd.name
            and cmd.description
            and not cmd.name:match("%s")
            and cmd.name ~= "clear"
        then
            if cmd.name == "new" then
                has_new = true
            end
            items[#items + 1] = {
                word = cmd.name,
                menu = cmd.description,
                info = cmd.description,
                kind = "/",
                icase = 1,
            }
        end
    end
    if not has_new then
        items[#items + 1] = NEW_COMMAND
    end
    return items
end

--- @return agentic.reactive.SessionStore store
function SessionStore:new()
    --- @type agentic.reactive.SessionStore.Data
    local initial = {
        entries = {},
        tool_calls = {},
        tool_call_order = {},
        expanded = {},
        plan = {},
        status = "idle",
        permission = nil,
        queued = {},
        hint = random_hint(),
        commands = to_completion_items({}),
        meta = {},
    }

    local instance = {
        signal = n.create_signal(initial),
    }

    return setmetatable(instance, self)
end

--- Append a chat entry. Reassigns the list so observers fire (signals react to
--- reference changes, not in-place mutation — verified against nui-components).
--- @param entry agentic.reactive.ChatEntry
function SessionStore:append_entry(entry)
    local next_entries = vim.list_extend({}, self.signal.entries:get_value())
    table.insert(next_entries, entry)
    self.signal.entries = next_entries
end

--- Append text to the last entry when it matches `kind`, else start a new one.
--- Agent/thought chunks stream token-by-token; coalescing avoids one entry per
--- token while still firing the observer on every chunk.
--- @param kind "agent" | "thought"
--- @param text string
function SessionStore:append_streaming_text(kind, text)
    if text == "" then
        return
    end

    local next_entries = vim.list_extend({}, self.signal.entries:get_value())
    local last = next_entries[#next_entries]

    if last and last.kind == kind then
        next_entries[#next_entries] = {
            kind = kind,
            text = last.text .. text,
        }
    else
        table.insert(next_entries, { kind = kind, text = text })
    end

    self.signal.entries = next_entries
end

--- Insert or update a tool call block by id, preserving first-seen order.
--- @param block agentic.ui.MessageWriter.ToolCallBlock
function SessionStore:upsert_tool_call(block)
    local id = block.tool_call_id

    local next_calls = vim.tbl_extend(
        "force",
        {},
        self.signal.tool_calls:get_value()
    )

    local existing = next_calls[id]
    if existing then
        next_calls[id] = vim.tbl_deep_extend("force", existing, block)
    else
        next_calls[id] = block

        local next_order =
            vim.list_extend({}, self.signal.tool_call_order:get_value())
        table.insert(next_order, id)
        self.signal.tool_call_order = next_order

        -- Place a marker in the transcript timeline at the point the tool call
        -- first appeared, so it renders inline with surrounding messages rather
        -- than after them. Subsequent updates only touch the keyed block above.
        local next_entries =
            vim.list_extend({}, self.signal.entries:get_value())
        table.insert(next_entries, { kind = "tool_call", tool_call_id = id })
        self.signal.entries = next_entries
    end

    self.signal.tool_calls = next_calls
end

--- Flip one tool call's expansion. Reassigns the table so the signal fires.
--- @param tool_call_id string
function SessionStore:toggle_tool_call(tool_call_id)
    local next_expanded =
        vim.tbl_extend("force", {}, self.signal.expanded:get_value())
    next_expanded[tool_call_id] = not next_expanded[tool_call_id]
    self.signal.expanded = next_expanded
end

--- Expand or collapse every known tool call at once (expand-all / contract-all).
--- Collapsing resets to an empty table; expanding seeds every ordered id true.
--- @param value boolean
function SessionStore:set_all_expanded(value)
    if not value then
        self.signal.expanded = {}
        return
    end

    local next_expanded = {}
    for _, id in ipairs(self.signal.tool_call_order:get_value()) do
        next_expanded[id] = true
    end
    self.signal.expanded = next_expanded
end

--- @param entries agentic.acp.PlanEntry[]
function SessionStore:set_plan(entries)
    self.signal.plan = entries
end

--- @param status "idle" | "thinking" | "generating" | "busy"
function SessionStore:set_status(status)
    self.signal.status = status
end

--- Merge fields into the session metadata (provider/agent/model/mode).
--- @param meta agentic.reactive.SessionMeta
function SessionStore:set_meta(meta)
    local merged = vim.tbl_extend("force", self.signal.meta:get_value(), meta)
    self.signal.meta = merged
end

--- @param permission agentic.reactive.PendingPermission|nil
function SessionStore:set_permission(permission)
    self.signal.permission = permission
end

--- Explicit getter used by the bridge, kept symmetric with set_permission so
--- the bridge never reaches into signal internals.
--- @return agentic.reactive.PendingPermission|nil
function SessionStore:get_permission()
    return self.signal.permission:get_value()
end

--- Append a prompt to the queue (held while a turn is in flight). Reassigns the
--- list so observers fire; the transcript renders queued prompts distinctly.
--- @param text string
function SessionStore:enqueue_prompt(text)
    local next_queued = vim.list_extend({}, self.signal.queued:get_value())
    table.insert(next_queued, text)
    self.signal.queued = next_queued
end

--- Remove and return the oldest queued prompt, or nil when the queue is empty.
--- @return string|nil text
function SessionStore:dequeue_prompt()
    local current = self.signal.queued:get_value()
    if #current == 0 then
        return nil
    end
    local next_queued = vim.list_extend({}, current)
    local text = table.remove(next_queued, 1)
    self.signal.queued = next_queued
    return text
end

--- Drop all queued prompts (e.g. on explicit cancel / reset).
function SessionStore:clear_queue()
    self.signal.queued = {}
end

--- Pick a fresh random hint for the sidebar. Called on each turn end.
function SessionStore:rotate_hint()
    self.signal.hint = random_hint()
end

--- Replace the slash-command list from an ACP available_commands_update.
--- Normalised + always includes /new (see to_completion_items).
--- @param available agentic.acp.AvailableCommand[]
function SessionStore:set_commands(available)
    self.signal.commands = to_completion_items(available)
end

--- Current completion items. Read synchronously by the prompt's completefunc,
--- so it returns the raw value (not the SignalValue).
--- @return agentic.acp.CompletionItem[]
function SessionStore:get_commands()
    return self.signal.commands:get_value()
end

--- Clear all session state back to the initial snapshot (e.g. on /new).
function SessionStore:reset()
    self.signal.entries = {}
    self.signal.tool_calls = {}
    self.signal.tool_call_order = {}
    self.signal.expanded = {}
    self.signal.plan = {}
    self.signal.status = "idle"
    self.signal.permission = nil
    self.signal.queued = {}
    -- meta (provider/agent) persists across reset: it belongs to the client,
    -- not the session, and is re-applied when a new session is created.
end

return SessionStore
