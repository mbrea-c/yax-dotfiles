-- Run with nvim --headless -u NONE -i NONE -l <this file>.
local plugin = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.runtimepath:prepend(plugin .. "/src")
local Color = require("tyrian.color")
local highlights = require("tyrian.highlights.weave")

for _, palette in ipairs({
  { header = "#342e38", text = "#e8e2ed", red = "#9a3248" },
  { header = "#e4dce5", text = "#201c22", red = "#efacb4" },
  { header = "#202024", text = "#e8e2ed", red = "#ff7687" },
}) do
  local header = Color.from_hex(palette.header)
  local text = Color.from_hex(palette.text)
  local red = Color.from_hex(palette.red)
  local colors = setmetatable({
    surfaces = { gutter = header, panel = header, edge = text },
    background = header, foreground = text, red = red,
  }, { __index = function() return text end })
  local label = highlights(colors).WeavePromptActivity.fg
  local hue, saturation = label:hsv()
  assert(math.abs(hue - red:hsv()) < 0.01 and saturation > 0, label:out())
  assert(label:contrast(header) >= 4.5, label:out())
  if red:contrast(header) >= 4.5 then assert(label:out() == red:out()) end
end
