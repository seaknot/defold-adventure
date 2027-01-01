-- The ground of a level on an irregular grid: which kind each grid point has,
-- and the pieces to draw (see town.lua for how pieces fit cells).
--
-- Kinds are stacked (terrain.lua): each layer covers the points of its own
-- kind and all higher ones, so the kinds always meet without gaps.

local grid = require "levels.blocks.grid"
local terrain = require "levels.blocks.terrain"

local M = {}

-- Rounds of relaxation that fit the grid to the lines, and how far points
-- move toward them in each (0 to 1).
local FIT_ROUNDS = 300
local FIT_STRENGTH = 0.4
-- The same for a line's own points, toward its middle.
local CENTER_STRENGTH = 0.6
-- Sides of quads shorter than this (in cells) are pushed longer, and how much
-- of what's missing they get in each round. Straightening a line would
-- otherwise squeeze some of its points together.
local MIN_SIDE = 0.8
local SIDE_STRENGTH = 1.5
-- How far lines go on beyond the level's edge (m).
local EXTENSION = 100
-- How far from a line's middle the grid is regular (cells).
local REGULAR_REACH = 1
-- Height between layers (m), so the higher one is drawn over the lower. The
-- top one is at 0.
local LAYER_STEP = 0.005

local LEVEL = {}
for i, kind in ipairs(terrain) do
	LEVEL[kind.name] = i
end

-- Distance from x, y to a line { x1, y1, x2, y2, ... }, and its nearest point.
local function line_distance(line, x, y)
	local best, nx, ny = math.huge, 0, 0
	for i = 1, #line - 3, 2 do
		local ax, ay = line[i], line[i + 1]
		local ex, ey = line[i + 2] - ax, line[i + 3] - ay
		local t = math.max(0, math.min(1, ((x - ax) * ex + (y - ay) * ey) / (ex * ex + ey * ey)))
		local px, py = ax + t * ex, ay + t * ey
		local d = math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
		if d < best then
			best, nx, ny = d, px, py
		end
	end
	return best, nx, ny
end

local function covers(shape, x, y)
	if shape.box then
		local b = shape.box
		return x >= b[1] and y >= b[2] and x <= b[3] and y <= b[4]
	end
	return true
end

-- For grid.generate: regular along the lines, so that a line never turns
-- inside a cell. That would flatten the cell when the line is straightened.
function M.regular(shapes, cell)
	return function(x, y)
		for _, shape in ipairs(shapes) do
			if shape.line and line_distance(shape.line, x, y) < REGULAR_REACH * cell then
				return true
			end
		end
		return false
	end
end

local function nearest_point(points, x, y)
	local best, best_d
	for i, p in ipairs(points) do
		local d = (p.x - x) ^ 2 + (p.y - y) ^ 2
		if not best_d or d < best_d then
			best, best_d = i, d
		end
	end
	return best
end

-- The points of a chain of quad sides that follows a line closely.
local function route(g, line, cell)
	local neighbors = {}
	for i = 1, #g.points do
		neighbors[i] = {}
	end
	for _, q in ipairs(g.quads) do
		for i = 1, 4 do
			local a, b = q[i], q[i % 4 + 1]
			-- Rim edges are in one quad only, so add both ways. Doubles are fine.
			table.insert(neighbors[a], b)
			table.insert(neighbors[b], a)
		end
	end
	local chain = {}
	for i = 1, #line - 3, 2 do
		-- Dijkstra: a step costs more the farther it ends from the line.
		local segment = { line[i], line[i + 1], line[i + 2], line[i + 3] }
		local from = nearest_point(g.points, line[i], line[i + 1])
		local to = nearest_point(g.points, line[i + 2], line[i + 3])
		local cost, previous, done = { [from] = 0 }, {}, {}
		while not done[to] do
			local current
			for p = 1, #g.points do
				if cost[p] and not done[p] and (not current or cost[p] < cost[current]) then
					current = p
				end
			end
			done[current] = true
			local a = g.points[current]
			for _, n in ipairs(neighbors[current]) do
				local b = g.points[n]
				local step = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
				local c = cost[current] + step * (1 + (2 * line_distance(segment, b.x, b.y) / cell) ^ 2)
				if not cost[n] or c < cost[n] then
					cost[n], previous[n] = c, current
				end
			end
		end
		local p = to
		while p do
			chain[#chain + 1] = p
			p = previous[p]
		end
	end
	return chain
end

-- A copy of a line that goes on beyond the ends that are on the level's edge.
-- Otherwise the edge would be pulled in to where the line stops.
local function extend(line, chain, points)
	local long, n = { unpack(line) }, #line
	local function push_end(x, y, from_x, from_y)
		local dx, dy = line[x] - line[from_x], line[y] - line[from_y]
		local length = math.sqrt(dx * dx + dy * dy)
		long[x], long[y] = line[x] + dx / length * EXTENSION, line[y] + dy / length * EXTENSION
	end
	for _, p in ipairs(chain) do
		if points[p].rim then
			local first = (points[p].x - line[1]) ^ 2 + (points[p].y - line[2]) ^ 2
			local last = (points[p].x - line[n - 1]) ^ 2 + (points[p].y - line[n]) ^ 2
			if first < last then
				push_end(1, 2, 3, 4)
			else
				push_end(n - 1, n, n - 3, n - 2)
			end
		end
	end
	return long
end

-- Moves the points so that the edges of the lines fall where they should:
-- halfway between a point inside and one outside, where pieces are cut. The
-- lines' own points go to their middle. lines: lists of lines by level;
-- on_line: the line by point.
local function fit(g, levels, lines, cell, on_line, method)
	if next(lines) == nil then
		return
	end
	for _ = 1, FIT_ROUNDS do
		grid.relax(g.points, g.quads, 1, cell, method)
		local moves = {}
		for _, q in ipairs(g.quads) do
			for i = 1, 4 do
				local a, b = q[i], q[i % 4 + 1]
				local low, high = math.min(levels[a], levels[b]), math.max(levels[a], levels[b])
				for level = low + 1, high do
					local x = (g.points[a].x + g.points[b].x) / 2
					local y = (g.points[a].y + g.points[b].y) / 2
					local off, dx, dy = math.huge, 0, 0
					for _, line in ipairs(lines[level] or {}) do
						local d, nx, ny = line_distance(line, x, y)
						if d - cell / 2 < off and d > 0 then
							off, dx, dy = d - cell / 2, (x - nx) / d, (y - ny) / d
						end
					end
					if off < math.huge then
						for _, p in ipairs({ a, b }) do
							local m = moves[p] or { 0, 0, 0 }
							moves[p] = m
							m[1], m[2], m[3] = m[1] - off * dx, m[2] - off * dy, m[3] + 1
						end
					end
				end
			end
		end
		for _, q in ipairs(g.quads) do
			for i = 1, 4 do
				local a, b = g.points[q[i]], g.points[q[i % 4 + 1]]
				local dx, dy = b.x - a.x, b.y - a.y
				local length = math.sqrt(dx * dx + dy * dy)
				local missing = MIN_SIDE * cell - length
				if missing > 0 and length > 0 then
					-- Half for each end; both quads of a side push it.
					local push = SIDE_STRENGTH * missing / length / 4
					a.x, a.y = a.x - push * dx, a.y - push * dy
					b.x, b.y = b.x + push * dx, b.y + push * dy
				end
			end
		end
		for i, p in ipairs(g.points) do
			local m = moves[i]
			if m then
				p.x, p.y = p.x + FIT_STRENGTH * m[1] / m[3], p.y + FIT_STRENGTH * m[2] / m[3]
			end
			if on_line[i] then
				local _, nx, ny = line_distance(on_line[i], p.x, p.y)
				p.x, p.y = p.x + CENTER_STRENGTH * (nx - p.x), p.y + CENTER_STRENGTH * (ny - p.y)
			end
		end
	end
end

-- Gives each point the kind of the last shape over it, then fits the grid to
-- the lines, which are one cell wide. Returns the kinds as levels (indices in
-- terrain.lua) by point. method: how to relax the grid (grid.relax).
function M.lay(g, shapes, cell, method)
	local levels, lines, on_line = {}, {}, {}
	for _, shape in ipairs(shapes) do
		local level = assert(LEVEL[shape[1]], "unknown ground")
		if shape.line then
			local chain = route(g, shape.line, cell)
			local line = extend(shape.line, chain, g.points)
			for _, p in ipairs(chain) do
				levels[p], on_line[p] = level, line
			end
			lines[level] = lines[level] or {}
			table.insert(lines[level], line)
		else
			for i, p in ipairs(g.points) do
				if covers(shape, p.x, p.y) then
					levels[i] = level
				end
			end
		end
	end
	assert(#levels == #g.points, "the first shape must cover everything")
	fit(g, levels, lines, cell, on_line, method)
	return levels
end

-- Height of a kind's layer, by its level (m).
function M.height(level)
	return (level - #terrain) * LAYER_STEP
end

-- Calls add(prefix, filled, z, color) for each layer of a cell that can be
-- seen; prefix is of the pieces' names.
function M.each_layer(quad, levels, add)
	local function filled_from(level)
		local filled, count = {}, 0
		for i = 1, 4 do
			filled[i] = levels[quad[i]] >= level
			count = count + (filled[i] and 1 or 0)
		end
		return filled, count
	end
	for level, kind in ipairs(terrain) do
		local filled, count = filled_from(level)
		local _, above = filled_from(level + 1)
		-- Skip layers that show nothing: hidden, or the same as the next one.
		local shows = false
		for i = 1, 4 do
			shows = shows or levels[quad[i]] == level
		end
		if count > 0 and above < 4 and shows then
			local z = M.height(level)
			if kind.border then
				add("border_", filled, z - LAYER_STEP / 2, kind.border)
			end
			add("ground_", filled, z, kind.color)
		end
	end
end

-- The part of a cell that can't be walked on, as a convex polygon, or nil.
-- corner: the cell's 4 points.
function M.blocked_part(quad, corner, levels)
	local outline = {}
	for i = 1, 4 do
		local j = i % 4 + 1
		local here, there = terrain[levels[quad[i]]].blocked, terrain[levels[quad[j]]].blocked
		if here then
			outline[#outline + 1] = { x = corner[i].x, y = corner[i].y }
		end
		if here ~= there then
			outline[#outline + 1] = { x = (corner[i].x + corner[j].x) / 2, y = (corner[i].y + corner[j].y) / 2 }
		end
	end
	return #outline > 0 and outline or nil
end

return M
