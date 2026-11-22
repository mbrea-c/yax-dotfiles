return function(colors)
  local code = { bg = colors.background:darkened(0.3) }
  local groups = {
    RenderMarkdownCode = code,
    RenderMarkdownCodeBorder = code,
    RenderMarkdownQuote = { bg = colors.blue },
  }

  for level = 1, 6 do
    local name = "RenderMarkdownH" .. level
    groups[name] = { bold = true, italic = false, underline = false }
    groups[name .. "Bg"] = {
      fg = colors.background,
      bg = colors.color3,
      bold = true,
      italic = false,
      underline = false,
    }
  end
  return groups
end
