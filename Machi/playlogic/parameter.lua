-- A parameter is a named value that game code changes: a flag, a counter,
-- quest progress. Parameters are the saved part of the game's logic (see
-- playlogic.store). Setting one recomputes every state linked to it.
--
-- Treat values as immutable: to change a table value, set a new table.

local utils = require "playlogic.utils"

local M = utils.new_class({
    name = utils.NIL,
    _value = utils.NIL,
    _states = utils.NIL,
})

-- Number of state updates running. Parameters can't be set meanwhile: an
-- update that changed a parameter could trigger itself without end.
local updating = 0

local base_new = M.new

-- Parameter:new({ name = "has_key", value = false })
function M:new(o)
    o = o or {}
    local p = base_new(self)
    p.name = o.name
    p._value = o.value
    -- Weak keys: a state that's no longer used elsewhere is collected and
    -- drops out of here by itself.
    p._states = setmetatable({}, { __mode = "k" })
    return p
end

function M:get()
    return self._value
end

-- Sets the value and recomputes the linked states. Returns true if the
-- value changed (setting an equal value does nothing).
function M:set(value)
    if updating > 0 then
        error(string.format("playlogic: can't set parameter %q inside a state update",
            tostring(self.name)), 2)
    end
    if utils.deep_equal(self._value, value) then
        return false
    end
    self._value = value
    for state in pairs(self._states) do
        state:recompute()
    end
    return true
end

-- Used by State.
function M:_link(state)
    self._states[state] = true
end

function M:_unlink(state)
    self._states[state] = nil
end

-- Runs a state's update procedure with parameter changes blocked.
function M._run_update(proc, state)
    updating = updating + 1
    local ok, result = pcall(proc, state)
    updating = updating - 1
    if not ok then
        error(result, 0)
    end
    return result
end

return M
