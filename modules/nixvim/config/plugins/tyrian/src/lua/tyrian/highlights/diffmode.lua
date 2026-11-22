return function(colors)
  return {
    DiffAdd = { bg = colors.background:mixed_rgb(colors.green, 0.3) },
    DiffChange = { bg = colors.background:mixed_rgb(colors.yellow, 0.3) },
    DiffDelete = { bg = colors.background:mixed_rgb(colors.red, 0.3), fg = colors.background },
    DiffText = {
      bg = colors.background:mixed_rgb(colors.yellow, 0.4),
      bold = true,
      italic = true,
      undercurl = true,
    },
  }
end
