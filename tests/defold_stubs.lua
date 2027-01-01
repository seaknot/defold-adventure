-- Just enough of Defold's API to test level code outside the engine.

local M = {}

local V = {}
V.__index = V
V.__add = function(a, b) return vmath.vector3(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return vmath.vector3(a.x - b.x, a.y - b.y, a.z - b.z) end

vmath = {
    vector3 = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end,
}

-- Custom resources, read from the project folder.
sys = {
    load_resource = function(path)
        local file = io.open("Machi" .. path, "rb")
        local data = file and file:read("*a")
        if file then file:close() end
        return data
    end,
}

-- Walls from a map drawn as rows of text, top row first, with its lower left
-- corner at 0, 0 and 1 m cells. "." is floor, "~" water.
function M.walls(rows)
    local w = require("levels.walls").new()
    local width, height = #rows[1], #rows
    local function box(x0, y0, x1, y1)
        return { { x = x0, y = y0 }, { x = x1, y = y0 }, { x = x1, y = y1 }, { x = x0, y = y1 } }
    end
    w:set_bounds(box(0, 0, width, height))
    for i, row in ipairs(rows) do
        for x = 1, width do
            if row:sub(x, x) == "~" then
                w:add(box(x - 1, height - i, x, height - i + 1))
            end
        end
    end
    return w
end

return M
