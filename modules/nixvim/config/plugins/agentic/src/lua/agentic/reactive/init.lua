-- Public entry point for the reactive (nui-components) UI experiment.
-- Delegates to the Registry, which owns sessions + per-tab views. By default all
-- tabs view one shared session; additional sessions are explicit (new_session).
--
-- Kept separate from the legacy agentic.init API so the experiment can live
-- alongside the existing UI without interfering with it.

local Registry = require("agentic.reactive.registry")
local Config = require("agentic.config")

--- @class agentic.reactive
local M = {}

--- Open a reactive panel in the current tab, viewing the tab's session (the
--- shared default unless this tab was pointed at another session).
--- @param opts { provider?: string, width?: number }|nil
function M.open(opts)
    Registry.open(opts)
end

--- Close the current tab's panel view. The session keeps running.
function M.close()
    Registry.close()
end

--- Toggle the current tab's panel view.
--- @param opts { provider?: string, width?: number }|nil
function M.toggle(opts)
    Registry.toggle(opts)
end

--- Create a separate session and view it in the current tab. The previously
--- viewed session keeps running.
--- @param opts { provider?: string, width?: number }|nil
function M.new_session(opts)
    Registry.new_session(opts)
end

--- Stop the current tab's session (cancel ACP) and close its views.
function M.stop()
    Registry.stop()
end

--- Register the :AgenticReactive* user commands. Call from your config.
function M.setup()
    -- :AgenticReactive [provider]  → open (optional provider name argument)
    vim.api.nvim_create_user_command("AgenticReactive", function(cmd)
        local provider = cmd.args ~= "" and cmd.args or nil
        M.open({ provider = provider })
    end, {
        nargs = "?",
        complete = function()
            return vim.tbl_keys(Config.acp_providers or {})
        end,
        desc = "Open the reactive Agentic panel (optional: provider name)",
    })

    vim.api.nvim_create_user_command("AgenticReactiveClose", function()
        M.close()
    end, { desc = "Close the reactive Agentic panel" })

    vim.api.nvim_create_user_command("AgenticReactiveToggle", function()
        M.toggle()
    end, { desc = "Toggle the reactive Agentic panel" })

    -- :AgenticReactiveNewSession [provider]  → fresh session in this tab
    vim.api.nvim_create_user_command("AgenticReactiveNewSession", function(cmd)
        local provider = cmd.args ~= "" and cmd.args or nil
        M.new_session({ provider = provider })
    end, {
        nargs = "?",
        complete = function()
            return vim.tbl_keys(Config.acp_providers or {})
        end,
        desc = "Open a separate reactive session in this tab (optional: provider)",
    })

    vim.api.nvim_create_user_command("AgenticReactiveStop", function()
        M.stop()
    end, { desc = "Stop this tab's reactive session and close its views" })
end

return M
