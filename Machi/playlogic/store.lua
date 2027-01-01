-- A store holds named parameters and saves them as a key-value table.
--
--   local store = Store:new()
--   local has_key = store:define("has_key", false)
--   ...
--   local data = store:save()      -- { has_key = true, ... }
--   new_store:load(data)
--
-- Values should be booleans, numbers, strings or tables of those, so the
-- saved table can be written to disk (e.g. with sys.save in Defold).

local utils = require "playlogic.utils"
local Parameter = require "playlogic.parameter"

local M = utils.new_class({
    _params = {},
    -- Loaded values for parameters that aren't defined (yet), e.g. ones a
    -- level defines when it loads. They're applied on define and saved again.
    _pending = {},
})

-- Defines a parameter with a default value and returns it. If a loaded
-- value is waiting for this name, the parameter starts with that instead.
function M:define(name, default)
    if type(name) ~= "string" then
        error("playlogic: parameter names must be strings", 2)
    end
    if self._params[name] then
        error("playlogic: parameter already defined: " .. name, 2)
    end
    local value = default
    if self._pending[name] ~= nil then
        value = self._pending[name]
        self._pending[name] = nil
    end
    local p = Parameter:new({ name = name, value = value })
    self._params[name] = p
    return p
end

-- The parameter with this name; an error if there's none.
function M:param(name)
    local p = self._params[name]
    if not p then
        error("playlogic: unknown parameter: " .. tostring(name), 2)
    end
    return p
end

function M:has(name)
    return self._params[name] ~= nil
end

-- All values by name, as a new table (safe to keep or write out).
function M:save()
    local data = {}
    for name, value in pairs(self._pending) do
        data[name] = utils.clone_table(value)
    end
    for name, p in pairs(self._params) do
        data[name] = utils.clone_table(p:get())
    end
    return data
end

-- Sets parameters from a table made by save(). Parameters missing from it
-- keep their current values, so load into a fresh store. Linked states
-- recompute as the values change.
function M:load(data)
    for name, value in pairs(data) do
        local p = self._params[name]
        if p then
            p:set(utils.clone_table(value))
        else
            self._pending[name] = utils.clone_table(value)
        end
    end
end

return M
