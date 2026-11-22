return function(colors)
  local ui = colors.desktop
  return {
    NeominimapBackground = { bg = ui.surfaceContainerLow },
    NeominimapBorder = { fg = ui.outline, bg = ui.surfaceContainerLow },
  }
end
