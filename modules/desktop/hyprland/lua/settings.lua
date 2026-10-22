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
--             };
