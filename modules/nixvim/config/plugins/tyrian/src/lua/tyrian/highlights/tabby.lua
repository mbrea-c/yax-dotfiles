return function(colors)
  local ui = colors.desktop
  return {
    TabLineFill = { bg = ui.surfaceContainerLow },
    TabLine = { fg = ui.onSurfaceVariant, bg = ui.surfaceContainerHigh },
    TabLineSel = { fg = ui.onPrimaryContainer, bg = ui.primaryContainer, bold = true },
    TabbyFill = { link = "TabLineFill" },
    TabbyHead = { fg = ui.onSecondaryContainer, bg = ui.secondaryContainer },
    TabbyCurrentTab = { link = "TabLineSel" },
    TabbyTab = { link = "TabLine" },
    TabbyTail = { link = "TabbyHead" },
    TabbyWin = { link = "TabLine" },
  }
end
