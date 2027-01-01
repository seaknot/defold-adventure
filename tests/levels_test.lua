local stubs = require "defold_stubs"
local collision = require "levels.collision"
local pathfinding = require "levels.pathfinding"

local R = 0.3

local function level(rows, obstacles)
    return collision.new(stubs.walls(rows), obstacles)
end

local OPEN = { "......", "......", "......", "......", "......", "......" }

local function near(expected, actual, tolerance)
    assert(math.abs(expected - actual) < (tolerance or 1e-3), "expected " .. expected .. ", got " .. actual)
end

-- Follows a path like the player does and checks it arrives.
local function walk(c, from, path)
    local pos = from
    for _, p in ipairs(path) do
        for _ = 1, 2000 do
            local dx, dy = p.x - pos.x, p.y - pos.y
            local dist = math.sqrt(dx * dx + dy * dy)
            if dist < 0.01 then break end
            local s = math.min(0.025, dist) / dist
            pos = c:move(pos, vmath.vector3(dx * s, dy * s), R)
        end
        near(p.x, pos.x, 0.02)
        near(p.y, pos.y, 0.02)
    end
end

describe("collision", function()
    it("stops at map edges and water", function()
        local c = level({ "....", ".~..", "...." })
        near(0.3, c:move(vmath.vector3(1, 0.5), vmath.vector3(-5, 0), R).x)
        near(0.7, c:move(vmath.vector3(0.5, 1.5), vmath.vector3(2, 0), R).x)
    end)
    it("stops flush against an obstacle from each side", function()
        local c = level(OPEN, { { x = 3, y = 3, radius = 0.3 } })
        near(2.4, c:move(vmath.vector3(1, 3), vmath.vector3(4, 0), R).x)
        near(3.6, c:move(vmath.vector3(5, 3), vmath.vector3(-4, 0), R).x)
        near(2.4, c:move(vmath.vector3(3, 1), vmath.vector3(0, 4), R).y)
        near(3.6, c:move(vmath.vector3(3, 5), vmath.vector3(0, -4), R).y)
    end)
    it("slides along an obstacle", function()
        local c = level(OPEN, { { x = 3, y = 3, radius = 0.3 } })
        local p = c:move(vmath.vector3(2.3, 3), vmath.vector3(0.4, 0.4), R)
        near(2.4, p.x)
        near(3.4, p.y)
    end)
    it("lets a mover walk out of an obstacle", function()
        local c = level(OPEN, { { x = 3, y = 3, radius = 0.3 } })
        near(4, c:move(vmath.vector3(3, 3), vmath.vector3(1, 0), R).x)
    end)
end)

describe("pathfinding", function()
    it("goes straight on open ground", function()
        local path = pathfinding.find_path(level(OPEN), vmath.vector3(0.5, 0.5), vmath.vector3(5.5, 4), R)
        assert.equals(1, #path)
    end)
    it("goes around water and refuses it as a destination", function()
        local c = level({ "......", "..~~..", "..~~..", "..~~..", "..~~.." })
        local from = vmath.vector3(0.5, 0.5)
        local path = pathfinding.find_path(c, from, vmath.vector3(5.5, 0.5), R)
        assert(#path > 1)
        walk(c, from, path)
        local none, reason = pathfinding.find_path(c, from, vmath.vector3(3, 1.5), R)
        assert.is_nil(none)
        assert.equals("destination is blocked", reason)
    end)
    it("fails when the destination is enclosed", function()
        local c = level({ ".....", ".~~~.", ".~.~.", ".~~~.", "....." })
        local none, reason = pathfinding.find_path(c, vmath.vector3(0.5, 0.5), vmath.vector3(2.5, 2.5), R)
        assert.is_nil(none)
        assert.equals("no path", reason)
    end)
    it("goes around obstacles wherever they stand in a cell", function()
        for i = 0, 10 do
            for j = 0, 10 do
                local c = level(OPEN, { { x = 2.5 + i / 10, y = 2.5 + j / 10, radius = 0.3 } })
                for _, ends in ipairs({ { 0.5, 3, 5.5, 3 }, { 3, 5.5, 3, 0.5 }, { 0.5, 0.5, 5.5, 5.5 } }) do
                    local from = vmath.vector3(ends[1], ends[2])
                    walk(c, from, pathfinding.find_path(c, from, vmath.vector3(ends[3], ends[4]), R))
                end
            end
        end
    end)
    it("starts and ends right beside an obstacle", function()
        local c = level(OPEN, { { x = 3, y = 2.5, radius = 0.3 } })
        local left, right = vmath.vector3(2.399, 2.5), vmath.vector3(3.601, 2.5)
        walk(c, left, pathfinding.find_path(c, left, right, R))
        walk(c, right, pathfinding.find_path(c, right, left, R))
    end)
    it("is blocked by an obstacle filling a one-cell gap", function()
        local rows = { "..~..", ".....", "..~.." }
        local from, to = vmath.vector3(0.5, 1.5), vmath.vector3(4.5, 1.5)
        assert.equals(1, #pathfinding.find_path(level(rows), from, to, R))
        local c = level(rows, { { x = 2.5, y = 1.5, radius = 0.3 } })
        assert.is_nil((pathfinding.find_path(c, from, to, R)))
    end)
    it("finds the nearest free point beside an obstacle", function()
        local c = level(OPEN, { { x = 3, y = 3, radius = 0.3 } })
        local p = pathfinding.nearest_walkable(c, vmath.vector3(2.8, 3), R, 3)
        near(2.399, p.x)
        near(3, p.y)
    end)
end)
