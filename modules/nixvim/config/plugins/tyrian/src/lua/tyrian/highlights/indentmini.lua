return function(colors)
  return {
    IndentLine = { fg = colors.background:lightened(0.1) },
    IndentLineCurrent = { fg = colors.background:lightened(0.35), bold = true },
  }
end
