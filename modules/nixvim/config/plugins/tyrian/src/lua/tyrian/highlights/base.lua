local function visual(colors)
  local fill = colors.background:mixed_rgb(colors.foreground, 0.22)
  -- Selected comments need an explicit foreground. Prefer normal text, then the ANSI neutrals.
  for _, text in ipairs({ colors.foreground, colors.white, colors.bright_white, colors.black, colors.bright_black }) do
    if text:contrast(fill) >= 4.5 then
      return { fg = text, bg = fill }
    end
  end
  return { fg = colors.background, bg = colors.foreground }
end

return function(colors)
  return {
    Normal = { fg = colors.foreground, bg = colors.background },
    StatusLineNC = { fg = colors.background, bg = colors.color8 },
    StatusLine = { fg = colors.background, bg = colors.foreground },
    SignColumn = { bg = colors.background:darkened(0.1), fg = colors.background },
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
    Pmenu = { fg = colors.foreground, bg = colors.background },
    PmenuSel = { fg = colors.background, bg = colors.blue },
    PmenuSbar = { bg = colors.background:mixed_rgb(colors.foreground, 0.12) },
    PmenuThumb = { bg = colors.color8 },
    WildMenu = { link = "PmenuSel" },
    Comment = { fg = colors.color8 },
    Folded = { fg = colors.blue, bg = colors.background },
    FoldColumn = { fg = colors.blue, bg = colors.background },
    LineNr = { fg = colors.color8, bg = colors.background:darkened(0.1) },
    CursorLineNr = { fg = colors.color8:lightened(0.3), bold = true },
    CursorLine = { bg = colors.background:lightened(0.1) },
    CursorColumn = { bg = colors.background },
    -- Floats
    FloatBorder = { fg = colors.color8:lightened(0.15), bg = colors.background:darkened(0.1) },
    NormalFloat = { fg = colors.foreground, bg = colors.background:darkened(0.1) },
    FloatTitle = { fg = colors.foreground, bg = colors.background:darkened(0.1), bold = true },
    WinSeparator = { fg = colors.color8:lightened(0.15) },
    Visual = visual(colors),
    VisualNOS = { link = "Visual" },
  }
end
