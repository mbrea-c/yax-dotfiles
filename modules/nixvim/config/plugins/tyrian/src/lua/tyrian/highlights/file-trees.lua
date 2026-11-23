return function(colors)
  local directory = colors.blue:saturated(0.2)
  local surface = colors.surfaces
  local accent = colors.accent:contrast(surface.panel) >= 4.5 and colors.accent or colors.foreground

  return {
    Directory = { fg = directory, bold = true },
    NeoTreeDirectoryIcon = { link = "Directory" },
    NeoTreeDirectoryName = { link = "Directory" },
    -- nvim-tree
    NvimTreeNormal = { fg = colors.foreground, bg = surface.gutter },
    NvimTreeNormalNC = { link = "NvimTreeNormal" },
    NvimTreeEndOfBuffer = { fg = surface.gutter, bg = surface.gutter },
    NvimTreeWinSeparator = { fg = surface.edge, bg = surface.gutter },
    NvimTreeCursorLine = { bg = surface.panel },
    NvimTreeOpenedHL = { fg = accent, underdashed = true },
    NvimTreeRootFolder = { fg = colors.foreground, bold = true },
    NvimTreeIndentMarker = { fg = surface.edge },
    NvimTreeFolderIcon = { fg = colors.color8 },
    NvimTreeSpecialFile = { fg = colors.yellow },
    NvimTreeExecFile = { fg = colors.green },
    NvimTreeImageFile = { fg = colors.color5 },
  }
end
