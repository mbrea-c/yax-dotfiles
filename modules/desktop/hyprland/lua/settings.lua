hl.config({
  general = {
    gaps_out = 8,
    gaps_in = 4,
  },

  decoration = {
    rounding = 5,
  },

  misc = {
    force_default_wallpaper = 0,
  },

  input = {
    touchpad = {
      natural_scroll = true,
    },
    kb_options = "compose:ralt",
  },

  dwindle = {
    preserve_split = true,
  },
})

-- Define the curve name first
-- hl.curve("default", { type = "bezier", points = { { 0.12, 0.92 }, { 0.08, 1.0 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 1, bezier = "default" })

-- Allowed numbered workspaces. Nearest IDs win; ties go to the lower ID.
-- Named and special/scratchpad workspaces are exempt.
---@type integer[]
local allowed_workspaces = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }

---@type MonitorProfile[]
local monitor_profiles = {
  {
    monitors = {
      { desc = "BOE 0x0BC9" },
      { desc = "Dell Inc. DELL S2721DGF GV1KT83" },
    },
    config = function()
      hl.workspace_rule({ workspace = "1", monitor = "desc:BOE 0x0BC9", default = true })
      hl.workspace_rule({ workspace = "2", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "3", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "4", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "5", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "6", monitor = "desc:Dell Inc. DELL S2721DGF GV1KT83", default = true })
      hl.workspace_rule({ workspace = "7", monitor = "desc:Dell Inc. DELL S2721DGF GV1KT83" })
      hl.workspace_rule({ workspace = "8", monitor = "desc:Dell Inc. DELL S2721DGF GV1KT83" })
      hl.workspace_rule({ workspace = "9", monitor = "desc:Dell Inc. DELL S2721DGF GV1KT83" })
      hl.workspace_rule({ workspace = "10", monitor = "desc:Dell Inc. DELL S2721DGF GV1KT83" })

      hl.monitor({
        output = "desc:BOE 0x0BC9",
        mode = "2560x1600@165.00Hz",
        position = "0x440",
        scale = 1.60,
      })
      hl.monitor({
        output = "desc:Dell Inc. DELL S2721DGF GV1KT83",
        mode = "2560x1440@143.91Hz",
        position = "1600x0",
        scale = 1,
      })
    end,
  },
  {
    monitors = {
      { desc = "BOE 0x0BC9" },
    },
    config = function()
      hl.workspace_rule({ workspace = "1", monitor = "desc:BOE 0x0BC9", default = true })
      hl.workspace_rule({ workspace = "2", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "3", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "4", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "5", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "6", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "7", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "8", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "9", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "10", monitor = "desc:BOE 0x0BC9" })

      hl.monitor({
        output = "desc:BOE 0x0BC9",
        mode = "2560x1600@165.00Hz",
        position = "0x0",
        scale = 1.33,
      })
    end,
  },
  {
    -- minikit - Framework 13 11th gen laptop
    monitors = {
      { desc = "BOE 0x095F" },
    },
    config = function()
      hl.workspace_rule({ workspace = "1", monitor = "desc:BOE 0x0BC9", default = true })
      hl.workspace_rule({ workspace = "2", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "3", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "4", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "5", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "6", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "7", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "8", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "9", monitor = "desc:BOE 0x0BC9" })
      hl.workspace_rule({ workspace = "10", monitor = "desc:BOE 0x0BC9" })

      hl.monitor({
        output = "desc:BOE 0x095F",
        mode = "2256x1504@59.999Hz",
        position = "0x0",
        scale = 1.33,
      })
    end,
  },
}

---@class MonitorMatcher
---@field desc? string
---@field name? string

---@class MonitorProfile
---@field monitors? MonitorMatcher[]
---@field config function

---@param monitor HL.Monitor
---@param profile MonitorMatcher[]
---@return integer?
local function monitor_matches_profile(monitor, profile)
  for i, mon_matcher in ipairs(profile) do
    if mon_matcher.desc ~= nil and mon_matcher.desc == monitor.description then
      return i
    end
    if mon_matcher.name ~= nil and mon_matcher.name == monitor.name then
      return i
    end
  end
  return nil
end

---@param active_monitors HL.Monitor[]
---@param profile MonitorProfile
---@return boolean
local function matches_profile(active_monitors, profile)
  if profile.monitors == nil then
    return true
  end

  local found = {}

  for _, mon in ipairs(active_monitors) do
    local match = monitor_matches_profile(mon, profile.monitors)
    if match == nil then
      return false
    end

    if found[match] ~= nil then
      return false
    end

    found[match] = true
  end

  for i, _ in ipairs(profile.monitors) do
    if found[i] == nil then
      return false
    end
  end

  return true
end

---@param profiles MonitorProfile[]
local function apply_monitor_profiles(profiles)
  local active_monitors = hl.get_monitors()

  for _, profile in ipairs(profiles) do
    if matches_profile(active_monitors, profile) then
      profile.config()
      return
    end
  end
end

hl.on("monitor.added", function()
  apply_monitor_profiles(monitor_profiles)
end)
hl.on("monitor.removed", function()
  apply_monitor_profiles(monitor_profiles)
end)

apply_monitor_profiles(monitor_profiles)

assert(#allowed_workspaces > 0, "allowed_workspaces must not be empty")
for _, id in ipairs(allowed_workspaces) do
  assert(type(id) == "number" and id > 0 and id % 1 == 0, "allowed_workspaces must contain positive integer IDs")
end
table.sort(allowed_workspaces) -- Lower IDs win ties.

---Find the nearest allowed ID that is not active on another monitor.
---@param workspace HL.Workspace
---@return integer?
local function closest_allowed_workspace(workspace)
  ---@type integer?, number?
  local closest, distance
  for _, id in ipairs(allowed_workspaces) do
    local target = hl.get_workspace(id)
    local available = not target or not target.active or target.monitor == workspace.monitor
    local delta = math.abs(id - workspace.id)
    if available and (not distance or delta < distance) then
      closest, distance = id, delta
    end
  end
  return closest
end

---Move a numbered workspace's windows and active monitor to the nearest allowed ID.
---@param workspace HL.Workspace
---@return nil
local function repair_workspace(workspace)
  if not workspace.id or workspace.id <= 0 then
    return -- Named and special workspaces are exempt.
  end

  local id = closest_allowed_workspace(workspace)
  if not id or id == workspace.id then
    return
  end

  local target = hl.get_workspace(id)
  if not target then
    hl.dispatch(hl.dsp.workspace.change_id({ workspace = workspace, id = id }))
    return
  end

  local monitor = workspace.monitor
  local was_active = monitor and monitor.active_workspace == workspace
  for _, window in ipairs(hl.get_workspace_windows(workspace)) do
    hl.dispatch(hl.dsp.window.move({ window = window, workspace = id, follow = false }))
  end
  if was_active then
    if target.monitor ~= monitor then
      hl.dispatch(hl.dsp.workspace.move({ workspace = target, monitor = monitor }))
    end
    monitor:set_workspace({ workspace = target.name })
  end
end

---Repair all numbered workspaces while preserving keyboard focus.
---@return nil
local function reconcile_workspaces()
  local window, monitor = hl.get_active_window(), hl.get_active_monitor()
  for _, workspace in ipairs(hl.get_workspaces()) do
    repair_workspace(workspace)
  end

  -- Switching another monitor's workspace can steal keyboard focus.
  if window and window.mapped and window.workspace and window.workspace.active then
    if hl.get_active_window() ~= window then
      hl.dispatch(hl.dsp.focus({ window = window }))
    end
  elseif monitor and hl.get_active_monitor() ~= monitor then
    hl.dispatch(hl.dsp.focus({ monitor = monitor }))
  end
end

local repair_pending = false

---Coalesce workspace repairs and run them after the current event completes.
---@return nil
local function schedule_workspace_repair()
  if repair_pending or #hl.get_monitors() == 0 then
    return
  end
  repair_pending = true
  -- Creation events can expose partial state; finish the event before repairing.
  hl.timer(function()
    repair_pending = false
    reconcile_workspaces()
  end, { timeout = 1, type = "oneshot" })
end

for _, event in ipairs({
  "config.reloaded",
  "config.props_refreshed",
  "monitor.added",
  "workspace.created",
  "workspace.active",
  "window.open",
  "window.move_to_workspace",
}) do
  hl.on(event, schedule_workspace_repair)
end

schedule_workspace_repair()
