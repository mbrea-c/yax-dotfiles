return function(colors)
  return {
    -- The minimap window maps Normal to this group; the darkened bg is
    -- what visually separates it from the code, same 0.10 step as the
    -- other floats (NormalFloat, LineNr).
    NeominimapBackground = { bg = colors.background:darkened(0.1) },
    NeominimapBorder = { link = "FloatBorder" },
  }
end
