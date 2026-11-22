return function(colors)
  local bg = colors.background:darkened(0.2)
  local groups = {
    MiniStatuslineDevinfo = { fg = colors.color7, bg = bg },
    MiniStatuslineFilename = { fg = colors.foreground, bg = bg },
    MiniStatuslineFileinfo = { link = "MiniStatuslineFilename" },
    MiniStatuslineInactive = { fg = colors.color7, bg = colors.background },
  }

  local modes = {
    Normal = colors.blue,
    Insert = colors.green,
    Visual = colors.cyan,
    Replace = colors.bright_yellow,
    Command = colors.magenta,
    Other = colors.yellow,
  }
  for mode, color in pairs(modes) do
    local name = "MiniStatuslineMode" .. mode
    groups[name] = { fg = colors.background, bg = color, bold = true }
    groups[name .. "Trans"] = { fg = color, bg = bg }
  end
  return groups
end
