-- Walls: convex polygons on the ground, which movers collide with as circles,
-- and the edge of the level, which they can't leave. Used by
-- levels/collision.lua.

local M = {}

-- Keeps movers this far from walls, so float rounding can't put them inside.
local EPS = 1e-4
-- Side of the squares that index the polygons (m).
local BUCKET = 2

local Walls = {}
Walls.__index = Walls

function M.new()
	return setmetatable({ buckets = {}, count = 0 }, Walls)
end

local function bucket(v)
	return math.floor(v / BUCKET)
end

function Walls:clear()
	self.buckets, self.count, self.bounds = {}, 0, nil
end

-- polygon: the level's edge, counterclockwise; it needn't be convex. Everything
-- outside is a wall. Pathfinding needs it, or a search may never end.
function Walls:set_bounds(polygon)
	self.bounds = polygon
end

-- polygon: list of { x, y }, convex and counterclockwise.
function Walls:add(polygon)
	local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
	for _, p in ipairs(polygon) do
		x0, y0 = math.min(x0, p.x), math.min(y0, p.y)
		x1, y1 = math.max(x1, p.x), math.max(y1, p.y)
	end
	for by = bucket(y0), bucket(y1) do
		self.buckets[by] = self.buckets[by] or {}
		for bx = bucket(x0), bucket(x1) do
			local row = self.buckets[by]
			row[bx] = row[bx] or {}
			table.insert(row[bx], polygon)
		end
	end
	self.count = self.count + 1
end

-- Distance from x, y to a polygon (negative inside) and its nearest edge point.
local function distance(polygon, x, y)
	local inside, best, nx, ny = true, math.huge, 0, 0
	for i, a in ipairs(polygon) do
		local b = polygon[i % #polygon + 1]
		local ex, ey = b.x - a.x, b.y - a.y
		if ex * (y - a.y) - ey * (x - a.x) < 0 then
			inside = false
		end
		local t = math.max(0, math.min(1, ((x - a.x) * ex + (y - a.y) * ey) / (ex * ex + ey * ey)))
		local px, py = a.x + t * ex, a.y + t * ey
		local d = math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
		if d < best then
			best, nx, ny = d, px, py
		end
	end
	return inside and -best or best, nx, ny
end

-- Distance from x, y to the level's edge, seen from inside (negative outside),
-- and the edge's nearest point.
local function edge_distance(bounds, x, y)
	local inside, best, nx, ny = false, math.huge, 0, 0
	local a = bounds[#bounds]
	for _, b in ipairs(bounds) do
		local ex, ey = b.x - a.x, b.y - a.y
		-- Inside if a ray along +X crosses the edge an odd number of times.
		if (a.y > y) ~= (b.y > y) and x < a.x + (y - a.y) / ey * ex then
			inside = not inside
		end
		local t = math.max(0, math.min(1, ((x - a.x) * ex + (y - a.y) * ey) / (ex * ex + ey * ey)))
		local px, py = a.x + t * ex, a.y + t * ey
		local d = (x - px) ^ 2 + (y - py) ^ 2
		if d < best then
			best, nx, ny = d, px, py
		end
		a = b
	end
	best = math.sqrt(best)
	return inside and best or -best, nx, ny
end

-- Distance to the nearest polygon if closer than r, and its nearest point.
function Walls:nearest(x, y, r)
	local best, nx, ny = r, nil, nil
	if self.bounds then
		local d, px, py = edge_distance(self.bounds, x, y)
		if d < best then
			best, nx, ny = d, px, py
		end
	end
	for by = bucket(y - r), bucket(y + r) do
		local row = self.buckets[by]
		for bx = bucket(x - r), bucket(x + r) do
			for _, polygon in ipairs(row and row[bx] or {}) do
				local d, px, py = distance(polygon, x, y)
				if d < best then
					best, nx, ny = d, px, py
				end
			end
		end
	end
	if nx then
		return best, nx, ny
	end
	return nil
end

-- Whether a circle of radius r at x, y overlaps a wall.
function Walls:blocked(x, y, r)
	return self:nearest(x, y, r) ~= nil
end

-- Moves a circle whose center is outside the walls out of them, which makes
-- it slide along. Returns nil if it can't (a gap too narrow for it).
function Walls:push_out(x, y, r)
	for _ = 1, 8 do
		local d, nx, ny = self:nearest(x, y, r)
		if not d then
			return x, y
		end
		if d <= 0 then
			return nil
		end
		local s = (r + EPS) / d
		x, y = nx + (x - nx) * s, ny + (y - ny) * s
	end
	return nil
end

-- The current level's walls. levels/blocks/blocks.script fills it in place.
M.level = M.new()

return M
