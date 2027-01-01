-- Collision on the XY plane.
--
-- Walls (levels/walls.lua) are polygons of any direction, which movers hit as
-- circles: buildings, water and the edge of the level. Characters standing
-- in the way are obstacles: axis-aligned squares (see npc/registry.lua),
-- against which movers are squares too (half size `radius`). Movers slide
-- along both.

local M = {}

-- Keeps movers this far from obstacles, so float rounding can't put them
-- inside.
local EPS = 1e-4

local Collider = {}
Collider.__index = Collider

-- walls: a walls.new().
-- obstacles: optional list of { x, y, radius }.
-- Both are kept by reference, so entries can come and go.
function M.new(walls, obstacles)
	return setmetatable({ walls = walls, obstacles = obstacles or {} }, Collider)
end

-- Whether a square of half size r centered at x, y overlaps an obstacle.
function Collider:obstacle_blocked(x, y, r)
	for _, o in ipairs(self.obstacles) do
		local reach = r + o.radius
		if math.abs(x - o.x) < reach and math.abs(y - o.y) < reach then
			return true
		end
	end
	return false
end

function Collider:wall_blocked(x, y, r)
	return self.walls:blocked(x, y, r)
end

-- Whether a mover of half size r centered at x, y overlaps an obstacle or a
-- wall.
function Collider:blocked(x, y, r)
	return self:obstacle_blocked(x, y, r) or self:wall_blocked(x, y, r)
end

-- Moves along one axis and stops flush against obstacles ahead. One the
-- mover already overlaps doesn't count, so it can walk out of it.
-- pos: current coordinate on this axis; target: where it wants to go;
-- other: coordinate on the other axis; along_x: which axis is moving.
function Collider:sweep(pos, target, other, r, along_x)
	for _, o in ipairs(self.obstacles) do
		local along, across = o.x, o.y
		if not along_x then
			along, across = across, along
		end
		local reach = r + o.radius
		if math.abs(other - across) < reach then
			if target > pos and pos <= along - reach then
				target = math.max(pos, math.min(target, along - reach - EPS))
			elseif target < pos and pos >= along + reach then
				target = math.min(pos, math.max(target, along + reach + EPS))
			end
		end
	end
	return target
end

-- Returns the new position after moving a mover of half size r at pos by
-- delta (vector3), sliding along obstacles and walls. Z is kept.
function Collider:move(pos, delta, r)
	-- Long moves (a frame hitch) go in short steps: the center must stay
	-- outside the walls for them to push it back.
	local steps = math.max(1, math.ceil(math.max(math.abs(delta.x), math.abs(delta.y)) / (r * 0.6)))
	local dx, dy = delta.x / steps, delta.y / steps
	local x, y = pos.x, pos.y
	for _ = 1, steps do
		local x0, y0 = x, y
		x = self:sweep(x, x + dx, y, r, true)
		y = self:sweep(y, y + dy, x, r, false)
		-- A mover already in a wall may walk out of it.
		if self:wall_blocked(x, y, r) and not self:wall_blocked(x0, y0, r) then
			local px, py = self.walls:push_out(x, y, r)
			if px and not self:obstacle_blocked(px, py, r) then
				x, y = px, py
			else
				x, y = x0, y0
			end
		end
	end
	return vmath.vector3(x, y, pos.z)
end

return M
