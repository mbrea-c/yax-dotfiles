return function(colors)
  local ui = colors.desktop
  return {
    Normal = { fg = colors.foreground, bg = colors.background },
    StatusLine = { fg = ui.onSurface, bg = ui.surfaceContainerHigh },
    StatusLineNC = { fg = ui.onSurfaceVariant, bg = ui.surfaceContainerLow },
    SignColumn = { fg = ui.outline, bg = ui.surfaceContainerLow },
    MsgArea = { fg = colors.foreground, bg = colors.background },
    ModeMsg = { fg = colors.foreground, bg = colors.background },
    MsgSeparator = { fg = colors.foreground, bg = colors.background },
    -- Highlight references of symbol under cursor
    LspReferenceText = { bg = colors.background:lightened(0.2) },
    LspReferenceRead = { bg = colors.background:lightened(0.2), italic = true },
    LspReferenceWrite = { bg = colors.background:lightened(0.2), bold = true },
    LspInlayHint = { fg = colors.background:lightened(0.2) },
    -- Spelling
    SpellBad = { fg = colors.color1, undercurl = true },
    SpellCap = { fg = colors.color5, undercurl = true },
    SpellLocal = { fg = colors.color3, undercurl = true },
    SpellRare = { fg = colors.color6, undercurl = true },
    NormalNC = { fg = colors.foreground, bg = colors.background },
    BlinkCmpMenuBorder = { link = "FloatBorder" },
    BlinkCmpSignatureHelpBorder = { link = "FloatBorder" },
    BlinkCmpDocBorder = { link = "FloatBorder" },
    Pmenu = { link = "NormalFloat" },
    PmenuSel = { fg = ui.onSecondaryContainer, bg = ui.secondaryContainer },
    PmenuSbar = { bg = ui.surfaceContainerHighest },
    PmenuThumb = { bg = ui.outline },
    WildMenu = { link = "PmenuSel" },
    Comment = { fg = colors.color8 },
    Folded = { fg = colors.blue, bg = colors.background },
    FoldColumn = { link = "SignColumn" },
    LineNr = { link = "SignColumn" },
    CursorLineNr = { fg = ui.primary, bg = ui.surfaceContainerLow, bold = true },
    CursorLine = { bg = colors.background:lightened(0.1) },
    CursorColumn = { bg = colors.background },
    -- Floats
    NormalFloat = { fg = ui.onSurface, bg = ui.surfaceContainerHigh },
    FloatBorder = { fg = ui.outline, bg = ui.surfaceContainerHigh },
    FloatTitle = { fg = ui.primary, bg = ui.surfaceContainerHigh, bold = true },
    WinSeparator = { fg = ui.outline },
    -- A selection can cover any syntax foreground, including dim comments.
    Visual = { fg = ui.onPrimaryContainer, bg = ui.primaryContainer },
    VisualNOS = { link = "Visual" },
  }
end
