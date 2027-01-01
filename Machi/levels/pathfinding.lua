-- A* pathfinding, using the same blocking rules as levels/collision.lua.
--
-- Paths move in 8 directions between the centers of 1 m cells (only a search
-- grid: walls and obstacles don't follow it), and are then straightened
-- wherever a mover of the given radius can walk a direct line. The level
-- must have bounds (levels/walls.lua).

local M = {}

local SQRT2 = math.sqrt(2)
-- Side of a cell (m).
local CELL = 1
-- Spacing of the points nearest_walkable tries (m).
local SNAP_STEP = 0.25
local NEIGHBORS = {
	{ 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 },
	{ 1, 1, SQRT2 }, { 1, -1, SQRT2 }, { -1, 1, SQRT2 }, { -1, -1, SQRT2 },
}

-- Octile distance: exact cost between cells on an empty 8-direction grid.
local function heuristic(ax, ay, bx, by)
	local dx, dy = math.abs(ax - bx), math.abs(ay - by)
	return (dx + dy) + (SQRT2 - 2) * math.min(dx, dy)
end

-- Binary min-heap of node keys ordered by f score.
local function heap_push(heap, f, key)
	local n = #heap + 1
	heap[n] = key
	while n > 1 do
		local parent = math.floor(n / 2)
		if f[heap[parent]] <= f[heap[n]] then
			break
		end
		heap[parent], heap[n] = heap[n], heap[parent]
		n = parent
	end
end

local function heap_pop(heap, f)
	local top = heap[1]
	local last = table.remove(heap)
	if #heap > 0 then
		heap[1] = last
		local n = 1
		while true do
			local l, r, smallest = 2 * n, 2 * n + 1, n
			if heap[l] and f[heap[l]] < f[heap[smallest]] then smallest = l end
			if heap[r] and f[heap[r]] < f[heap[smallest]] then smallest = r end
			if smallest == n then break end
			heap[smallest], heap[n] = heap[n], heap[smallest]
			n = smallest
		end
	end
	return top
end

local function cell_center(cx, cy)
	return (cx + 0.5) * CELL, (cy + 0.5) * CELL
end

local function cell_at(x, y)
	return math.floor(x / CELL), math.floor(y / CELL)
end

-- Whether a square of half size r can move in a straight line from a to b.
local function clear_line(collider, ax, ay, bx, by, r)
	local dist = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
	local steps = math.max(1, math.ceil(dist / (CELL * 0.1)))
	for i = 0, steps do
		local t = i / steps
		if collider:blocked(ax + (bx - ax) * t, ay + (by - ay) * t, r) then
			return false
		end
	end
	return true
end

-- A* over cell centers. Returns the list of centers ({x, y}) to pass through
-- between the two positions, or nil if there's no way.
--
-- A cell is usable if the mover fits at its center. Obstacles aren't aligned
-- to cells, so a mover may stand where its own cell's center isn't usable;
-- the ends therefore connect to any nearby center in a clear straight line.
-- Steps between neighboring usable centers are always clear of obstacles as
-- long as mover and obstacle radii add up to at least half a cell. A wall's
-- corner can reach between two centers, so steps near walls are checked.
local function search(collider, from, to, r)
	local function key(cx, cy)
		return (cy + 5000) * 10000 + cx + 5000
	end
	local free_memo = {}
	local function free(cx, cy)
		local k = key(cx, cy)
		if free_memo[k] == nil then
			local x, y = cell_center(cx, cy)
			free_memo[k] = not collider:blocked(x, y, r)
		end
		return free_memo[k]
	end
	local function step_clear(cx, cy, nx, ny)
		local ax, ay = cell_center(cx, cy)
		local bx, by = cell_center(nx, ny)
		return not collider:wall_blocked((ax + bx) / 2, (ay + by) / 2, r + CELL)
			or clear_line(collider, ax, ay, bx, by, r)
	end
	-- Distance in cells, as the mover walks.
	local function distance(ax, ay, bx, by)
		return heuristic(ax / CELL, ay / CELL, bx / CELL, by / CELL)
	end
	-- Calls fn(cx, cy, cost) for the cells an end position connects to.
	local function each_link(p, fn)
		local pcx, pcy = cell_at(p.x, p.y)
		for cy = pcy - 1, pcy + 1 do
			for cx = pcx - 1, pcx + 1 do
				if free(cx, cy) then
					local x, y = cell_center(cx, cy)
					if clear_line(collider, p.x, p.y, x, y, r) then
						fn(cx, cy, distance(p.x, p.y, x, y))
					end
				end
			end
		end
	end

	local GOAL = 0 -- never a cell's key
	local g, f, came_from, pos, closed, open = {}, {}, {}, {}, {}, {}
	local function relax(k, cost, estimate, previous)
		if not closed[k] and (g[k] == nil or cost < g[k]) then
			g[k], f[k], came_from[k] = cost, cost + estimate, previous
			heap_push(open, f, k)
		end
	end
	local function relax_cell(cx, cy, cost, previous)
		local k = key(cx, cy)
		pos[k] = pos[k] or { cx, cy }
		local x, y = cell_center(cx, cy)
		relax(k, cost, distance(x, y, to.x, to.y), previous)
	end

	local goal_links = {}
	each_link(to, function(cx, cy, cost)
		goal_links[key(cx, cy)] = cost
	end)
	if next(goal_links) == nil then
		return nil
	end
	each_link(from, function(cx, cy, cost)
		relax_cell(cx, cy, cost, nil)
	end)

	while #open > 0 do
		local current = heap_pop(open, f)
		if current == GOAL then
			local centers = {}
			current = came_from[GOAL]
			while current do
				table.insert(centers, 1, { cell_center(pos[current][1], pos[current][2]) })
				current = came_from[current]
			end
			return centers
		end
		if not closed[current] then
			closed[current] = true
			if goal_links[current] then
				relax(GOAL, g[current] + goal_links[current], 0, current)
			end
			local cx, cy = pos[current][1], pos[current][2]
			for _, nb in ipairs(NEIGHBORS) do
				local nx, ny = cx + nb[1], cy + nb[2]
				local diagonal = nb[1] ~= 0 and nb[2] ~= 0
				-- Diagonal steps need both side cells free, so the mover's
				-- footprint never clips a corner.
				if free(nx, ny) and not (diagonal and not (free(nx, cy) and free(cx, ny)))
					and step_clear(cx, cy, nx, ny) then
					relax_cell(nx, ny, g[current] + nb[3], current)
				end
			end
		end
	end
	return nil
end

-- A point near `pos` where a square mover of half size r fits, within
-- max_dist; `pos` itself if it already fits; nil if none. Points are scored
-- by distance to `pos` plus `weight` times distance to `prefer` (if given),
-- so clicking the middle of a pond picks the shore on the near side rather
-- than one a few cm closer across the water.
function M.nearest_walkable(collider, pos, r, max_dist, prefer, weight)
	if not collider:blocked(pos.x, pos.y, r) then
		return pos
	end
	weight = weight or 0.3
	local best, best_score
	local function consider(x, y)
		local d = math.sqrt((x - pos.x) ^ 2 + (y - pos.y) ^ 2)
		if d <= max_dist and not collider:blocked(x, y, r) then
			local score = d
			if prefer then
				score = d + weight * math.sqrt((x - prefer.x) ^ 2 + (y - prefer.y) ^ 2)
			end
			if not best_score or score < best_score then
				best, best_score = vmath.vector3(x, y, pos.z), score
			end
		end
	end
	-- Right beside an obstacle the point is in.
	for _, o in ipairs(collider.obstacles) do
		local reach = r + o.radius + 1e-3
		consider(o.x - reach, pos.y)
		consider(o.x + reach, pos.y)
		consider(pos.x, o.y - reach)
		consider(pos.x, o.y + reach)
	end
	-- Right beside a wall, if the point isn't inside it.
	local x, y = collider.walls:push_out(pos.x, pos.y, r)
	if x then
		consider(x, y)
	end
	for dy = -max_dist, max_dist, SNAP_STEP do
		for dx = -max_dist, max_dist, SNAP_STEP do
			consider(pos.x + dx, pos.y + dy)
		end
	end
	return best
end

-- Finds a path for a square mover of half size r from world position
-- `from` to `to` (vector3s). Returns a list of world waypoints (vector3,
-- z = from.z) ending exactly at `to`, not including `from`, or nil and a
-- reason if there's no path.
function M.find_path(collider, from, to, r)
	if collider:blocked(to.x, to.y, r) then
		return nil, "destination is blocked"
	end
	if clear_line(collider, from.x, from.y, to.x, to.y, r) then
		return { vmath.vector3(to.x, to.y, from.z) }
	end
	local points = search(collider, from, to, r)
	if not points then
		return nil, "no path"
	end
	table.insert(points, 1, { from.x, from.y })
	points[#points + 1] = { to.x, to.y }

	-- Straighten: from each kept point, jump to the farthest point that can
	-- be reached in a clear straight line.
	local path = {}
	local i = 1
	while i < #points do
		local j = #points
		while j > i + 1 and not clear_line(collider, points[i][1], points[i][2], points[j][1], points[j][2], r) do
			j = j - 1
		end
		path[#path + 1] = vmath.vector3(points[j][1], points[j][2], from.z)
		i = j
	end
	return path
end

return M
