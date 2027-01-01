-- Runs test files: luajit tests/run.lua tests/*_test.lua
-- Modules resolve like in Defold: from the project root (Machi/).

package.path = "Machi/?.lua;tests/?.lua;" .. package.path
local runner = require "mini_busted"

for _, file in ipairs(arg) do
    local chunk, err = loadfile(file)
    if not chunk then
        runner.failed = runner.failed + 1
        runner.failures[#runner.failures + 1] = err
    else
        chunk()
    end
end

for _, f in ipairs(runner.failures) do
    print("FAIL " .. f)
end
print(string.format("%d passed, %d failed", runner.passed, runner.failed))
os.exit(runner.failed == 0 and 0 or 1)
