return function(colors)
  local assistant = colors.red:mixed_hsv(colors.blue, 0.5):desaturated(0.2):darkened(0.1)

  return {
    PMenu = { link = "NormalFloat" },
    CmpGhostText = { fg = colors.color8 },
    CmpItemAbbrDeprecated = { strikethrough = true, fg = colors.color8 },
    CmpItemAbbrMatch = { fg = colors.blue },
    CmpItemAbbrMatchFuzzy = { fg = colors.blue },
    CmpItemMenu = { fg = colors.green, italic = true },
    CmpItemKindVariable = { fg = colors.cyan:darkened(0.1) },
    CmpItemKindField = { fg = colors.cyan:darkened(0.1) },
    CmpItemKindInterface = { fg = colors.cyan:darkened(0.1) },
    CmpItemKindText = { fg = colors.green:darkened(0.1) },
    CmpItemKindFunction = { fg = colors.magenta:darkened(0.1) },
    CmpItemKindMethod = { fg = colors.magenta:darkened(0.1) },
    CmpItemKindKeyword = { fg = colors.green:darkened(0.1) },
    CmpItemKindProperty = { fg = colors.cyan:darkened(0.1) },
    CmpItemKindUnit = { fg = colors.foreground },
    CmpItemKindSnippet = { fg = colors.green:darkened(0.1) },
    CmpItemKindCopilot = { fg = assistant },
    CmpItemKindCodeium = { fg = assistant },
  }
end
