return function(colors)
  local bg_dark = colors.background:darkened(0.2)

  return {
    -- Slant-separator transition groups: fg = the mode block's bg,
    -- drawn over the dark middle bg. One per mini mode group.
    MiniStatuslineModeNormalTrans = { fg = colors.color4, bg = bg_dark },
    MiniStatuslineModeInsertTrans = { fg = colors.color2, bg = bg_dark },
    MiniStatuslineModeVisualTrans = { fg = colors.color6, bg = bg_dark },
    MiniStatuslineModeReplaceTrans = { fg = colors.color11, bg = bg_dark },
    MiniStatuslineModeCommandTrans = { fg = colors.color5, bg = bg_dark },
    MiniStatuslineModeOtherTrans = { fg = colors.color3, bg = bg_dark },
    MiniStatuslineModeNormal = { fg = colors.background, bg = colors.color4, bold = true },
    MiniStatuslineModeInsert = { fg = colors.background, bg = colors.color2, bold = true },
    MiniStatuslineModeVisual = { fg = colors.background, bg = colors.color6, bold = true },
    MiniStatuslineModeReplace = { fg = colors.background, bg = colors.color11, bold = true },
    MiniStatuslineModeCommand = { fg = colors.background, bg = colors.color5, bold = true },
    MiniStatuslineModeOther = { fg = colors.background, bg = colors.color3, bold = true },
    MiniStatuslineDevinfo = { fg = colors.color7, bg = bg_dark },
    MiniStatuslineFilename = { fg = colors.foreground, bg = bg_dark },
    MiniStatuslineFileinfo = { fg = colors.foreground, bg = bg_dark },
    MiniStatuslineInactive = { fg = colors.color7, bg = colors.background },
  }
end
