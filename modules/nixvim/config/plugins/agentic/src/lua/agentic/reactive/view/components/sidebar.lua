-- Sidebar component: the right metadata column — session info, the UI-toggle
-- checkboxes (thinking / diffs / prettify / follow), rotating hint, Tasks/plan,
-- and the permission block. A container Component; children handle their own
-- reactive rendering.
--
-- Width is a fixed fraction of the panel width, clamped to [min, max], so the
-- main column flexes into the rest.

local Component = require("nui-components.component")
local n = require("nui-components")
local Render = require("agentic.reactive.view.render")

local SIDEBAR_DEFAULT_RATIO = 0.3

--- @class agentic.reactive.view.SidebarComponent: nui-components.Component
local SidebarComponent = Component:extend("SidebarComponent")

--- @param props { store: agentic.reactive.SessionStore, ui: table, width?: integer, min_width?: integer, max_width?: integer }
function SidebarComponent:init(props)
  local width = props.width or 100
  local min = props.min_width or 22
  local max = props.max_width or 40
  local store = props.store
  local ui = props.ui

  local function sidebar_width()
    local desired = math.floor(width * SIDEBAR_DEFAULT_RATIO)
    local clamped = math.max(min, math.min(max, desired))
    return math.min(clamped, math.floor(width / 2))
  end

  local children = {
    n.paragraph({
      id = "session",
      size = store.signal.meta
        :map(function(meta)
          local n_lines = 0
          for _ in pairs(meta or {}) do
            n_lines = n_lines + 1
          end
          return math.min(math.max(n_lines, 1), 4) + 2
        end)
        :start_with(3),
      lines = Render.session_lines(store),
      is_focusable = false,
      border_label = "Session",
    }),
    n.checkbox({
      id = "toggle_thoughts",
      size = 1,
      label = "Show thinking",
      value = ui.show_thoughts,
      on_change = function(checked)
        ui.show_thoughts = checked
      end,
      is_focusable = false,
    }),
    n.checkbox({
      id = "toggle_diffs",
      size = 1,
      label = "Show edit diffs",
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
      value = ui.follow,
      on_change = function(checked)
        ui.follow = checked
      end,
      is_focusable = false,
    }),
    n.paragraph({
      id = "hint",
      fill = false,
      size = 4,
      lines = Render.hint_lines(store),
      is_focusable = false,
      border_label = "Hint",
      on_mount = function(component)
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
      size = store.signal.permission
        :map(function(perm)
          if not perm then
            return 3
          end
          return #perm.request.options + 5
        end)
        :start_with(3),
      lines = Render.permission_lines(store),
      is_focusable = false,
      border_label = "Permissions",
    }),
  }

  SidebarComponent.super.init(self, {
    store = store,
    ui = ui,
    width = width,
    min_width = min,
    max_width = max,
    direction = "column",
    children = children,
    size = sidebar_width(),
    is_focusable = false,
  })
end

--- @return { store: string, ui: string, width: string|string[], min_width: string|string[], max_width: string|string[] }
function SidebarComponent:prop_types()
  return {
    store = "table",
    ui = "table",
    width = { "number", "nil" },
    min_width = { "number", "nil" },
    max_width = { "number", "nil" },
  }
end

return SidebarComponent
