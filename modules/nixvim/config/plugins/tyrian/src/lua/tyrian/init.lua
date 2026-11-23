local Color = require("tyrian.color")
local M = {}
local command = "tyrian"

function M.setup(opts)
  command = (opts and opts.command) or "tyrian"
end

local families = { "black", "red", "green", "yellow", "blue", "magenta", "cyan", "white" }

function M.colors()
  local result = vim.system({ command, "current", "--editor" }, { text = true }):wait()
  if result.code == 2 then
    -- Older binaries expose the base palette through current.
    result = vim.system({ command, "current" }, { text = true }):wait()
  end
  if result.code ~= 0 then
    error(vim.trim(result.stderr))
  end
  local palette = vim.json.decode(result.stdout)
  local colors = {
    name = palette.name,
    mode = palette.mode,
    background = Color.from_hex(palette.background),
    foreground = Color.from_hex(palette.foreground),
    accent = Color.from_hex(palette.accent),
  }
  if palette.editor then
    colors.editor = vim.tbl_map(Color.from_hex, palette.editor)
  end
  colors.surfaces = colors.editor or {
    gutter = colors.background:mixed_rgb(colors.foreground, 0.055),
    panel = colors.background:mixed_rgb(colors.foreground, 0.115),
    edge = colors.background:mixed_rgb(colors.foreground, 0.32),
  }
  for i, value in ipairs(palette.ansi) do
    local color = Color.from_hex(value)
    local slot = i - 1
    colors["color" .. slot] = color
    local name = families[slot % 8 + 1]
    colors[(slot >= 8 and "bright_" or "") .. name] = color
  end
  return colors
end

local modules = {
  "aerial",
  "base",
  "cmp",
  "diagnostic",
  "diffmode",
  "fibrous",
  "file-trees",
  "git",
  "ibl",
  "indentmini",
  "lsp-semantic-highlight",
  "mini",
  "neominimap",
  "render-markdown",
  "scrollbar",
  "statusline",
  "tabby",
  "treesitter",
  "weave",
}

function M.apply()
  local ok, err = pcall(require("tyrian.clients").register)
  if not ok then
    vim.notify_once("Tyrian live refresh: " .. tostring(err), vim.log.levels.WARN)
  end
  local colors = M.colors()
  local groups = {}
  for _, module in ipairs(modules) do
    for name, spec in pairs(require("tyrian.highlights." .. module)(colors)) do
      groups[name] = spec
    end
  end

  vim.o.termguicolors = true
  vim.o.background = colors.mode
  vim.cmd("highlight clear")
  vim.g.colors_name = "tyrian"
  for slot = 0, 15 do
    vim.g["terminal_color_" .. slot] = colors["color" .. slot]:out()
  end
  for name, spec in vim.spairs(groups) do
    local attrs = {}
    for key, value in pairs(spec) do
      attrs[key] = getmetatable(value) == Color and value:out() or value
    end
    vim.api.nvim_set_hl(0, name, attrs)
  end
end

return M
