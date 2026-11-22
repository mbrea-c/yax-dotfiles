return function(colors)
  local ui = colors.desktop
  local groups = {
    MiniStatuslineDevinfo = { fg = ui.onSurfaceVariant, bg = ui.surfaceContainerHigh },
    MiniStatuslineFilename = { link = "StatusLine" },
    MiniStatuslineFileinfo = { link = "StatusLine" },
    MiniStatuslineInactive = { link = "StatusLineNC" },
  }

  local modes = {
    Normal = { fg = ui.onPrimary, bg = ui.primary },
    Insert = { fg = ui.onSuccess, bg = ui.success },
    Visual = { fg = ui.onTertiary, bg = ui.tertiary },
    Replace = { fg = ui.onError, bg = ui.error },
    Command = { fg = ui.onSecondary, bg = ui.secondary },
    Other = { fg = ui.inverseOnSurface, bg = ui.inverseSurface },
  }
  for mode, block in pairs(modes) do
    local name = "MiniStatuslineMode" .. mode
    groups[name] = { fg = block.fg, bg = block.bg, bold = true }
    groups[name .. "Trans"] = { fg = block.bg, bg = ui.surfaceContainerHigh }
  end
  return groups
end
