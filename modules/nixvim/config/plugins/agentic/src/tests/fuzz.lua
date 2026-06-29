-- Supervised fuzz driver (PARENT). For each seed it spawns a clean child nvim
-- (tests/fuzz_child.lua) that runs an action sequence against a live View and
-- self-checks the oracle. The parent never mounts a View itself — so a child
-- SIGSEGV (the crash class that matters) kills only the child, and the parent
-- detects it via the exit signal. On failure it delta-shrinks the action
-- sequence to a minimal still-failing repro.
--
-- Run: nvim --clean -n -i NONE -u tests/init.lua \
--        -c "lua require('tests.fuzz').run({ seeds = 50, steps = 200 })" -c qa!
-- or via `make fuzz`.

local M = {}

local function nvim_bin()
    return vim.v.progpath -- the nvim running this parent
end

local function tmpfile()
    return vim.fn.tempname()
end

--- Spawn one child episode asynchronously. Returns the running handle + the
--- result path so the caller can run a pool of them and collect later.
--- @param opts { seed: integer, steps: integer, replay?: string[], src: string }
--- @return { handle: table, result_path: string }
local function spawn_child(opts)
    local result_path = tmpfile()
    -- vim.system's env REPLACES the environment, so carry through PATH/HOME (so
    -- nvim starts) and the self-test toggle (so fault-injection tests work).
    local env = {
        PATH = vim.env.PATH,
        HOME = vim.env.HOME,
        AGENTIC_FUZZ_SELFTEST = vim.env.AGENTIC_FUZZ_SELFTEST,
        AGENTIC_FUZZ_SEED = tostring(opts.seed),
        AGENTIC_FUZZ_STEPS = tostring(opts.steps),
        AGENTIC_FUZZ_RESULT = result_path,
    }
    if opts.replay then
        env.AGENTIC_FUZZ_REPLAY = vim.json.encode(opts.replay)
    end

    local cmd = {
        nvim_bin(),
        "--headless",
        "--clean",
        "-n",
        "-i",
        "NONE",
        "-u",
        "tests/init.lua",
        "-c",
        "luafile tests/fuzz_child.lua",
    }

    local handle = vim.system(cmd, {
        cwd = opts.src,
        env = env,
        text = true,
        timeout = 60000, -- a hung child (deadlock/infinite redraw) is a failure
    })
    return { handle = handle, result_path = result_path }
end

--- Turn a finished child's process result into a verdict.
--- @return { ok: boolean, killed_by_signal: boolean, code: integer, signal?: integer, verdict?: table, stderr?: string }
local function collect(res, result_path)
    -- vim.system reports a signal-terminated process with code = 128 + signum.
    local killed_by_signal = res.signal ~= nil and res.signal ~= 0
        or (res.code and res.code > 128)

    local verdict
    local fd = io.open(result_path, "r")
    if fd then
        local raw = fd:read("*a")
        fd:close()
        if raw and raw ~= "" then
            local ok, decoded = pcall(vim.json.decode, raw)
            if ok then
                verdict = decoded
            end
        end
    end
    os.remove(result_path)

    local ok = not killed_by_signal and verdict ~= nil and verdict.ok == true
    return {
        ok = ok,
        killed_by_signal = killed_by_signal,
        code = res.code or -1,
        signal = res.signal,
        verdict = verdict,
        stderr = res.stderr,
    }
end

--- Spawn + wait for a single child (used by the shrinker, which is inherently
--- sequential). @return same shape as collect().
local function run_child(opts)
    local s = spawn_child(opts)
    return collect(s.handle:wait(), s.result_path)
end

--- Delta-shrink a failing action sequence: repeatedly try removing chunks; keep
--- any reduction that still fails (same failure CLASS — signal death or any
--- oracle violation). Greedy ddmin-lite; bounded so shrinking can't run away.
--- @return string[] minimal still-failing sequence
local function shrink(opts, actions)
    local current = actions
    local function still_fails(candidate)
        if #candidate == 0 then
            return false
        end
        local r = run_child({
            seed = opts.seed,
            steps = #candidate,
            replay = candidate,
            src = opts.src,
        })
        return not r.ok
    end

    local granularity = 2
    while #current >= 2 do
        local chunk = math.max(1, math.floor(#current / granularity))
        local reduced = false
        local i = 1
        while i <= #current do
            local candidate = {}
            for j, a in ipairs(current) do
                if j < i or j >= i + chunk then
                    candidate[#candidate + 1] = a
                end
            end
            if still_fails(candidate) then
                current = candidate
                granularity = math.max(granularity - 1, 2)
                reduced = true
            else
                i = i + chunk
            end
        end
        if not reduced then
            if granularity >= #current then
                break
            end
            granularity = math.min(granularity * 2, #current)
        end
    end
    return current
end

-- Exposed for the self-test (tests/run_selftest.lua); not part of the public API.
M._shrink = shrink
M._run_child = run_child

--- @param opts? { seeds?: integer, steps?: integer, start_seed?: integer, no_shrink?: boolean }
function M.run(opts)
    opts = opts or {}
    local src = require("tests.init").src
    local seeds = opts.seeds or 25
    local steps = opts.steps or 200
    local start_seed = opts.start_seed or 1

    -- Bounded worker pool: episodes are independent, so run up to `jobs` child
    -- nvims concurrently. Defaults to the CPU count (capped) — the suite is
    -- child-startup-bound, so concurrency is the main lever on wall time.
    local jobs = opts.jobs
        or math.min(
            8,
            (vim.uv or vim.loop).available_parallelism
                    and (vim.uv or vim.loop).available_parallelism()
                or 4
        )

    local out = io.stdout
    out:write(
        string.format(
            "agentic fuzz: %d seeds x %d steps, %d concurrent (nvim %s)\n",
            seeds,
            steps,
            jobs,
            vim.version() and tostring(vim.version()) or "?"
        )
    )

    local failures = {}
    local function describe(s, r)
        if r.killed_by_signal then
            return string.format(
                "seed %d: CHILD KILLED BY SIGNAL %s (likely SIGSEGV) — crash class!",
                s,
                tostring(r.signal or (r.code - 128))
            )
        elseif r.verdict then
            return string.format(
                "seed %d: failed at step %d: %s",
                s,
                r.verdict.failed_at or -1,
                table.concat(r.verdict.violations or {}, "; ")
            )
        end
        return string.format("seed %d: no verdict, exit %d", s, r.code)
    end

    local next_seed = start_seed
    local last_seed = start_seed + seeds - 1
    while next_seed <= last_seed do
        -- Fill a wave of up to `jobs` children, then wait for the whole wave.
        local wave = {}
        while #wave < jobs and next_seed <= last_seed do
            wave[#wave + 1] = {
                seed = next_seed,
                spawned = spawn_child({
                    seed = next_seed,
                    steps = steps,
                    src = src,
                }),
            }
            next_seed = next_seed + 1
        end
        for _, w in ipairs(wave) do
            local r = collect(w.spawned.handle:wait(), w.spawned.result_path)
            if r.ok then
                out:write(".")
            else
                out:write("F")
                failures[#failures + 1] =
                    { seed = w.seed, desc = describe(w.seed, r), result = r }
            end
            out:flush()
        end
    end
    out:write("\n")

    if #failures == 0 then
        out:write(string.format("PASS: all %d seeds clean.\n", seeds))
        return true
    end

    out:write(string.format("\n%d FAILING SEED(S):\n", #failures))
    for _, f in ipairs(failures) do
        out:write("  " .. f.desc .. "\n")
        local actions = f.result.verdict and f.result.verdict.actions
        if actions and not opts.no_shrink then
            out:write("    shrinking...\n")
            local minimal = shrink({ seed = f.seed, src = src }, actions)
            out:write(
                string.format(
                    "    minimal repro (%d actions): %s\n",
                    #minimal,
                    table.concat(minimal, ", ")
                )
            )
            out:write(
                string.format(
                    "    replay: make test-file FILE='%d %s'\n",
                    f.seed,
                    table.concat(minimal, ",")
                )
            )
        elseif actions then
            out:write(
                string.format(
                    "    full sequence (%d actions): %s\n",
                    #actions,
                    table.concat(actions, ", ")
                )
            )
        end
    end
    return false
end

return M
