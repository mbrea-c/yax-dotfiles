return function(colors)
  local severity = require("tyrian.highlights.diagnostic_colors")(colors)

  return {
    -- Error highlights in text
    DiagnosticError = { fg = severity.error },
    DiagnosticWarn = { fg = severity.warning },
    DiagnosticOk = { fg = colors.green:readable_on(colors.surfaces.panel) },
    DiagnosticInfo = { fg = severity.info },
    DiagnosticHint = { fg = severity.hint },
    DiagnosticUnnecessary = { link = "DiagnosticHint" },
    -- Underlines
    DiagnosticUnderlineError = { undercurl = true, sp = severity.error },
    DiagnosticUnderlineWarn = { undercurl = true, sp = severity.warning },
    DiagnosticUnderlineInfo = { undercurl = true, sp = severity.info },
    DiagnosticUnderlineHint = { undercurl = true, sp = severity.hint },
    -- Sign column
    DiagnosticSignError = { fg = severity.error },
    DiagnosticSignWarn = { fg = severity.warning },
    DiagnosticSignInfo = { fg = severity.info },
    DiagnosticSignHint = { fg = severity.hint },
    -- For mini.map plugin highlights
    DiagnosticMiniError = { fg = colors.background, bg = severity.error },
    DiagnosticMiniWarn = { fg = colors.background, bg = severity.warning },
    DiagnosticMiniInfo = { fg = colors.background, bg = severity.info },
    DiagnosticMiniHint = { fg = colors.background, bg = severity.hint },
  }
end
