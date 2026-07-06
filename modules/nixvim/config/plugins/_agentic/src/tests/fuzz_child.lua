-- One fuzz episode, run in its OWN nvim process so a hard crash (SIGSEGV) kills
-- only this child and the parent observes the signal. Reads its job from env:
--   AGENTIC_FUZZ_SEED    integer seed (RNG + action stream)
--   AGENTIC_FUZZ_STEPS   number of actions to run
--   AGENTIC_FUZZ_REPLAY  optional JSON array of action names to replay verbatim
--                        (used by the shrinker; overrides random picking)
--   AGENTIC_FUZZ_RESULT  path to write the JSON verdict
--
-- Verdict JSON: { ok: bool, seed, steps, actions: [..], failed_at, violations }
-- The child ALWAYS tries to write the verdict; if it dies by signal first, the
-- file is absent/partial and the parent treats the exit signal as the failure.

local function main()
    require("tests.init")
    local harness = require("tests.harness")
    local oracle = require("tests.oracle")
    local support = require("tests.support")

    local seed = tonumber(vim.env.AGENTIC_FUZZ_SEED) or 1
    local steps = tonumber(vim.env.AGENTIC_FUZZ_STEPS) or 200
    local result_path = vim.env.AGENTIC_FUZZ_RESULT
    local replay = nil
    if vim.env.AGENTIC_FUZZ_REPLAY and vim.env.AGENTIC_FUZZ_REPLAY ~= "" then
        replay = vim.json.decode(vim.env.AGENTIC_FUZZ_REPLAY)
        steps = #replay
    end

    local verdict = {
        ok = true,
        seed = seed,
        steps = steps,
        actions = {},
        failed_at = nil,
        violations = {},
    }

    local h = harness.mount(seed)

    for i = 1, steps do
        local name = replay and replay[i] or h:pick_action()
        verdict.actions[i] = name

        local ok, err = h:run_action(name)
        if not ok then
            verdict.ok = false
            verdict.failed_at = i
            verdict.violations = { "action errored: " .. tostring(err) }
            break
        end

        support.flush()

        local violations = oracle.check(h)
        if #violations > 0 then
            verdict.ok = false
            verdict.failed_at = i
            verdict.violations = violations
            break
        end
    end

    -- Teardown is itself under test: a crash/orphan during close is a failure.
    if verdict.ok then
        local ok_close = pcall(function()
            h:teardown()
        end)
        if not ok_close then
            verdict.ok = false
            verdict.failed_at = steps
            verdict.violations = { "teardown errored" }
        end
    else
        pcall(function()
            h:teardown()
        end)
    end

    if result_path then
        local fd = io.open(result_path, "w")
        if fd then
            fd:write(vim.json.encode(verdict))
            fd:close()
        end
    end
end

-- Any uncaught error becomes a written verdict too (distinct from signal-death).
local ok, err = pcall(main)
if not ok then
    local path = vim.env.AGENTIC_FUZZ_RESULT
    if path then
        local fd = io.open(path, "w")
        if fd then
            fd:write(vim.json.encode({
                ok = false,
                seed = tonumber(vim.env.AGENTIC_FUZZ_SEED),
                violations = { "child crashed: " .. tostring(err) },
            }))
            fd:close()
        end
    end
end

vim.cmd("qa!")
