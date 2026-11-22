return function(colors)
  return {
    TabbyFill = { bg = colors.background:lightened(0.15) },
    TabbyHead = { fg = colors.background, bg = colors.color8 },
    TabbyCurrentTab = { fg = colors.foreground, bg = colors.background, bold = true },
    TabbyTab = { fg = colors.background, bg = colors.color8 },
    TabbyTail = { fg = colors.background, bg = colors.color8 },
    TabbyWin = { fg = colors.background, bg = colors.color8 },
  }
end
