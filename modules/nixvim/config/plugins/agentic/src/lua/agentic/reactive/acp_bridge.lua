-- Bridges the kept ACP layer to the reactive store.
-- Builds the agentic.acp.ClientHandlers table that ACPClient:create_session
-- expects, routing every protocol callback into SessionStore mutations.
-- This is the reactive replacement for SessionManager:_build_handlers.

local Logger = require("agentic.utils.logger")
local SessionStore = require("agentic.reactive.session_store")

--- @class agentic.reactive.AcpBridge
local AcpBridge = {}

-- ── Kiro task-list adapter ──────────────────────────────────────────────────
--
-- ACP HAS a standard plan channel (sessionUpdate="plan" → PlanEntry[]), which we
-- handle in apply_session_update and surface in the Tasks sidebar. But Kiro does
-- NOT emit plan updates — it ships its todo list as a regular TOOL CALL (a
-- Kiro-internal "task list" tool). Plans are optional in ACP, so this is a
-- legitimate-but-non-standard choice; a generic ACP client sees nothing in the
-- plan channel. This adapter recognizes that tool call and mirrors its tasks
-- into the plan store so the Tasks sidebar populates (the tool call still also
-- renders inline in the transcript).
--
-- Identified structurally (not by tool name, which we don't retain): the tool's
-- `output.items[].Json.tasks` is a list of { id, task_description, completed },
-- carrying the LIVE completion state — so it updates as Kiro progresses (each
-- create/update/complete call re-emits the full list). We also fall back to
-- `input.tasks` ({ task_description, details }) for the create call before output
-- lands, though those have no completion state (all pending).

--- Extract a plan (agentic.acp.PlanEntry[]) from a Kiro task-list tool call, or
--- nil if this tool call isn't one. Prefers `output` (has completion state).
--- @param tc table tool call block (with .input / .output)
--- @return agentic.acp.PlanEntry[]|nil
local function kiro_tasks_to_plan(tc)
    -- Prefer output.items[*].Json.tasks (live completed flags).
    local out = type(tc.output) == "table" and tc.output or nil
    local items = out and out.items
    if type(items) == "table" then
        for _, item in ipairs(items) do
            local json = type(item) == "table" and item.Json
            local tasks = type(json) == "table" and json.tasks
            if type(tasks) == "table" and #tasks > 0 then
                local plan = {}
                for _, t in ipairs(tasks) do
                    plan[#plan + 1] = {
                        content = t.task_description or t.content or "(task)",
                        status = t.completed and "completed" or "pending",
                        priority = "medium",
                    }
                end
                return plan
            end
        end
    end

    -- Fallback: input.tasks (create call, before output) — no completion state.
    local input = type(tc.input) == "table" and tc.input or nil
    local in_tasks = input and input.tasks
    if type(in_tasks) == "table" and #in_tasks > 0 then
        local plan = {}
        for _, t in ipairs(in_tasks) do
            plan[#plan + 1] = {
                content = t.task_description or t.content or "(task)",
                status = "pending",
                priority = "medium",
            }
        end
        return plan
    end

    return nil
end

--- Map an ACP session/update message onto store mutations.
--- Tool calls and permissions arrive via dedicated handlers, so this only
--- handles message/thought chunks, plans, and activity status.
---
--- During restore (load_session) the provider REPLAYS the whole history through
--- these same updates. `restoring` suppresses the activity-status mutations so
--- the spinner doesn't flap "generating/thinking" for a finished conversation;
--- the transcript text is still appended so history renders.
--- @param store agentic.reactive.SessionStore
--- @param update agentic.acp.SessionUpdateMessage
--- @param restoring boolean
local function apply_session_update(store, update, restoring)
    local kind = update.sessionUpdate

    if kind == "agent_message_chunk" then
        if not restoring then
            store:set_status("generating")
        end
        if update.content and update.content.text then
            store:append_streaming_text("agent", update.content.text)
        end
    elseif kind == "agent_thought_chunk" then
        if not restoring then
            store:set_status("thinking")
        end
        if update.content and update.content.text then
            store:append_streaming_text("thought", update.content.text)
        end
    elseif kind == "user_message_chunk" then
        local content = update.content
        if content and content.type == "text" and content.text ~= "" then
            store:append_entry({ kind = "user", text = content.text })
        end
    elseif kind == "plan" then
        -- Standard ACP plan channel — authoritative (see set_plan source rules).
        store:set_plan(update.entries, "acp")
    elseif kind == "available_commands_update" then
        store:set_commands(update.availableCommands)
    else
        -- mode/model/command/usage/info updates are config-plane, not transcript.
        -- The reactive view does not render them yet; log for visibility.
        Logger.debug("acp_bridge: unhandled session update '" .. tostring(kind) .. "'")
    end
end

--- Build the ACP client handlers backed by a reactive store.
--- @param store agentic.reactive.SessionStore
--- @param opts? { is_restoring?: fun(): boolean } predicate read per-update; when
---  it returns true (load_session replay in flight) status mutations are skipped
--- @return agentic.acp.ClientHandlers handlers
function AcpBridge.build_handlers(store, opts)
    opts = opts or {}
    local is_restoring = opts.is_restoring or function()
        return false
    end

    --- @type agentic.acp.ClientHandlers
    local handlers = {
        on_session_update = function(update)
            apply_session_update(store, update, is_restoring())
        end,

        on_tool_call = function(tool_call)
            store:upsert_tool_call(tool_call)
            -- Mirror a Kiro task-list tool call into the plan store (Kiro doesn't
            -- use ACP's plan channel; see kiro_tasks_to_plan). Source "tool" defers
            -- to a real ACP plan if the agent ever sends one (set_plan rules).
            local plan = kiro_tasks_to_plan(tool_call)
            if plan then
                store:set_plan(plan, "tool")
            end
        end,

        on_tool_call_update = function(tool_call_update)
            store:upsert_tool_call(tool_call_update)
            -- Re-mirror on updates so task completion state tracks live. The
            -- store keeps the FULL tool call (upsert merges), so read it back to
            -- get input+output together rather than just this delta.
            local merged = store.signal.tool_calls:get_value()[tool_call_update.tool_call_id]
            local plan = kiro_tasks_to_plan(merged or tool_call_update)
            if plan then
                store:set_plan(plan, "tool")
            end

            local status = tool_call_update.status
            if status == "completed" or status == "failed" then
                -- A terminal tool status means its permission request (anywhere
                -- in the queue, not just the head) is moot. Remove it from the
                -- queue and answer it `cancelled` so the agent's request id isn't
                -- left waiting. remove_* takes it out of the queue; respond only
                -- answers the agent (it does NOT touch the queue), so there's no
                -- double-pop.
                local removed = store:remove_permission_for_tool_call(
                    tool_call_update.tool_call_id
                )
                if removed then
                    removed.respond(nil)
                end
                if not store:get_permission() then
                    store:set_status("generating")
                end
            end
        end,

        on_request_permission = function(request, callback)
            -- Permission mode may auto-answer this request (Auto / Allow-edits)
            -- by selecting one of the agent's OWN allow options. We still want the
            -- tool call to render (the user should see what was auto-allowed) —
            -- but that arrives via on_tool_call/on_tool_call_update, not here, so
            -- auto-answering simply skips the enqueue + surfacing. If no option is
            -- chosen (Normal, or no allow option offered), fall through to the
            -- queue as before. See PERMISSION_MODES in session_store.lua.
            local auto_id =
                SessionStore.auto_option_for(request, store:get_permission_mode())
            if auto_id then
                callback(auto_id)
                return
            end

            store:set_status("idle")
            -- Enqueue (never overwrite): the agent may have several requests in
            -- flight at once. Each keeps its own respond closure that answers
            -- ONLY the agent. Queue removal is the caller's job (pop on a user
            -- answer; remove_* on a terminal status) so respond can't double-pop.
            -- See the queue-pattern note in session_store.lua.
            store:enqueue_permission({
                request = request,
                respond = function(option_id)
                    callback(option_id)
                end,
            })
        end,

        on_error = function(err)
            Logger.debug("acp_bridge: agent error ", err)
            store:set_status("idle")
            store:append_entry({
                kind = "agent",
                text = "🐞 Agent Error: " .. vim.inspect(err),
            })
        end,
    }

    return handlers
end

return AcpBridge
