return function(colors)
  return {
    error = colors.red:lightened(0.3):saturated(0.3),
    warning = colors.yellow:lightened(0.3):saturated(0.3),
    info = colors.foreground:lightened(0.5),
    hint = colors.blue:lightened(0.3):saturated(0.3),
  }
end
