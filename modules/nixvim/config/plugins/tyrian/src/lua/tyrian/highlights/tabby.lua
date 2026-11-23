return function(colors)
  local surface = colors.surfaces
  local accent = colors.accent:contrast(surface.panel) >= 4.5 and colors.accent or colors.foreground
  return {
    TabLineFill = { bg = surface.gutter },
    TabLine = { fg = colors.foreground, bg = surface.gutter },
    TabLineSel = { fg = accent, bg = surface.panel, bold = true },
    TabbyFill = { link = "TabLineFill" },
    TabbyHead = { link = "TabLine" },
    TabbyCurrentTab = { link = "TabLineSel" },
    TabbyTab = { link = "TabLine" },
    TabbyTail = { link = "TabbyHead" },
    TabbyWin = { link = "TabLine" },
  }
end
