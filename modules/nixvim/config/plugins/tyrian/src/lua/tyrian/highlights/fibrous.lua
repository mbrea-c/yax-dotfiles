return function(colors)
  return {
    FibrousHover = { bg = colors.background:mixed_rgb(colors.foreground, 0.10) },
    FibrousDim = { link = "Comment" },
    FibrousButton = { fg = colors.foreground, bg = colors.background:mixed_rgb(colors.foreground, 0.16) },
    FibrousButtonHover = { link = "PmenuSel" },
    FibrousPopup = { link = "Pmenu" },
    FibrousPopupSel = { link = "PmenuSel" },
    FibrousCheckboxMark = { fg = colors.green, bold = true },

    -- Painted borders need a visible contrast change even with a gray accent.
    FibrousBorder = { fg = colors.background:mixed_rgb(colors.foreground, 0.45) },
    FibrousBorderFocus = { fg = colors.foreground:mixed_rgb(colors.accent, 0.30) },
    FibrousTitle = { fg = colors.accent, bold = true },
    FibrousCodeGutter = { link = "Comment" },
    FibrousMathVariable = { fg = colors.red, italic = true },
  }
end
