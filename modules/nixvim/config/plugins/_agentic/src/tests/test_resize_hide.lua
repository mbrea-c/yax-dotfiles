-- Regression test for the short-split float-hide behaviour, run through the
-- embedded-UI harness so the REAL WinResized autocmd path is exercised (the
-- headless fuzzer can't reach it). Reproduces the bug where shrinking the split
-- below PANEL_MIN_HEIGHT via an interactive `:resize` leaves the component floats
-- visible — they should hide so they don't render over adjacent windows.
--
-- Run: nvim --headless --clean -n -i NONE -u tests/init.lua \
--        -c "lua require('tests.test_resize_hide').run()" -c qa!

local M = {}

-- Counts component content floats in the child, partitioned by hide state, plus
-- the live split height and the View's own _floats_hidden flag.
local COUNT_SNIPPET = [[
  local v = _G.h.view
  local vis, hid = 0, 0
  local root = v._renderer:get_component_tree()[1]
  if root then
    for _, c in ipairs(root:get_flatten_children()) do
      if c.winid and vim.api.nvim_win_is_valid(c.winid) then
        if vim.api.nvim_win_get_config(c.winid).hide then hid = hid + 1 else vis = vis + 1 end
      end
    end
  end
  return {
    vis = vis, hid = hid,
    split_h = vim.api.nvim_win_get_height(v._split_win),
    floats_hidden = v._floats_hidden,
  }
]]

--- Run the checks and return a result, so a runner can aggregate this with other
--- tests. @return { ok: boolean, name: string, failures: string[] }
function M.check()
    local ui = require("tests.ui_harness")
    local src = require("tests.init").src

    local child = ui.spawn({ src = src, columns = 160, lines = 50 })
    local failures = {}
    local function check(cond, msg)
        if not cond then
            failures[#failures + 1] = msg
        end
    end

    local ok, err = pcall(function()
        child:lua([[
            _G.h = require("tests.harness").mount(1)
            require("tests.support").flush(250)
        ]])

        -- The View hides floats when the split is shorter than PANEL_MIN_HEIGHT
        -- (10). We probe just below it. min_h+ stays shown, min_h- must hide.
        local SHORT = 6
        local TALL = 45

        local initial = child:lua("return (function() " .. COUNT_SNIPPET .. " end)()")
        check(initial.vis > 0, "expected floats visible initially, got vis=" .. initial.vis)

        -- Settle generously (past the View's 30ms debounce AND nui's ~60ms
        -- set_size) so the assertions are deterministic, not racing a pending
        -- relayout. 600ms is comfortably clear of both.
        local SETTLE = 600

        -- Interactive shrink below the min height (fires the real WinResized).
        child:resize_split("_G.h.view._split_win", { height = SHORT })
        child:settle(SETTLE)
        local short = child:lua("return (function() " .. COUNT_SNIPPET .. " end)()")
        check(short.split_h < 10,
            "split should be short, got " .. short.split_h)
        check(short.vis == 0,
            string.format(
                "split shrank to %d (<10) but %d float(s) still visible (hid=%d, _floats_hidden=%s)",
                short.split_h, short.vis, short.hid, tostring(short.floats_hidden)))

        -- Grow back above the min: floats MUST reappear. This is the broken case
        -- — the grow-back resize often fires no WinResized, so _sync_size never
        -- re-runs and _floats_hidden stays true, leaving the panel blank.
        child:resize_split("_G.h.view._split_win", { height = TALL })
        child:settle(SETTLE)
        local tall = child:lua("return (function() " .. COUNT_SNIPPET .. " end)()")
        check(tall.split_h >= 10,
            "split should be tall again, got " .. tall.split_h)
        check(tall.vis > 0,
            string.format(
                "split grew back to %d (>=10) but %d float(s) still hidden (hid=%d, _floats_hidden=%s)",
                tall.split_h, tall.vis, tall.hid, tostring(tall.floats_hidden)))
    end)

    child:close()

    if not ok then
        failures[#failures + 1] = "harness error: " .. tostring(err)
    end
    return {
        name = "resize_hide",
        ok = #failures == 0,
        failures = failures,
    }
end

--- Standalone entry point: run the check and exit non-zero on failure.
function M.run()
    local r = M.check()
    if r.ok then
        io.stdout:write("PASS: short-split float hide/show (resize) works.\n")
        vim.cmd("cq 0")
    else
        io.stdout:write("FAIL resize_hide (" .. #r.failures .. "):\n")
        for _, f in ipairs(r.failures) do
            io.stdout:write("  - " .. f .. "\n")
        end
        vim.cmd("cq 1")
    end
end

return M
