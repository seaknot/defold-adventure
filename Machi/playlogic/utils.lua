local function deep_equal(a, b)
    local function iter(a, b, path)
        if a == b then return true end
        if type(a) == "table" and type(b) == "table" then
            for k, v in pairs(b) do
                -- check if all keys in `b` exist in `a`.
                if type(a[k]) == "nil" then
                    -- print("differ: not on a:", path .. "." .. k)
                    return false
                end
            end
            for k, v in pairs(a) do
                if not iter(b[k], a[k], path .. "." .. tostring(k)) then return false end
            end
            return true
        end
        -- print("differ:", tostring(a) .. " ~= " .. tostring(b))
        return false
    end
    return iter(a, b, "")
end

local function serialize_iter(a, output, indent)
    local inner_indent = indent .. "    "
    if type(a) == "table" then
        output("{\n")
        for k, v in pairs(a) do
            output(inner_indent)
            if type(k) == "string" then
                output(string.format("[%q] = ", k))
            else
                output(string.format("[%3s] = ", tostring(k)))
            end
            serialize_iter(v, output, inner_indent)
            output(",\n")
        end
        output(indent .. "}")
    elseif type(a) == "string" then
        output(string.format("%q", a))
    else
        output(tostring(a))
    end
end

local function serialize(a)
    local parts = {}
    serialize_iter(a, function(x)
            parts[#parts + 1] = x
    end, "")
    return table.concat(parts)
end

-- Copies a table and the tables in it (keys too). Shared and cyclic
-- references are preserved; metatables are not copied. Non-tables are
-- returned as they are.
local function clone_table(tbl, seen)
    if type(tbl) ~= "table" then return tbl end
    seen = seen or {}
    if seen[tbl] then return seen[tbl] end
    local copy = {}
    seen[tbl] = copy
    for k, v in pairs(tbl) do
        copy[clone_table(k, seen)] = clone_table(v, seen)
    end
    return copy
end

local logger = print
local function log(...)
    if logger then
        logger(...)
    end
end

local function set_logger(proc)
    logger = proc
end

-- Stands for a nil default in a class prototype, so the field still counts
-- as declared.
local NIL = setmetatable({}, { __tostring = function() return "playlogic.NIL" end })

-- Makes a class from a prototype table of field defaults. Instances get
-- their own copy of each default (tables are cloned), see the class's
-- methods, and raise an error when a key that isn't in the prototype is
-- assigned, which catches typos.
local function new_class(prototype)
    local class = {}
    class.__index = class
    class.__newindex = function(tbl, key, value)
        if rawget(prototype, key) == nil then
            error("Unknown key: " .. tostring(key), 2)
        end
        rawset(tbl, key, value)
    end
    function class.new(cls, o)
        local obj = {}
        for k, v in pairs(prototype) do
            if v ~= NIL then
                obj[k] = clone_table(v)
            end
        end
        setmetatable(obj, cls)
        for k, v in pairs(o or {}) do
            obj[k] = v
        end
        return obj
    end
    return class
end

local module = {
    NIL = NIL,

    new_class = new_class,

    shuffle = function(tbl)
        for i = #tbl, 1, -1 do
            local m = math.random(i)
            tbl[i], tbl[m] = tbl[m], tbl[i]
        end
    end,

    deep_equal = deep_equal,

    serialize = serialize,

    clone_table = clone_table,

    log = log,
    set_logger = set_logger,
}

return module
