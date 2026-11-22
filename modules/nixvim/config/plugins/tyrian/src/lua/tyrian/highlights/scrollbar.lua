return function(colors)
  local severity = require("tyrian.highlights.diagnostic_colors")(colors)

  return {
    -- Handle highlights apply when a sign overlaps the scrollbar handle.
    ScrollbarHandle = { bg = colors.color8 },
    ScrollbarCursorHandle = { fg = colors.foreground, bg = colors.color8 },
    ScrollbarErrorHandle = { fg = severity.error, bg = colors.color8 },
    ScrollbarWarnHandle = { fg = severity.warning, bg = colors.color8 },
    ScrollbarInfoHandle = { fg = severity.info, bg = colors.color8 },
    ScrollbarHintHandle = { fg = severity.hint, bg = colors.color8 },
    ScrollbarCursor = { fg = colors.foreground },
    ScrollbarError = { fg = severity.error },
    ScrollbarWarn = { fg = severity.warning },
    ScrollbarInfo = { fg = severity.info },
    ScrollbarHint = { fg = severity.hint },
  }
end
