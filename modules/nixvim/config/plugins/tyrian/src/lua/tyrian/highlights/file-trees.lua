return function(colors)
  local directory = colors.blue:saturated(0.2)

  return {
    Directory = { fg = directory, bold = true },
    NeoTreeDirectoryIcon = { link = "Directory" },
    NeoTreeDirectoryName = { link = "Directory" },
    -- nvim-tree
    NvimTreeOpenedHL = { underdashed = true },
    NvimTreeIndentMarker = { fg = directory },
    NvimTreeFolderIcon = { fg = directory },
    NvimTreeSpecialFile = { fg = colors.yellow },
    NvimTreeExecFile = { fg = colors.green },
    NvimTreeImageFile = { fg = colors.color5 },
  }
end
