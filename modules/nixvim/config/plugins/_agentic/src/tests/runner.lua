-- Test entry point invoked by `make test` (see Makefile). Runs the supervised
-- UI fuzzer over a batch of seeds and exits non-zero on any failure so CI fails.
--
-- Tunable via env:
--   AGENTIC_FUZZ_SEEDS   number of seeds         (default 25)
--   AGENTIC_FUZZ_NSTEPS  actions per seed        (default 200)
--   AGENTIC_FUZZ_START   first seed              (default 1)

local M = {}

--- Run the full suite and exit the process with 0 (pass) / 1 (fail).
function M.run()
    local all_ok = true

    -- 1. Embedded-UI tests (need a real screen grid; see tests/ui_harness.lua).
    local resize = require("tests.test_resize_hide").check()
    if resize.ok then
        io.stdout:write("PASS: resize_hide (short-split float hide/show)\n")
    else
        all_ok = false
        io.stdout:write("FAIL: resize_hide (" .. #resize.failures .. "):\n")
        for _, f in ipairs(resize.failures) do
            io.stdout:write("  - " .. f .. "\n")
        end
    end

    -- 2. UI stability fuzzer (headless, supervised child processes).
    local fuzz_ok = require("tests.fuzz").run({
        seeds = tonumber(vim.env.AGENTIC_FUZZ_SEEDS) or 25,
        steps = tonumber(vim.env.AGENTIC_FUZZ_NSTEPS) or 200,
        start_seed = tonumber(vim.env.AGENTIC_FUZZ_START) or 1,
    })
    all_ok = all_ok and fuzz_ok

    vim.cmd(all_ok and "cq 0" or "cq 1")
end

--- Replay a single recorded failure for debugging. Action names are a
--- comma/space separated list, so it survives `make FILE=...` shell quoting
--- (no embedded JSON quotes needed):
---   make test-file FILE='7 set_status,__fault_ts,append_user'
--- A JSON array is also accepted when quoting allows it.
--- @param spec string "<seed> <action,action,...>" or "<seed> <json-array>"
function M.run_file(spec)
    local fuzz = require("tests.fuzz")
    local seed, rest = spec:match("^(%d+)%s+(.*)$")
    if not seed then
        io.stderr:write(
            "usage: FILE='<seed> a,b,c'  (action names, comma/space sep)\n"
        )
        vim.cmd("cq 1")
        return
    end
    local actions
    if rest:match("^%s*%[") then
        actions = vim.json.decode(rest) -- JSON array form
    else
        -- Bare comma/space separated names (quote-safe through make/sh).
        actions = {}
        for name in rest:gmatch("[%w_]+") do
            actions[#actions + 1] = name
        end
    end
    local r = fuzz._run_child({
        seed = tonumber(seed),
        steps = #actions,
        replay = actions,
        src = require("tests.init").src,
    })
    if r.ok then
        io.stdout:write("PASS (no failure reproduced)\n")
        vim.cmd("cq 0")
    else
        io.stdout:write(
            "FAIL reproduced: "
                .. (r.killed_by_signal and ("signal " .. tostring(r.signal)) or table.concat(
                    r.verdict and r.verdict.violations or {},
                    "; "
                ))
                .. "\n"
        )
        vim.cmd("cq 1")
    end
end

return M
