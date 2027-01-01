-- Turns a layout into pieces to place on an irregular grid (dual grid).
--
-- Blocks sit on the grid's points. Each quad between points gets one piece,
-- chosen by which of its four corners have a block, so five pieces cover
-- every case. The piece is then bent to the quad's shape (block.vp).

local grid = require "levels.blocks.grid"
local ground = require "levels.blocks.ground"
local roads = require "levels.blocks.roads"
local terrain = require "levels.blocks.terrain"

local M = {}

-- How far below the road pieces plain ground is (m), to hide gaps between them.
local ROAD_BASE = 0.03
-- How much of a fanned-out piece's collapsed side is left (0 to 1): some, or the
-- shader can't turn its normals.
local FAN_SIDE = 0.002

-- Piece by filled corners, "1" or "0" in counterclockwise order. A piece's
-- own corners start at its -X -Y corner; other cases are turns of these.
local PIECES = {
	["1000"] = "corner",
	["1100"] = "side",
	["1010"] = "diagonal",
	["1110"] = "notch",
	["1111"] = "full",
}

-- Piece name and how many corners to turn it by, or nil if all are empty.
function M.piece_for(filled)
	for turn = 0, 3 do
		local key = ""
		for i = 0, 3 do
			key = key .. (filled[(i + turn) % 4 + 1] and "1" or "0")
		end
		if PIECES[key] then
			return PIECES[key], turn
		end
	end
	return nil
end

-- The grid point nearest to x, y that can hold a block (not on the rim).
local function nearest_point(points, x, y)
	local best, best_d
	for i, p in ipairs(points) do
		local d = (p.x - x) ^ 2 + (p.y - y) ^ 2
		if not p.rim and (not best_d or d < best_d) then
			best, best_d = i, d
		end
	end
	return best
end

-- layout: { grid = options for grid.generate, ground = shapes for ground.lay,
-- floor_height, blocks = list of { x, y, floors } }. Each block goes to the
-- nearest grid point.
-- Returns { grid, floors = floors by point index, ground = levels by point
--   index, roads = road pieces by quad index, bounds = the level's edge,
--   pieces = { { name, x, y, z, height, size, corners, color } }, with the corners
--     relative to x, y in the piece's own order, and size the side of a
--     square around x, y that holds them,
--   walls = { polygon } }, convex { { x, y } }: the blocks' outline on the
--   ground, and water.
function M.build(layout)
	local g = grid.generate(layout.grid, ground.regular(layout.ground, layout.grid.cell))
	local levels = ground.lay(g, layout.ground, layout.grid.cell, layout.grid.relax)
	local is_road = {}
	for i, level in ipairs(levels) do
		is_road[i] = terrain[level].tiles
	end
	local road_pieces = roads.lay(g, is_road)
	local floors, top = {}, 0
	for _, block in ipairs(layout.blocks) do
		local p = nearest_point(g.points, block[1], block[2])
		floors[p] = math.max(floors[p] or 0, block[3])
		top = math.max(top, block[3])
	end

	local pieces, walls = {}, {}
	for index, quad in ipairs(g.quads) do
		local corner, cx, cy = {}, 0, 0
		for i = 1, 4 do
			corner[i] = g.points[quad[i]]
			cx, cy = cx + corner[i].x / 4, cy + corner[i].y / 4
		end
		local reach = 0
		for i = 1, 4 do
			reach = math.max(reach, math.abs(corner[i].x - cx), math.abs(corner[i].y - cy))
		end
		local function add_named(name, turn, z, height, color, fan)
			local corners = {}
			for i = 1, 4 do
				local c = corner[(i - 1 + turn) % 4 + 1]
				corners[i] = { x = c.x - cx, y = c.y - cy }
			end
			if fan then
				local a, b, d = corners[1], corners[2], corners[4]
				local function near(p)
					return { x = a.x + (p.x - a.x) * FAN_SIDE, y = a.y + (p.y - a.y) * FAN_SIDE }
				end
				corners = { near(b), b, d, near(d) }
			end
			pieces[#pieces + 1] = {
				name = name, x = cx, y = cy, z = z, height = height, size = 2 * reach,
				corners = corners, color = color,
			}
		end
		local function add_piece(prefix, filled, z, height, color)
			local name, turn = M.piece_for(filled)
			if name then
				add_named(prefix .. name, turn, z, height, color)
			end
		end
		local road = road_pieces[index]
		if road then
			if road.fan then
				-- The rest of the cell is like the corner across.
				local level = levels[quad[(road.turn + 2) % 4 + 1]]
				add_named("ground_full", 0, ground.height(level), 1, terrain[level].color)
			else
				local level = math.max(levels[quad[1]], levels[quad[2]], levels[quad[3]], levels[quad[4]])
				add_named("ground_full", 0, -ROAD_BASE, 1, terrain[level].color)
			end
			add_named(road.name, road.turn, 0, roads.HEIGHT, nil, road.fan)
		else
			ground.each_layer(quad, levels, function(prefix, filled, z, color)
				add_piece(prefix, filled, z, 1, color)
			end)
		end
		walls[#walls + 1] = ground.blocked_part(quad, corner, levels)
		for floor = 1, top do
			local filled = {}
			for i = 1, 4 do
				filled[i] = (floors[quad[i]] or 0) >= floor
			end
			add_piece("", filled, (floor - 1) * layout.floor_height, layout.floor_height)
		end
		for i = 1, 4 do
			if floors[quad[i]] then
				local c, after, before = corner[i], corner[i % 4 + 1], corner[(i - 2) % 4 + 1]
				walls[#walls + 1] = {
					{ x = c.x, y = c.y },
					{ x = (c.x + after.x) / 2, y = (c.y + after.y) / 2 },
					{ x = cx, y = cy },
					{ x = (c.x + before.x) / 2, y = (c.y + before.y) / 2 },
				}
			end
		end
	end
	return {
		grid = g, floors = floors, ground = levels, roads = road_pieces, bounds = grid.outline(g),
		pieces = pieces, walls = walls,
	}
end

return M
