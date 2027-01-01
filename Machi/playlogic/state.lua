-- A state is a value computed from parameters by an update procedure, for
-- example which line an NPC says. Game code reads `value` whenever it needs
-- it. States aren't saved: they're recomputed from the parameters.
--
--   local response = State:new()
--   response:link_param(has_key)
--   response:on_update(function(self)
--       return has_key:get() and "let_through" or "ask_for_key"
--   end)
--   if response.value == "let_through" then ... end
--
-- The update procedure gets the state and returns the new value. It must
-- not set parameters (that raises an error). `revision` goes up each time
-- `value` changes, so visuals can notice changes by comparing it with the
-- revision they last saw.

local utils = require "playlogic.utils"
local Parameter = require "playlogic.parameter"

local M = utils.new_class({
    value = utils.NIL,
    revision = 0,
    params = {},
    update_proc = utils.NIL,
})

-- Links a parameter: the state recomputes whenever it changes. Linking the
-- same parameter twice does nothing.
function M:link_param(param)
    for _, p in ipairs(self.params) do
        if p == param then
            return
        end
    end
    table.insert(self.params, param)
    param:_link(self)
    self:recompute()
end

function M:unlink_param(param)
    for i, p in ipairs(self.params) do
        if p == param then
            table.remove(self.params, i)
            param:_unlink(self)
            self:recompute()
            return
        end
    end
end

-- Sets the update procedure and computes the value with it.
function M:on_update(proc)
    self.update_proc = proc
    self:recompute()
end

function M:get()
    return self.value
end

-- Runs the update procedure. Called by the linked parameters; game code
-- doesn't need to.
function M:recompute()
    if not self.update_proc then
        return
    end
    local value = Parameter._run_update(self.update_proc, self)
    if not utils.deep_equal(value, self.value) then
        self.value = value
        self.revision = self.revision + 1
    end
end

return M
