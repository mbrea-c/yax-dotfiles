return function(colors)
  return {
    TabLineFill = { bg = colors.background:lightened(0.15) },
    TabLine = { fg = colors.background, bg = colors.color8 },
    TabLineSel = { fg = colors.foreground, bg = colors.background, bold = true },
    TabbyFill = { link = "TabLineFill" },
    TabbyHead = { link = "TabLine" },
    TabbyCurrentTab = { link = "TabLineSel" },
    TabbyTab = { link = "TabLine" },
    TabbyTail = { link = "TabbyHead" },
    TabbyWin = { link = "TabLine" },
  }
end
