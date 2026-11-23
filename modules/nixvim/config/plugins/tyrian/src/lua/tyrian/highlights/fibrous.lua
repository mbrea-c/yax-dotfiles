return function(colors)
  local panel = colors.surfaces.panel
  local selected = panel:mixed_rgb(colors.foreground, 0.14)
  local focus = colors.accent:contrast(panel) >= 3 and colors.accent or colors.foreground
  return {
    FibrousHover = { bg = selected },
    FibrousDim = { link = "Comment" },
    FibrousButton = { fg = colors.foreground, bg = panel },
    FibrousButtonHover = { fg = colors.foreground, bg = selected },
    FibrousPopup = { fg = colors.foreground, bg = panel },
    FibrousPopupSel = { fg = colors.foreground, bg = selected },
    FibrousCheckboxMark = { fg = colors.green, bold = true },

    -- Painted borders need a visible contrast change even with a gray accent.
    FibrousBorder = { fg = colors.surfaces.edge },
    FibrousBorderFocus = { fg = focus },
    FibrousTitle = { fg = colors.accent, bold = true },
    FibrousCodeGutter = { link = "Comment" },
    FibrousMathVariable = { fg = colors.red, italic = true },
  }
end
