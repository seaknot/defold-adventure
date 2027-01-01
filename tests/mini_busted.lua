-- The subset of the busted API the tests use (describe, it, assert.*), so
-- they run with plain LuaJIT and also unchanged under busted.

local M = { passed = 0, failed = 0, failures = {} }
local stack = {}

function describe(name, fn)
    stack[#stack + 1] = name
    fn()
    stack[#stack] = nil
end

function it(name, fn)
    local full = table.concat(stack, " ") .. " " .. name
    local ok, err = xpcall(fn, debug.traceback)
    if ok then
        M.passed = M.passed + 1
    else
        M.failed = M.failed + 1
        M.failures[#M.failures + 1] = full .. "\n    " .. tostring(err):gsub("\n", "\n    ")
    end
end

local function fail(msg, level)
    error(msg, (level or 1) + 2)
end

local function show(v)
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
end

local function deep_equal(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for k, v in pairs(a) do if not deep_equal(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local checks = {}
function checks.equals(expected, actual)
    if expected ~= actual then fail("expected " .. show(expected) .. ", got " .. show(actual)) end
end
checks.equal = checks.equals
function checks.same(expected, actual)
    if not deep_equal(expected, actual) then fail("tables differ") end
end
function checks.is_true(v) if v ~= true then fail("expected true, got " .. show(v)) end end
function checks.is_false(v) if v ~= false then fail("expected false, got " .. show(v)) end end
function checks.is_nil(v) if v ~= nil then fail("expected nil, got " .. show(v)) end end
function checks.is_not_nil(v) if v == nil then fail("expected a value, got nil") end end
function checks.has_error(fn, pattern)
    local ok, err = pcall(fn)
    if ok then fail("expected an error") end
    if pattern and not tostring(err):find(pattern, 1, true) then
        fail("error " .. show(tostring(err)) .. " doesn't contain " .. show(pattern))
    end
end

assert = setmetatable(checks, {
    __call = function(_, v, msg, ...)
        if not v then fail(msg or "assertion failed") end
        return v, msg, ...
    end,
})

return M
