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
--- @field permission agentic.reactive.PendingPermission|nil HEAD of the permission queue (the one shown); nil when none pending
--- @field permission_count integer How many permission requests are pending (head + waiting), for "1 of N" display
--- @field queued string[] Prompts queued while a turn is in flight (sent in order on turn end)
--- @field hint string Rotating UI hint shown in the sidebar (rotated each turn)
--- @field commands agentic.acp.CompletionItem[] Slash-command completion items (always includes /new)
--- @field meta agentic.reactive.SessionMeta Provider/agent/model/mode metadata
--- @field permission_mode agentic.reactive.PermissionMode How incoming permission requests are answered (see PERMISSION_MODES)

--- @class agentic.reactive.SessionMeta
--- @field provider? string Provider display name (e.g. "Kiro ACP")
--- @field agent? string Agent name + version (e.g. "Kiro CLI Agent v2.8.1")
--- @field model? string Current model id
--- @field mode? string Current mode / agent id
--- @field session_id? string

--- @class agentic.reactive.PendingPermission
--- @field request agentic.acp.RequestPermission
--- @field respond fun(option_id: string|nil): nil

-- ── Response-bearing requests: the queue pattern ────────────────────────────
--
-- Some agent→client ACP requests REQUIRE a response: the agent blocks on its
-- JSON-RPC id until we answer. `session/request_permission` is the only one the
-- UI currently mediates (fs/read|write are answered directly in ACPClient, not
-- here). The agent can fire MANY at once — e.g. a read tool without trusted
-- permission reading 5 files spawns 5 concurrent permission requests.
--
-- THE BUG THIS PREVENTS: a single-slot `permission` field made each new request
-- overwrite the previous one. The overwritten request's `respond` closure was
-- lost, so its agent-side id was never answered → that tool call hung in
-- `pending` forever, and the prompt for it never reached the user.
--
-- THE PATTERN: hold ALL unanswered requests in a FIFO queue. Each carries its
-- own `respond` closure (which closes over the correct JSON-RPC id in
-- ACPClient), so none is ever dropped. Exactly one — the head — is surfaced at
-- a time (`signal.permission`); answering it pops the head, fires that one's
-- respond, and promotes the next. Removal-by-id (terminal tool status) answers
-- the removed request `cancelled` so the agent is never left waiting.
--
-- This is the reusable shape for ANY future response-bearing request the UI
-- mediates: never store a single in-flight obligation in a scalar slot; queue
-- them, surface one, and guarantee every queued closure is eventually called
-- (answered or cancelled). See AcpBridge.on_request_permission for the producer
-- and Session:respond_permission for the consumer.

--- Rotating sidebar hints. Short, keybind-oriented tips; one is shown at a time
--- and rotated each turn (see rotate_hint / the controller's turn-end handler).
local HINTS = {
    "Tab / Shift-Tab cycle focus — <C-w> won't reach the floats",
    "za toggles a tool call · zR expand all · zM collapse all",
    "<C-s> submits · <C-x> steers (interrupts the current turn)",
    "<C-c> cancels the running turn",
    ";;t thinking · ;;d edit diffs · ;;c prettify markdown · ;;f follow",
    "Prompts sent mid-turn are queued and run when the turn ends",
    ";;1..;;9 answer a permission prompt by its option number",
    ";;m picks the model · ;;M picks the mode",
    ";;p cycles permission mode (ask · auto · allow-edits)",
}

-- ── Permission modes ────────────────────────────────────────────────────────
--
-- A session-level policy for how incoming `session/request_permission` requests
-- are answered, analogous to Claude Code's permission modes. The mode lives in
-- the store (session-scoped, shared across views, rendered in the sidebar), and
-- is consulted by AcpBridge.on_request_permission via `auto_option_for`.
--
--   normal      — every request is surfaced to the user (today's behaviour).
--   auto        — auto-allow ALL requests.
--   allow_edits — auto-allow EDIT tool calls; everything else is surfaced.
--
-- Auto-allowing never fabricates an outcome: it selects one of the request's OWN
-- options (preferring kind "allow_once", else "allow_always"). If a request
-- carries no allow option, it falls through to the user regardless of mode — we
-- never invent an optionId the agent didn't offer.
--
-- WHY allow_ONCE, not allow_always: "allow_always" tells the AGENT to persist a
-- standing grant for that tool. If the mode auto-selected it, switching back to
-- Normal would NOT restore prompting — the agent keeps the permanent grant and
-- runs the tool unprompted forever. "allow_once" grants exactly this invocation,
-- so the mode is the only thing keeping tools auto-allowed: turn it off and the
-- next request prompts again. The mode must be fully reversible.
--- @alias agentic.reactive.PermissionMode "normal" | "auto" | "allow_edits"

--- Ordered for cycling in the UI (e.g. a ;;p keybind steps through these).
--- @type agentic.reactive.PermissionMode[]
local PERMISSION_MODES = { "normal", "auto", "allow_edits" }

--- Short human label per mode for the sidebar.
--- @type table<agentic.reactive.PermissionMode, string>
local PERMISSION_MODE_LABEL = {
    normal = "Normal (ask)",
    auto = "Auto (allow all)",
    allow_edits = "Allow edits",
}

--- Pick the agent-offered option to auto-select for `request` under `mode`, or
--- nil to surface the request to the user. Pure (no store access) so it's unit-
--- testable. Prefers an "allow_once" option, then "allow_always" (see the WHY
--- note above — once keeps the mode reversible); returns nil if the mode doesn't
--- auto-allow this request or no allow option exists.
--- @param request agentic.acp.RequestPermission
--- @param mode agentic.reactive.PermissionMode
--- @return string|nil option_id
local function auto_option_for(request, mode)
    if mode == "normal" or not request then
        return nil
    end

    if mode == "allow_edits" then
        local tc = request.toolCall
        if not (tc and tc.kind == "edit") then
            return nil -- only edits auto-allow in this mode
        end
    end
    -- mode == "auto" allows everything; allow_edits has passed the edit gate.

    -- Match on the ACP-standard PermissionOptionKind (verified against the spec:
    -- allow_once/allow_always/reject_once/reject_always, snake_case, NOT provider-
    -- specific). The spec calls `kind` a "hint", though, so a provider COULD omit
    -- or mis-set it: if no allow_* kind is found we return nil and surface the
    -- request to the user — never guess an option to auto-allow.
    local fallback
    for _, opt in ipairs(request.options or {}) do
        if opt.kind == "allow_once" then
            return opt.optionId -- reversible grant, prefer it (see WHY note)
        elseif opt.kind == "allow_always" and not fallback then
            fallback = opt.optionId -- only if the agent offers no once-option
        end
    end
    return fallback
end

--- @class agentic.reactive.SessionStore
--- @field signal table The nui-components signal object (one key per Data field)
--- @field _permission_queue agentic.reactive.PendingPermission[] FIFO of pending permission requests; signal.permission mirrors the head (see the queue-pattern note above)
local SessionStore = {}
SessionStore.__index = SessionStore

-- Expose the mode metadata + pure decision on the module for the bridge, the
-- view (sidebar label / cycle), and unit tests.
SessionStore.PERMISSION_MODES = PERMISSION_MODES
SessionStore.PERMISSION_MODE_LABEL = PERMISSION_MODE_LABEL
SessionStore.auto_option_for = auto_option_for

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
        permission_count = 0,
        queued = {},
        hint = random_hint(),
        commands = to_completion_items({}),
        meta = {},
        permission_mode = "normal",
    }

    local instance = {
        signal = n.create_signal(initial),
        _permission_queue = {},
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

--- Set the task/plan list, recording its SOURCE so two providers of plan data
--- don't clobber each other. The standard ACP plan channel ("acp") is
--- authoritative: once an agent has sent a real ACP plan, the Kiro tool-call
--- mirror ("tool") must NOT overwrite it (they'd otherwise last-writer-win on the
--- single plan slot). Same-source updates always replace (ACP's contract is "send
--- the full list each time", and Kiro re-emits its full list per call).
--- @param entries agentic.acp.PlanEntry[]
--- @param source "acp" | "tool" | nil  Defaults to "acp" (the standard channel).
--- @return boolean applied  false if a lower-priority source was ignored
function SessionStore:set_plan(entries, source)
    source = source or "acp"
    -- A "tool"-sourced plan defers to an already-established "acp" plan.
    if source == "tool" and self._plan_source == "acp" then
        return false
    end
    self._plan_source = source
    self.signal.plan = entries
    return true
end

-- ── Kiro task-list tool (stateful) ──────────────────────────────────────────
--
-- Kiro doesn't use ACP's plan channel; it drives a STATEFUL task-list tool with
-- commands. We keep the canonical task list here (id-ordered) and re-project it
-- into the plan signal (source "tool") after each command, so completion deltas
-- are applied against remembered state:
--   create   — input.tasks = [{ task_description, ... }]; (re)establishes the
--              list. ids are assigned 1..N (Kiro's output uses string ids "1"..).
--   complete — input.completed_task_ids = ["1","3"]; marks those done. Output is
--              EMPTY on this command, so it MUST be applied from input against
--              the remembered list (the bug this fixes).
--   update   — input.tasks may replace/extend; treated like create if present.
-- Unknown/!tool commands are ignored. Defers to an ACP plan via set_plan source.

--- Apply a Kiro task-list tool-call input to the remembered task state and
--- re-project the plan. Returns true if this was a recognized task command.
--- @param input table the tool call's rawInput (.command, .tasks, .completed_task_ids)
--- @return boolean handled
function SessionStore:apply_kiro_task_command(input)
    if type(input) ~= "table" or type(input.command) ~= "string" then
        return false
    end
    local cmd = input.command

    if cmd == "create" or cmd == "update" then
        local tasks = input.tasks
        if type(tasks) ~= "table" then
            return false
        end
        -- (Re)build the id-ordered task list. Kiro numbers tasks "1".."N".
        local list = {}
        for i, t in ipairs(tasks) do
            list[#list + 1] = {
                id = tostring(i),
                content = t.task_description or t.content or "(task)",
                completed = t.completed == true,
            }
        end
        self._kiro_tasks = list
    elseif cmd == "complete" then
        local ids = input.completed_task_ids
        if type(ids) ~= "table" or not self._kiro_tasks then
            return false
        end
        local done = {}
        for _, id in ipairs(ids) do
            done[tostring(id)] = true
        end
        for _, t in ipairs(self._kiro_tasks) do
            if done[t.id] then
                t.completed = true
            end
        end
    else
        return false -- unrecognized command (e.g. delete/clear not yet modeled)
    end

    -- Project to PlanEntry[] and publish via the source-aware setter.
    local plan = {}
    for _, t in ipairs(self._kiro_tasks or {}) do
        plan[#plan + 1] = {
            content = t.content,
            status = t.completed and "completed" or "pending",
            priority = "medium",
        }
    end
    self:set_plan(plan, "tool")
    return true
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

--- Publish the head of the permission queue to the reactive signals so the view
--- shows the current request + a "1 of N" count. Private; every queue mutation
--- ends by calling this. See the queue-pattern note near PendingPermission.
--- @private
function SessionStore:_publish_permission_head()
    self.signal.permission = self._permission_queue[1]
    self.signal.permission_count = #self._permission_queue
end

--- Current permission mode (read synchronously by the bridge to decide whether
--- to auto-answer an incoming request).
--- @return agentic.reactive.PermissionMode
function SessionStore:get_permission_mode()
    return self.signal.permission_mode:get_value()
end

--- Set the permission mode (validated against PERMISSION_MODES; ignored if not).
--- @param mode agentic.reactive.PermissionMode
function SessionStore:set_permission_mode(mode)
    if PERMISSION_MODE_LABEL[mode] then
        self.signal.permission_mode = mode
    end
end

--- Advance to the next permission mode (for a cycle keybind) and return it.
--- @return agentic.reactive.PermissionMode mode the new mode
function SessionStore:cycle_permission_mode()
    local current = self.signal.permission_mode:get_value()
    local idx = 1
    for i, m in ipairs(PERMISSION_MODES) do
        if m == current then
            idx = i
            break
        end
    end
    local next_mode = PERMISSION_MODES[(idx % #PERMISSION_MODES) + 1]
    self.signal.permission_mode = next_mode
    return next_mode
end

--- Enqueue a permission request (FIFO). Never overwrites an in-flight request —
--- that was the bug. The head is surfaced; the rest wait their turn.
--- @param permission agentic.reactive.PendingPermission
function SessionStore:enqueue_permission(permission)
    table.insert(self._permission_queue, permission)
    self:_publish_permission_head()
end

--- The currently-shown (head) permission, or nil when the queue is empty.
--- @return agentic.reactive.PendingPermission|nil
function SessionStore:get_permission()
    return self._permission_queue[1]
end

--- Remove the head permission (it has been answered by the caller) and promote
--- the next. The caller is responsible for having invoked the head's `respond`;
--- this only manages the queue. Returns the removed head, or nil if empty.
--- @return agentic.reactive.PendingPermission|nil removed
function SessionStore:pop_permission()
    local removed = table.remove(self._permission_queue, 1)
    self:_publish_permission_head()
    return removed
end

--- Remove (and return) the queued permission whose tool call matches `id`,
--- wherever it sits in the queue — used when a tool reaches a terminal status
--- before the user answered. The caller answers the removed request `cancelled`
--- so the agent is never left waiting. Returns nil if none matched.
--- @param tool_call_id string
--- @return agentic.reactive.PendingPermission|nil removed
function SessionStore:remove_permission_for_tool_call(tool_call_id)
    for i, p in ipairs(self._permission_queue) do
        local tc = p.request and p.request.toolCall
        if tc and tc.toolCallId == tool_call_id then
            local removed = table.remove(self._permission_queue, i)
            self:_publish_permission_head()
            return removed
        end
    end
    return nil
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

--- Answer every queued permission `cancelled` and empty the queue. Used on
--- reset/teardown so no agent-side request is left waiting (its id would hang
--- forever). respond(nil) sends the cancelled outcome (see acp_bridge).
function SessionStore:drain_permissions()
    for _, p in ipairs(self._permission_queue) do
        pcall(p.respond, nil)
    end
    self._permission_queue = {}
    self:_publish_permission_head()
end

--- Clear all session state back to the initial snapshot (e.g. on /new).
function SessionStore:reset()
    self.signal.entries = {}
    self.signal.tool_calls = {}
    self.signal.tool_call_order = {}
    self.signal.expanded = {}
    self.signal.plan = {}
    self._plan_source = nil -- forget which source owned the plan
    self._kiro_tasks = nil -- forget remembered Kiro task-list state
    self.signal.status = "idle"
    self.signal.queued = {}
    -- Cancel + clear pending permissions so the agent isn't left waiting; this
    -- also resets signal.permission / permission_count via _publish.
    self:drain_permissions()
    -- meta (provider/agent) persists across reset: it belongs to the client,
    -- not the session, and is re-applied when a new session is created.
end

return SessionStore
