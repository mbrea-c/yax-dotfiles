-- Run with nvim --headless -u NONE -i NONE -l <this file>.
local plugin = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.runtimepath:prepend(plugin .. "/src")
local Color = require("tyrian.color")
local scheme = require("tyrian")
package.loaded["tyrian.clients"] = { register = function() end }

local function hl(name)
  return vim.api.nvim_get_hl(0, { name = name, link = false })
end

local function color(rgb)
  return Color.from_hex(("#%06x"):format(rgb))
end

for _, mode in ipairs({ "dark", "light" }) do
  local dark = mode == "dark"
  local bg = Color.from_hex(dark and "#201c22" or "#f0eaf0")
  local fg = Color.from_hex(dark and "#f0eaf0" or "#201c22")
  local panel = bg:mixed_rgb(fg, 0.12)
  local palette = setmetatable({
    mode = mode, editor = false, has_seeds = false, background = bg, foreground = fg,
    red = Color.from_hex(dark and "#893545" or "#eba2ab"),
    green = Color.from_hex(dark and "#497041" or "#a3c491"),
    yellow = Color.from_hex(dark and "#9e8141" or "#e6c97c"),
    cyan = Color.from_hex(dark and "#67baba" or "#488080"),
    surfaces = { panel = panel, gutter = bg, edge = fg },
  }, { __index = function() return fg end })
  scheme.colors = function() return palette end
  vim.cmd.colorscheme("tyrian")

  for _, change in ipairs({
    { "Added", "DiffAdd", palette.green }, { "Removed", "DiffDelete", palette.red },
    { "Changed", nil, palette.yellow },
  }) do
    local mark = color(hl(change[1]).fg)
    local fill = change[2] and hl(change[2]) or {}
    local surface = fill.bg and color(fill.bg) or bg
    local hue_distance = math.abs(mark:hsv() - change[3]:hsv())
    assert(math.min(hue_distance, 1 - hue_distance) < 0.015, change[1] .. " hue")
    assert(mark:contrast(bg) >= 4.5 and mark:contrast(surface) >= 4.5, change[1] .. " contrast")
    assert((fill.fg and color(fill.fg) or fg):contrast(surface) >= 4.5, change[1] .. " plain text")
  end
  assert(hl("Title").bold and hl("Title").fg == hl("Normal").fg)
  assert(color(hl("Special").fg):contrast(panel) >= 4.5)
  assert(hl("WinBar").bg == tonumber(panel:out():sub(2), 16))
  assert(hl("FibrousBackdrop").bg < hl("Normal").bg)
  for _, name in ipairs({ "DiagnosticOk", "FibrousCheckboxMark", "FibrousWidgetMode" }) do
    local mark = color(hl(name).fg)
    assert(math.abs(mark:hsv() - palette.green:hsv()) < 0.015 and mark:contrast(panel) >= 4.5, name)
  end
end
