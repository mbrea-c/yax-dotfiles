return function(colors)
  return {
    AerialLine = { fg = colors.blue:saturated(0.2), bold = true },
    AerialFunctionIcon = { fg = colors.magenta:darkened(0.1) },
    AerialStructIcon = { fg = colors.red:darkened(0.1) },
    AerialClassIcon = { fg = colors.green:darkened(0.1) },
  }
end
