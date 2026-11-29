local Color = require("tyrian.color")

local function rgb_bytes(hex)
  local r, g, b = hex:match("(%x%x)(%x%x)(%x%x)")
  return { tonumber(r, 16), tonumber(g, 16), tonumber(b, 16) }
end

local function water_ramp(groups, label, shades, color)
  groups[label] = { fg = color, bold = true }
  for level, name in ipairs(shades) do
    groups[name] = { fg = color:darkened((4 - level) / 6) }
  end
end

-- An idle indicator can keep displaying the same cached frame across several palettes.
local state_by_label = {}

local function water_highlights(groups, colors)
  local ok, theme = pcall(require, "weave.view.theme")
  -- Newer Weave versions style water through the prompt activity highlight.
  if not ok or not (theme.WATER_LABEL_HL and theme.WATER_HL and theme.WATER_STATE_FG) then
    return
  end
  local states = {
    idle = colors.blue,
    thinking = colors.yellow,
    generating = colors.red,
    busy = colors.yellow:mixed_rgb(colors.red, 0.5),
    awaiting = colors.magenta,
  }
  water_ramp(groups, theme.WATER_LABEL_HL, theme.WATER_HL, states.idle)

  local water = package.loaded["weave.view.water"]
  for state, color in pairs(states) do
    local target = theme.WATER_STATE_FG[state]
    if water then
      state_by_label[water.palette(target).label] = state
    end
    -- A running animation holds a reference to its target RGB triplet.
    for i, value in ipairs(rgb_bytes(color:out())) do
      target[i] = value
    end
  end

  if water then
    -- Weave reuses these frame names even after :highlight clear. The :highlight
    -- listing includes cleared labels when switching back from another scheme.
    local labels = vim.api.nvim_exec2("filter /^WeaveWaterPL_/ highlight", { output = true }).output
    for hex in labels:gmatch("WeaveWaterPL_(%x%x%x%x%x%x)") do
      local frame = water.palette(rgb_bytes(hex))
      local color = states[state_by_label[frame.label]] or Color.from_hex("#" .. hex)
      water_ramp(groups, frame.label, frame.shades, color)
    end
  end
end

return function(colors)
  local gutter = colors.surfaces.gutter
  local panel = colors.surfaces.panel
  local header = gutter:mixed_rgb(panel, 0.5)
  local track = colors.background:mixed_rgb(colors.foreground, 0.18)
  local black, white = Color.from_hex("#000000"), Color.from_hex("#ffffff")
  local lighten = white:contrast(header) > black:contrast(header)
  local function prompt_label(color)
    if color:contrast(header) >= 4.5 then return color end
    local target = black
    if lighten then
      target = color:lightened(1)
      if target:contrast(header) < 4.5 then color, target = target, white end
    end
    -- Find the smallest adjustment along this hue that passes text contrast.
    local low, high = 0, 1
    for _ = 1, 8 do
      local mid = (low + high) / 2
      if color:mixed_rgb(target, mid):contrast(header) >= 4.5 then high = mid else low = mid end
    end
    return color:mixed_rgb(target, high)
  end
  local groups = {
    WeavePanelSurface = { fg = colors.foreground, bg = gutter },
    WeavePanelDivider = { fg = colors.surfaces.edge },
    WeavePromptHeaderSurface = { bg = header },
    WeavePromptSurface = { fg = colors.foreground, bg = panel },
    -- The header label signals focus, so the draft only needs a slight lift.
    WeavePromptFocusedSurface = { fg = colors.foreground, bg = panel:mixed_rgb(colors.foreground, 0.035) },
    WeavePromptWaiting = { fg = prompt_label(colors.foreground:mixed_rgb(header, 0.25)) },
    WeavePromptWaitingFocused = { fg = prompt_label(colors.accent), bold = true },
    -- Weave derives shimmer shades from these activity colors on ColorScheme.
    WeavePromptBusy = { fg = prompt_label(colors.magenta) },
    WeavePromptThinking = { fg = prompt_label(colors.yellow) },
    WeavePromptActivity = { fg = prompt_label(colors.red) },
    WeavePromptApproval = { fg = prompt_label(colors.yellow), bold = true },
    WeavePromptTitle = { fg = colors.foreground },
    WeaveUserMessage = { fg = colors.foreground },
    WeaveUserMarker = { fg = colors.accent, bold = true },
    WeaveUserBubble = { bg = colors.surfaces.panel },
    WeaveUserBubbleBorder = { fg = colors.surfaces.panel, bg = colors.surfaces.panel },
    WeaveThinkingTag = { link = "Comment" },
    WeaveTutorMessage = { link = "Comment" },

    WeaveTaskIconInProgress = { link = "WeaveToolHeaderInProgress" },
    WeaveTaskIconDone = { link = "WeaveToolHeaderCompleted" },
    WeaveTaskIconFailed = { link = "WeaveToolHeaderFailed" },
    WeaveTaskDone = { fg = colors.bright_black, strikethrough = true },
    WeaveTaskOutput = { fg = colors.foreground, bg = colors.background },
    WeaveTaskOutputBorder = { link = "FibrousBorder" },

    WeaveUsageBarTrack = { bg = track },
    WeaveUsageBarLow = { fg = colors.green, bg = track },
    WeaveUsageBarMid = { fg = colors.yellow, bg = track },
    WeaveUsageBarHigh = { fg = colors.red, bg = track },

    WeavePermissionPersist = { fg = colors.yellow, bold = true },
    -- Weave keeps the old border group names for the permission labels.
    WeavePromptBorderAsk = { link = "WeavePromptTitle" },
    WeavePromptBorderReadOnly = { fg = colors.cyan },
    WeavePromptBorderEdit = { fg = colors.magenta },
    WeavePromptBorderAuto = { fg = colors.yellow },
    WeavePromptBorderUnsandboxedAuto = { fg = colors.red },

    WeaveCodeFeedback = { fg = colors.background, bg = colors.yellow },
    WeaveAnnotation = { fg = colors.background, bg = colors.cyan },
    WeaveAnnotationText = { fg = colors.cyan, italic = true },
  }

  local statuses = {
    Pending = colors.blue,
    InProgress = colors.yellow,
    Completed = colors.green,
    Failed = colors.red,
    AwaitingPermission = colors.magenta,
  }
  for status, color in pairs(statuses) do
    groups["WeaveToolHeader" .. status] = { fg = color }
    groups["WeaveToolKindTag" .. status] = { fg = color, bold = true }
  end

  water_highlights(groups, colors)
  return groups
end
