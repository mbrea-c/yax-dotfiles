return function(colors)
  return {
    FibrousHover = { bg = colors.background:mixed_rgb(colors.foreground, 0.10) },
    FibrousDim = { link = "Comment" },
    FibrousButton = { fg = colors.foreground, bg = colors.background:mixed_rgb(colors.foreground, 0.16) },
    FibrousButtonHover = { link = "PmenuSel" },
    FibrousPopup = { link = "Pmenu" },
    FibrousPopupSel = { link = "PmenuSel" },
    FibrousCheckboxMark = { fg = colors.green, bold = true },

    -- Fibrous paints these glyphs over the widget's own background.
    FibrousBorder = { link = "WinSeparator" },
    FibrousBorderFocus = { fg = colors.accent },
    FibrousTitle = { fg = colors.accent, bold = true },
    FibrousCodeGutter = { link = "Comment" },
    FibrousMathVariable = { fg = colors.red, italic = true },
  }
end
