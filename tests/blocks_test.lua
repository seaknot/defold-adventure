local stubs = require "defold_stubs"
local grid = require "levels.blocks.grid"
local town = require "levels.blocks.town"
local walls = require "levels.walls"
local collision = require "levels.collision"
local pathfinding = require "levels.pathfinding"
local props = require "levels.props.props"
local roads = require "levels.blocks.roads"
local layout = require "levels.test_level_blocks"

local R = 0.3

local function level_walls(without_props)
    local w, built = walls.new(), town.build(layout)
    w:set_bounds(built.bounds)
    for _, polygon in ipairs(built.walls) do
        w:add(polygon)
    end
    for _, prop in ipairs(without_props and {} or layout.props) do
        w:add(props.footprint(prop))
    end
    return w
end

local function turn(a, b, c)
    return (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
end

-- Open ground with one square wall turned 45 degrees around 5, 5.
local function open_ground(polygons)
    local rows = {}
    for i = 1, 10 do rows[i] = ("."):rep(10) end
    local w = stubs.walls(rows)
    for _, p in ipairs(polygons) do w:add(p) end
    return collision.new(w)
end
local DIAMOND = { { x = 5, y = 3 }, { x = 7, y = 5 }, { x = 5, y = 7 }, { x = 3, y = 5 } }

describe("grid", function()
    it("gives the same grid for the same seed", function()
        local a, b = grid.generate(layout.grid), grid.generate(layout.grid)
        for i, p in ipairs(a.points) do
            assert.equals(p.x, b.points[i].x)
            assert.equals(p.y, b.points[i].y)
        end
    end)
    it("has only convex, counterclockwise quads, for any seed", function()
        for seed = 1, 20 do
            local g = grid.generate({ seed = seed, rings = 5, cell = 1.8, tidy = seed % 4 })
            for _, q in ipairs(g.quads) do
                for i = 1, 4 do
                    assert(turn(g.points[q[i]], g.points[q[i % 4 + 1]], g.points[q[(i + 1) % 4 + 1]]) > 0,
                        "seed " .. seed)
                end
            end
        end
    end)
    it("has an outline through the points of the rim, around all the quads", function()
        local g = grid.generate(layout.grid)
        local rim, area, inside = 0, 0, 0
        for _, p in ipairs(g.points) do
            if p.rim then rim = rim + 1 end
        end
        local outline = grid.outline(g)
        assert.equals(rim, #outline)
        for i, a in ipairs(outline) do
            local b = outline[i % #outline + 1]
            area = area + (a.x * b.y - a.y * b.x) / 2
        end
        for _, q in ipairs(g.quads) do
            for i = 1, 4 do
                local a, b = g.points[q[i]], g.points[q[i % 4 + 1]]
                inside = inside + (a.x * b.y - a.y * b.x) / 2
            end
        end
        assert(area > 0 and math.abs(area - inside) < 1e-6)
    end)
    it("has fewer irregular points the more it's tidied", function()
        local function irregular(tidy)
            local count = 0
            for seed = 1, 20 do
                local g = grid.generate({ seed = seed, rings = 4, cell = 1, tidy = tidy, iterations = 0 })
                local quads = {}
                for _, q in ipairs(g.quads) do
                    for _, p in ipairs(q) do quads[p] = (quads[p] or 0) + 1 end
                end
                for i, p in ipairs(g.points) do
                    if not p.rim and quads[i] ~= 4 then count = count + 1 end
                end
            end
            return count
        end
        local none, some, much = irregular(0), irregular(1), irregular(10)
        assert(some < 0.9 * none and much < 0.7 * some, none .. ", " .. some .. ", " .. much)
    end)
    it("has nearly square quads, also along the rim", function()
        for seed = 1, 20 do
            local g = grid.generate({ seed = seed, rings = 3, cell = 1 })
            local off, count = 0, 0
            for _, q in ipairs(g.quads) do
                for i = 1, 4 do
                    local a, b, c = g.points[q[i]], g.points[q[i % 4 + 1]], g.points[q[(i + 1) % 4 + 1]]
                    local ux, uy, vx, vy = b.x - a.x, b.y - a.y, c.x - b.x, c.y - b.y
                    off = off + math.abs(math.deg(math.atan2(ux * vy - uy * vx, ux * vx + uy * vy)) - 90)
                    count = count + 1
                end
            end
            assert(off / count < 10, "seed " .. seed .. ": " .. off / count)
        end
    end)
end)

describe("town", function()
    it("has a piece for every case, turned to the filled corners", function()
        local own = { corner = "1000", side = "1100", diagonal = "1010", notch = "1110", full = "1111" }
        for case = 1, 15 do
            local filled = {}
            for i = 1, 4 do filled[i] = math.floor(case / 2 ^ (i - 1)) % 2 == 1 end
            local name, by = town.piece_for(filled)
            for i = 1, 4 do
                assert.equals(own[name]:sub(i, i) == "1", filled[(i - 1 + by) % 4 + 1])
            end
        end
        assert.is_nil((town.piece_for({ false, false, false, false })))
    end)
    it("keeps the test level's characters clear of the walls", function()
        local w = level_walls()
        assert(not w:blocked(0, 0, R))
        local file = assert(io.open("Machi/levels/test_level.collection.collection"))
        local text = file:read("*a")
        file:close()
        local count = 0
        for x, y in text:gmatch('prototype: "/npc[^\n]*\n  position {\n    x: (%S+)\n    y: (%S+)') do
            count = count + 1
            assert(not w:blocked(tonumber(x), tonumber(y), R), x .. ", " .. y)
            -- The player can walk up to them.
            local c = collision.new(w)
            local spot = pathfinding.nearest_walkable(c, vmath.vector3(tonumber(x), y - 1), R, 1)
            assert(spot and pathfinding.find_path(c, vmath.vector3(0, 0), spot, R), x .. ", " .. y)
        end
        assert.equals(5, count)
    end)
end)

describe("props", function()
    it("turns footprints counterclockwise", function()
        local p = props.footprint({ "car_sedan", 10, 20, 90 })
        -- The front right corner, at -X -Y unturned.
        assert(math.abs(p[1].x - 12.12) < 1e-6 and math.abs(p[1].y - 19.06) < 1e-6)
        for i = 1, 4 do
            assert(turn(p[i], p[i % 4 + 1], p[(i + 1) % 4 + 1]) > 0)
        end
    end)
    it("has a game object, a model and a factory for every kind", function()
        local file = assert(io.open("Machi/levels/props/props.go"))
        local factories = file:read("*a")
        file:close()
        for kind in pairs(props.kinds) do
            assert(factories:find('id: "' .. kind .. '"', 1, true), kind)
            assert(io.open("Machi/levels/props/" .. kind .. ".go"), kind):close()
            assert(io.open("Machi/assets/props/kaykit_city/" .. kind .. ".glb"), kind):close()
        end
    end)
    it("stand clear of buildings, water and each other in the test level", function()
        local w = level_walls(true)
        for _, prop in ipairs(layout.props) do
            local p = props.footprint(prop)
            for i, a in ipairs(p) do
                local b = p[i % 4 + 1]
                for t = 0, 1, 0.05 do
                    local x, y = a.x + t * (b.x - a.x), a.y + t * (b.y - a.y)
                    assert(not w:blocked(x, y, 0.05), prop[1] .. " at " .. x .. ", " .. y)
                end
            end
            w:add(p)
        end
    end)
    it("can be walked around in the test level", function()
        local c = collision.new(level_walls())
        for _, prop in ipairs(layout.props) do
            local p = props.footprint(prop)
            local sides = 0
            for i, a in ipairs(p) do
                local b = p[i % 4 + 1]
                local length = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)
                local spot = vmath.vector3((a.x + b.x) / 2 + (b.y - a.y) / length * 0.4,
                    (a.y + b.y) / 2 - (b.x - a.x) / length * 0.4)
                if pathfinding.find_path(c, vmath.vector3(0, 0), spot, R) then sides = sides + 1 end
            end
            -- One side may be against a building.
            assert(sides >= 3, prop[1] .. ": " .. sides)
        end
    end)
end)

describe("ground", function()
    local built = town.build(layout)
    local g = built.grid
    it("keeps the quads convex after fitting them to the roads", function()
        for _, q in ipairs(g.quads) do
            for i = 1, 4 do
                assert(turn(g.points[q[i]], g.points[q[i % 4 + 1]], g.points[q[(i + 1) % 4 + 1]]) > 0)
            end
        end
    end)
    it("has no very short sides, for any seed", function()
        for seed = 1, 20 do
            local options = { seed = seed, rings = layout.grid.rings, cell = layout.grid.cell, tidy = layout.grid.tidy }
            local fitted = town.build({ grid = options, ground = layout.ground, floor_height = 2, blocks = {} }).grid
            for _, q in ipairs(fitted.quads) do
                for i = 1, 4 do
                    local a, b = fitted.points[q[i]], fitted.points[q[i % 4 + 1]]
                    local length = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
                    assert(length > options.cell / 2, "seed " .. seed .. ": " .. length)
                end
            end
        end
    end)
    it("makes the road reach one cell to each side", function()
        local sum, count = 0, 0
        for _, q in ipairs(g.quads) do
            for i = 1, 4 do
                local a, b = q[i], q[i % 4 + 1]
                local pa, pb = g.points[a], g.points[b]
                local x, y = (pa.x + pb.x) / 2, (pa.y + pb.y) / 2
                -- The straight part of the road along Y, north of the crossing.
                if (built.ground[a] == 4) ~= (built.ground[b] == 4) and y > 2 and y < 15 then
                    local off = math.abs(math.abs(x - 4.5) - layout.grid.cell / 2)
                    assert(off < 0.7, off)
                    sum, count = sum + off, count + 1
                end
            end
        end
        assert(count > 6 and sum / count < 0.3, sum / count)
    end)
    it("runs a grid line down the middle of the road", function()
        local count = 0
        for i, p in ipairs(g.points) do
            if built.ground[i] == 4 and p.y > 2 then
                assert(math.abs(p.x - 4.5) < 0.5, p.x)
                count = count + 1
            end
        end
        assert(count >= 4, count)
    end)
    it("covers every cell from corner to corner", function()
        -- The lowest layer of each cell fills it.
        local full = {}
        for _, p in ipairs(built.pieces) do
            if p.name == "ground_full" then full[p.x .. "," .. p.y] = true end
        end
        local count = 0
        for _ in pairs(full) do count = count + 1 end
        assert.equals(#g.quads, count)
    end)
    it("blocks the water and the level's edge", function()
        local w = level_walls()
        assert(w:blocked(-8, 8.5, R))
        assert(w:blocked(0, 60, R))
        -- Just outside and just inside the middle of each side of the edge.
        for i, a in ipairs(built.bounds) do
            local b = built.bounds[i % #built.bounds + 1]
            local x, y = (a.x + b.x) / 2, (a.y + b.y) / 2
            local length = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)
            local nx, ny = (a.y - b.y) / length, (b.x - a.x) / length
            assert(w:blocked(x - 0.5 * nx, y - 0.5 * ny, R))
            assert(w:blocked(x + 0.2 * nx, y + 0.2 * ny, R))
            assert(not w:blocked(x + 0.4 * nx, y + 0.4 * ny, R))
        end
    end)
    it("lays a road piece on every cell that touches a road, and only there", function()
        local names = {}
        local file = assert(io.open("Machi/levels/blocks/blocks.go"))
        local factories = file:read("*a")
        file:close()
        for i, q in ipairs(g.quads) do
            local touches = false
            for _, p in ipairs(q) do touches = touches or built.ground[p] == 4 end
            assert.equals(touches, built.roads[i] ~= nil)
            if touches then
                local name = built.roads[i].name
                names[name] = (names[name] or 0) + 1
                assert(factories:find('id: "' .. name .. '"', 1, true), name)
            end
        end
        -- One junction, with a crosswalk on each of its 4 sides.
        assert.equals(4, names.road_junction_0 + names.road_junction_1)
        assert.equals(16, names.road_straight_crossing_0 + names.road_straight_crossing_1)
    end)
    it("has the right road tile for bends, T junctions and ends", function()
        -- A square grid with 5 x 5 points.
        local square = { points = {}, quads = {} }
        for y = 0, 4 do
            for x = 0, 4 do
                table.insert(square.points, { x = x, y = y, rim = x % 4 == 0 or y % 4 == 0 })
                if x < 4 and y < 4 then
                    local p = y * 5 + x + 1
                    table.insert(square.quads, { p, p + 1, p + 6, p + 5 })
                end
            end
        end
        -- The pieces around the middle, from +X +Y counterclockwise, turned to it.
        local function middle(...)
            local is_road = { [13] = true }
            for _, p in ipairs({ ... }) do is_road[p] = true end
            local pieces, out = roads.lay(square, is_road), {}
            for i, q in ipairs({ 11, 10, 6, 7 }) do
                assert.equals(i - 1, pieces[q].turn)
                out[i] = pieces[q].name:gsub("road_", "") .. (pieces[q].fan and "_fan" or "")
            end
            return table.concat(out, " ")
        end
        assert.equals("junction_0 junction_1 junction_0 junction_1", middle(14, 18, 12, 8))
        -- Closed toward -X, as the tile is; then toward -Y.
        assert.equals("tsplit_0 tsplit_1 tsplit_2 tsplit_3", middle(14, 18, 8))
        assert.equals("tsplit_3 tsplit_0 tsplit_1 tsplit_2", middle(14, 18, 12))
        -- The curved part of a bend is opposite the two roads.
        assert.equals("corner_curved_3 corner_curved_0 corner_curved_1 corner_curved_2", middle(14, 18))
        -- An end: curbs all around.
        assert.equals("straight_1 straight_0_fan straight_0_fan straight_0", middle(14))
    end)
    it("keeps buildings, characters and props but the cars off the roads", function()
        local w = walls.new()
        for i, q in ipairs(g.quads) do
            if built.roads[i] then
                local polygon = {}
                for k = 1, 4 do polygon[k] = g.points[q[k]] end
                w:add(polygon)
            end
        end
        for p, _ in pairs(built.floors) do
            local x, y = g.points[p].x, g.points[p].y
            assert(not w:blocked(x, y, 0.2), "block at " .. x .. ", " .. y)
        end
        for _, prop in ipairs(layout.props) do
            local on = w:blocked(prop[2], prop[3], 0.15)
            assert.equals(prop[1]:find("^car_") ~= nil, on)
        end
        local file = assert(io.open("Machi/levels/test_level.collection.collection"))
        local text = file:read("*a")
        file:close()
        for x, y in text:gmatch('\n  position {\n    x: (%S+)\n    y: (%S+)') do
            assert(not w:blocked(tonumber(x), tonumber(y), 0.1), x .. ", " .. y)
        end
    end)
    it("runs the roads to the level's edge", function()
        local ends = 0
        for i, p in ipairs(g.points) do
            if p.rim and built.ground[i] == 4 then
                ends = ends + 1
                assert(math.min(math.abs(p.x - 4.5), math.abs(p.y + 3.5)) < 0.3)
            end
        end
        assert.equals(4, ends)
    end)
end)

describe("walls", function()
    it("stops a mover at the wall and slides it along", function()
        local c = open_ground({ DIAMOND })
        local pos = vmath.vector3(1, 4)
        for _ = 1, 300 do
            pos = c:move(pos, vmath.vector3(0.03, 0), R)
            assert(not c:blocked(pos.x, pos.y, R))
        end
        assert(pos.x > 8 and pos.y < 3, "slides around the lower corner")
    end)
    it("doesn't let a long move jump in", function()
        local c = open_ground({ DIAMOND })
        local pos = c:move(vmath.vector3(1, 5), vmath.vector3(3.5, 0), R)
        assert(not c:blocked(pos.x, pos.y, R))
    end)
    it("lets a mover walk out", function()
        local c = open_ground({ DIAMOND })
        local pos = c:move(vmath.vector3(5, 5), vmath.vector3(4, 0), R)
        assert(math.abs(pos.x - 9) < 1e-3)
    end)
    it("keeps movers inside an edge that isn't convex", function()
        local w = walls.new()
        w:set_bounds({ { x = 0, y = 0 }, { x = 10, y = 0 }, { x = 10, y = 10 }, { x = 5, y = 4 }, { x = 0, y = 10 } })
        assert(w:blocked(5, 6, R) and w:blocked(5, 4.1, R) and w:blocked(-1, 5, R))
        assert(not w:blocked(5, 3, R) and not w:blocked(1, 7, R) and not w:blocked(9, 7, R))
        local c = collision.new(w)
        local pos = vmath.vector3(1, 7)
        for _ = 1, 400 do
            pos = c:move(pos, vmath.vector3(0.03, 0), R)
            assert(not c:blocked(pos.x, pos.y, R))
        end
        assert(pos.x > 9, "slides around the dent")
        local path = pathfinding.find_path(c, vmath.vector3(1, 7), vmath.vector3(9, 7), R)
        assert(path and #path > 1)
    end)
    it("is never entered, whatever the direction, in the test level", function()
        local c = collision.new(level_walls())
        for i = 0, 71 do
            local a = i * math.pi / 36
            local pos = vmath.vector3(0, 0)
            for _ = 1, 600 do
                pos = c:move(pos, vmath.vector3(0.04 * math.cos(a), 0.04 * math.sin(a)), R)
                assert(not c:blocked(pos.x, pos.y, R))
            end
        end
    end)
    it("is walked around by paths, which the player can follow", function()
        local c = open_ground({ DIAMOND })
        local pos = vmath.vector3(1.5, 5)
        local path = pathfinding.find_path(c, pos, vmath.vector3(8.5, 5), R)
        assert(#path > 1)
        for _, p in ipairs(path) do
            for _ = 1, 1000 do
                local dx, dy = p.x - pos.x, p.y - pos.y
                local dist = math.sqrt(dx * dx + dy * dy)
                if dist < 0.01 then break end
                local s = math.min(0.025, dist) / dist
                pos = c:move(pos, vmath.vector3(dx * s, dy * s), R)
            end
            assert(math.abs(pos.x - p.x) < 0.02 and math.abs(pos.y - p.y) < 0.02)
        end
    end)
    it("gives clicks on a wall a free point beside it", function()
        local c = open_ground({ DIAMOND })
        local p = pathfinding.nearest_walkable(c, vmath.vector3(4.2, 4.4), R, 3)
        assert(p and not c:blocked(p.x, p.y, R))
    end)
end)
