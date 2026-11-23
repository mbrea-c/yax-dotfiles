return function(colors)
  local bg = colors.surfaces.gutter
  local panel = colors.surfaces.panel
  local groups = {
    MiniStatuslineDevinfo = { fg = colors.color7, bg = bg },
    MiniStatuslineFilename = { fg = colors.foreground, bg = bg },
    MiniStatuslineFileinfo = { link = "MiniStatuslineFilename" },
    MiniStatuslineInactive = { fg = colors.color7, bg = bg },
  }

  local modes = {
    Normal = colors.accent,
    Insert = colors.green,
    Visual = colors.cyan,
    Replace = colors.bright_yellow,
    Command = colors.magenta,
    Other = colors.yellow,
  }
  for mode, color in pairs(modes) do
    local name = "MiniStatuslineMode" .. mode
    local fg = color:contrast(panel) >= 4.5 and color or colors.foreground
    groups[name] = { fg = fg, bg = panel, bold = true }
    groups[name .. "Trans"] = { fg = panel, bg = bg }
  end
  return groups
end
