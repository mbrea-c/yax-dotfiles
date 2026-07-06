-- Headless test bootstrap. Used by `make test` / `make fuzz` as `-u tests/init.lua`.
--
-- Loads ONLY the code under test: prepends the package root to runtimepath and
-- package.path so `agentic.*`, `nui.*`, `nui-components.*` and `tests.*` resolve
-- from THIS checkout — nothing from the user's config/plugins/site. Always launch
-- nvim with `--clean -n -i NONE` alongside this so no shada/swap/user rc loads.

local src = vim.fn.getcwd()

-- rtp for ftplugin/queries (treesitter highlight queries ship in nvim's runtime,
-- but our nui/agentic Lua is resolved via package.path below).
vim.opt.runtimepath:prepend(src)

-- `?.lua` (cwd=src) resolves `tests.*`; `lua/?.lua` resolves the plugin modules.
package.path = table.concat({
    src .. "/?.lua",
    src .. "/?/init.lua",
    src .. "/lua/?.lua",
    src .. "/lua/?/init.lua",
    package.path,
}, ";")

-- Deterministic, quiet headless env. No UI is attached, so give the screen a
-- generous fixed size — the panel's floats need room or _sync_size hides them.
vim.o.swapfile = false
vim.o.shadafile = "NONE"
vim.o.columns = 200
vim.o.lines = 60
vim.o.more = false
vim.o.report = 9999
-- The prompt text_input enters insert mode; in --headless that echoes a stream
-- of "-- (insert) --" to stderr, drowning test diagnostics. Silence the mode
-- message (the panel doesn't rely on it).
vim.o.showmode = false

return { src = src }
