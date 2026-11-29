return function(colors)
  local added = colors.background:mixed_rgb(colors.green, 0.3)
  local removed = colors.background:mixed_rgb(colors.red, 0.3)
  return {
    Added = { fg = colors.green:readable_on(added) },
    Removed = { fg = colors.red:readable_on(removed) },
    Changed = { fg = colors.yellow:readable_on(colors.background) },
    -- The review paints these behind both syntax-highlighted and plain text.
    DiffAdd = { bg = added },
    DiffDelete = { bg = removed },
    DiffChange = { bg = colors.background:mixed_rgb(colors.yellow, 0.3) },
    DiffText = {
      bg = colors.background:mixed_rgb(colors.yellow, 0.4),
      bold = true,
      italic = true,
      undercurl = true,
    },
  }
end
