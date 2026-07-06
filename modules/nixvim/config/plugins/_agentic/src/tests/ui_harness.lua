-- Embedded-UI test harness. The plain headless fuzzer (tests/fuzz.lua) runs each
-- episode in `nvim --headless`, which has NO attached screen grid — so UI-gated
-- autocmds like WinResized never fire, and resize/relayout behaviour that depends
-- on them can't be exercised (the fuzzer's `resize` action calls _sync_size
-- directly to compensate). That MASKS bugs in the autocmd-driven path.
--
-- This harness closes that gap: it spawns a CHILD nvim attached to a real PTY
-- (so it computes an actual screen grid and fires WinResized/redraw exactly like
-- an interactive session) and a SEPARATE control socket (so we drive it over RPC
-- without speaking the UI redraw protocol ourselves). Tests run Lua *inside* the
-- child via nvim_exec_lua and assert against real geometry.
--
-- Key gotchas baked in here (each cost real debugging):
--   * `--embed` + hand-rolled nvim_ui_attach desyncs the redraw protocol and the
--     channel dies — use a PTY for the UI and a socket for control instead.
--   * `-u tests/init.lua` does NOT take in the child reliably; inject the path
--     setup over RPC with dofile() after connecting.
--   * UI-gated behaviour is TIMING-SENSITIVE: after a resize, let the View's 30ms
--     debounce AND nui's ~60ms set_size debounce settle before asserting. See
--     `settle`.

local M = {}

local uv = vim.uv or vim.loop

--- @class tests.UIChild
--- @field job integer jobstart channel (the PTY job)
--- @field ctl integer control RPC channel (socket)
--- @field sock string socket path
local Child = {}
Child.__index = Child

--- Spawn a child nvim with a real PTY UI + control socket, and load the test
--- path setup inside it. Screen size defaults to 200x60 to match the headless
--- fuzzer's bootstrap so geometry expectations line up.
--- @param opts? { src?: string, columns?: integer, lines?: integer }
--- @return tests.UIChild
function M.spawn(opts)
    opts = opts or {}
    local src = opts.src or vim.fn.getcwd()
    local columns = opts.columns or 200
    local lines = opts.lines or 60
    local sock = vim.fn.tempname() .. ".sock"

    local job = vim.fn.jobstart({
        vim.v.progpath,
        "-n",
        "-i", "NONE",
        "--clean",
        "--listen", sock,
        "--cmd", string.format("set columns=%d lines=%d", columns, lines),
    }, { pty = true, width = columns, height = lines, cwd = src })
    assert(job > 0, "failed to spawn child nvim")

    -- Wait for the listen socket to appear, then connect a control channel.
    local ok = vim.wait(3000, function()
        return uv.fs_stat(sock) ~= nil
    end)
    assert(ok, "child socket never appeared: " .. sock)
    local ctl = vim.fn.sockconnect("pipe", sock, { rpc = true })
    assert(ctl > 0, "failed to connect control socket")

    local self = setmetatable({ job = job, ctl = ctl, sock = sock }, Child)

    -- Load the same bootstrap the headless suite uses (rtp + package.path), so
    -- `require("tests.*")` and the plugin modules resolve inside the child.
    self:lua(string.format('dofile(%q .. "/tests/init.lua")', src))
    return self
end

--- Run Lua inside the child and return its result.
--- @param code string a Lua chunk; use `return` to get a value back
--- @return any
function Child:lua(code)
    return vim.rpcrequest(self.ctl, "nvim_exec_lua", code, {})
end

--- Run an Ex command inside the child.
--- @param cmd string
function Child:cmd(cmd)
    return vim.rpcrequest(self.ctl, "nvim_command", cmd)
end

--- Let the child's event loop run for `ms`, draining redraw notifications and
--- letting deferred timers (our 30ms resize debounce + nui's ~60ms set_size)
--- fire. Use after any resize before asserting on geometry/hide state.
--- @param ms? integer (default 300 — comfortably past both debounces)
function Child:settle(ms)
    -- A redraw poke makes the child flush its UI grid (so window geometry is
    -- recomputed), then we idle long enough for both debounce chains to run.
    pcall(vim.rpcrequest, self.ctl, "nvim_command", "redraw")
    vim.wait(ms or 300, function()
        return false
    end)
end

--- Resize the docked split the way an interactive user would: focus it and issue
--- `:resize` / `:vertical resize` so the real WinResized autocmd fires (the path
--- the headless fuzzer cannot reach). Pass either/both dimensions.
--- @param split_expr string Lua expression (evaluated in the child) yielding the split winid
--- @param o { width?: integer, height?: integer }
function Child:resize_split(split_expr, o)
    local parts = { string.format("vim.api.nvim_set_current_win(%s)", split_expr) }
    if o.width then
        parts[#parts + 1] = string.format('vim.cmd("vertical resize %d")', o.width)
    end
    if o.height then
        parts[#parts + 1] = string.format('vim.cmd("resize %d")', o.height)
    end
    self:lua(table.concat(parts, "\n"))
end

--- Tear down the child (closes the control channel + kills the PTY job).
function Child:close()
    pcall(vim.fn.chanclose, self.ctl)
    pcall(vim.fn.jobstop, self.job)
    pcall(os.remove, self.sock)
end

return M
