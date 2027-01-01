-- Irregular quad grid, after Oskar Stalberg (Townscaper).
--
-- A hexagon of triangles; random pairs of neighbors merge into quads; some
-- are paired anew, so that more points have four quads around them; every
-- quad and leftover triangle is split into smaller quads; then the points
-- are relaxed until the quads are close to squares. The edge moves too, so the
-- grid doesn't stay a hexagon. The same options always give the same grid, on
-- every platform.

local M = {}

-- Average side of a quad for triangles with sides of 1, once relaxed.
local QUAD_SIDE = 0.46
-- Tidying: how readily a change for the worse is accepted, at the start and
-- at the end, and what a leftover triangle costs. A point costs the square of
-- how many faces it has too many or too few.
local TIDY_START, TIDY_END = 2, 0.15
local TRIANGLE_COST = 1

-- Park-Miller generator: math.random differs between platforms.
local function new_random(seed)
	local state = seed % 2147483646 + 1
	return function(n)
		state = state * 48271 % 2147483647
		return state % n + 1
	end
end

-- Triangles of a hexagon, as counterclockwise lists of 3 point indices. Its -X
-- corner is cut off: regular rows (in_rows) can't fill it, and it would become a
-- spike at the end of a road along X.
local function hexagon(rings, side)
	local points, triangles, index = {}, {}, {}
	local function inside(q, r)
		return math.max(math.abs(q), math.abs(r), math.abs(q + r)) <= rings and not (q == -rings and r == 0)
	end
	for r = -rings, rings do
		index[r] = {}
		for q = -rings, rings do
			if inside(q, r) then
				points[#points + 1] = { x = side * (q + r / 2), y = side * r * math.sqrt(3) / 2 }
				index[r][q] = #points
			end
		end
	end
	for r = -rings, rings do
		for q = -rings, rings do
			if inside(q, r) and inside(q + 1, r) then
				if inside(q, r + 1) then
					triangles[#triangles + 1] = { index[r][q], index[r][q + 1], index[r + 1][q] }
				end
				if inside(q + 1, r - 1) then
					triangles[#triangles + 1] = { index[r][q], index[r - 1][q + 1], index[r][q + 1] }
				end
			end
		end
	end
	return points, triangles
end

local function edge_key(a, b)
	return math.min(a, b) .. "," .. math.max(a, b)
end

-- Whether merging the triangles on both sides of edge a-b gives rows of quads
-- that lean right and left in turn. Such rows relax into a square grid.
local function in_rows(points, a, b, row_height)
	local low, high = points[a], points[b]
	if low.y > high.y then
		low, high = high, low
	end
	if high.y - low.y < row_height / 2 then
		return false -- along the rows
	end
	local row = math.floor(low.y / row_height + 0.5)
	return (high.x > low.x) == (row % 2 == 0)
end

-- Improves a random merge (see merge): pairs triangles anew where that brings
-- points closer to four faces, or two on the rim. Each point with another
-- number bends the lines around it, so fewer of them give smoother lines. Early
-- changes may also make things worse, or it would soon be stuck.
-- edges: { triangle, side, triangle, side } between free triangles;
-- mate: each triangle's edge if it's merged; steps: how many changes to try.
local function tidy(points, triangles, edges, mate, random, steps)
	local faces, target, around, uses = {}, {}, {}, {}
	for p = 1, #points do
		faces[p], target[p], around[p] = 0, 4, {}
	end
	for _, tri in ipairs(triangles) do
		for i = 1, 3 do
			local k = edge_key(tri[i], tri[i % 3 + 1])
			uses[k] = (uses[k] or 0) + 1
			faces[tri[i]] = faces[tri[i]] + 1
		end
	end
	for t, tri in ipairs(triangles) do
		for i = 1, 3 do
			local a, b = tri[i], tri[i % 3 + 1]
			if uses[edge_key(a, b)] == 1 then
				target[a], target[b] = 2, 2
			end
			if mate[t] and mate[t][1] == t and mate[t][2] == i then
				faces[a], faces[b] = faces[a] - 1, faces[b] - 1
			end
		end
	end
	local function ends(e)
		local tri = triangles[e[1]]
		return tri[e[2]], tri[e[2] % 3 + 1]
	end
	for _, e in ipairs(edges) do
		local a, b = ends(e)
		table.insert(around[a], e)
		table.insert(around[b], e)
	end
	-- Adds a face on both ends of each edge (or removes one) and returns how
	-- much the cost changes.
	local function count(list, change)
		local cost = 0
		for _, e in ipairs(list) do
			local a, b = ends(e)
			for _, p in ipairs({ a, b }) do
				local off = faces[p] - target[p]
				cost = cost + (off + change) ^ 2 - off ^ 2
				faces[p] = faces[p] + change
			end
		end
		return cost
	end
	-- Splits and merges the triangles at the given edges, if that's accepted.
	local function try(split, merged, heat)
		local cost = count(split, 1) + count(merged, -1) + 2 * TRIANGLE_COST * (#split - #merged)
		-- Close to exp(-cost / heat), but exactly the same on every platform.
		local chance = math.max(0, 1 - cost / (4 * heat))
		if cost > 0 and random(1000000) / 1000000 > chance * chance * chance * chance then
			count(merged, 1)
			count(split, -1)
			return
		end
		for _, e in ipairs(split) do
			mate[e[1]], mate[e[3]] = nil, nil
		end
		for _, e in ipairs(merged) do
			mate[e[1]], mate[e[3]] = e, e
		end
	end
	for step = 1, #edges > 0 and steps or 0 do
		local heat = TIDY_START + (TIDY_END - TIDY_START) * step / steps
		local e = edges[random(#edges)]
		local m1, m2 = mate[e[1]], mate[e[3]]
		if m1 == e then
			if step % 8 == 0 then
				try({ e }, {}, heat)
			end
		elseif not (m1 and m2) then
			try({ m1 or m2 }, { e }, heat)
		end
		-- Six triangles around a point that make three quads can make them the
		-- other way too.
		local ring = around[random(#points)]
		if step % 2 == 0 and #ring == 6 then
			local on, off = {}, {}
			for _, side in ipairs(ring) do
				table.insert(mate[side[1]] == side and on or off, side)
			end
			if #on == 3 then
				try(on, off, heat)
			end
		end
	end
end

-- Merges neighbors until no two leftover triangles share an edge: in rows
-- where regular(x, y) is true, at random elsewhere. Then tidies the random
-- part, with `steps` tries per triangle.
local function merge(points, triangles, random, row_height, regular, steps)
	local by_edge, edges = {}, {}
	for t, tri in ipairs(triangles) do
		for i = 1, 3 do
			local k = edge_key(tri[i], tri[i % 3 + 1])
			if by_edge[k] then
				edges[#edges + 1] = { by_edge[k].t, by_edge[k].i, t, i }
			else
				by_edge[k] = { t = t, i = i }
			end
		end
	end
	for i = #edges, 2, -1 do
		local j = random(i)
		edges[i], edges[j] = edges[j], edges[i]
	end
	local rows, rest = {}, {}
	for _, e in ipairs(edges) do
		local a, b = triangles[e[1]][e[2]], triangles[e[1]][e[2] % 3 + 1]
		local x, y = (points[a].x + points[b].x) / 2, (points[a].y + points[b].y) / 2
		local list = regular(x, y) and in_rows(points, a, b, row_height) and rows or rest
		list[#list + 1] = e
	end
	local mate, fixed, free = {}, {}, {}
	for _, e in ipairs(rows) do
		if not mate[e[1]] and not mate[e[3]] then
			mate[e[1]], mate[e[3]] = e, e
			fixed[e[1]], fixed[e[3]] = true, true
		end
	end
	for _, e in ipairs(edges) do
		if not fixed[e[1]] and not fixed[e[3]] then
			free[#free + 1] = e
			if not mate[e[1]] and not mate[e[3]] then
				mate[e[1]], mate[e[3]] = e, e
			end
		end
	end
	tidy(points, triangles, free, mate, random, steps * #triangles)

	local faces = {}
	for t, tri in ipairs(triangles) do
		local e = mate[t]
		if not e then
			faces[#faces + 1] = tri
		elseif e[1] == t then
			local i1, i2, other = e[2], e[4], triangles[e[3]]
			-- The shared edge runs tri[i1] -> tri[i1 + 1]; the other's far point
			-- goes between.
			faces[#faces + 1] = { tri[i1], other[(i2 + 1) % 3 + 1], tri[i1 % 3 + 1], tri[(i1 + 1) % 3 + 1] }
		end
	end
	return faces
end

-- Splits each face into one quad per corner.
local function subdivide(points, faces)
	local quads, middles, uses = {}, {}, {}
	local function middle(a, b)
		local k = edge_key(a, b)
		if not middles[k] then
			points[#points + 1] = { x = (points[a].x + points[b].x) / 2, y = (points[a].y + points[b].y) / 2 }
			middles[k] = #points
		end
		local m = middles[k]
		uses[m] = uses[m] or { 0, a, b }
		uses[m][1] = uses[m][1] + 1
		return m
	end
	for _, face in ipairs(faces) do
		local n, x, y = #face, 0, 0
		for _, p in ipairs(face) do
			x, y = x + points[p].x / n, y + points[p].y / n
		end
		points[#points + 1] = { x = x, y = y }
		local center = #points
		for i = 1, n do
			local before, after = face[(i - 2) % n + 1], face[i % n + 1]
			quads[#quads + 1] = { face[i], middle(face[i], after), center, middle(before, face[i]) }
		end
	end
	-- Each face uses its edges twice, so an edge used only twice has a face on
	-- one side: it's on the rim.
	for m, use in pairs(uses) do
		if use[1] == 2 then
			points[m].rim, points[use[2]].rim, points[use[3]].rim = true, true, true
		end
	end
	return quads
end

-- Ways to relax the grid.
local RELAX = {}

-- Moves each point toward the average of its neighbors. Points on the rim stay,
-- or the grid would shrink to nothing.
function RELAX.average(points, quads, iterations)
	for _ = 1, iterations do
		local sums = {}
		for i = 1, #points do
			sums[i] = { 0, 0, 0 }
		end
		-- Each side away from the rim is in two quads, so it counts twice for
		-- both its ends, which doesn't change the average.
		for _, q in ipairs(quads) do
			for i = 1, 4 do
				local a, b = q[i], q[i % 4 + 1]
				local pa, pb, sa, sb = points[a], points[b], sums[a], sums[b]
				sa[1], sa[2], sa[3] = sa[1] + pb.x, sa[2] + pb.y, sa[3] + 1
				sb[1], sb[2], sb[3] = sb[1] + pa.x, sb[2] + pa.y, sb[3] + 1
			end
		end
		for i, p in ipairs(points) do
			if not p.rim then
				p.x = p.x + 0.5 * (sums[i][1] / sums[i][3] - p.x)
				p.y = p.y + 0.5 * (sums[i][2] / sums[i][3] - p.y)
			end
		end
	end
end

-- Pulls each quad's corners toward the square that fits it best, with sides
-- of `cell`. The rim moves too, so the quads along it aren't squashed.
function RELAX.square(points, quads, iterations, cell)
	for _ = 1, iterations do
		local moves = {}
		for i = 1, #points do
			moves[i] = { 0, 0, 0 }
		end
		for _, q in ipairs(quads) do
			local cx, cy = 0, 0
			for i = 1, 4 do
				cx, cy = cx + points[q[i]].x / 4, cy + points[q[i]].y / 4
			end
			-- Average of the corners, each turned back onto the first one.
			local sx, sy = 0, 0
			for i = 1, 4 do
				local x, y = points[q[i]].x - cx, points[q[i]].y - cy
				for _ = 2, i do
					x, y = y, -x
				end
				sx, sy = sx + x / 4, sy + y / 4
			end
			-- From the middle to a corner of the square.
			local length = math.sqrt(sx * sx + sy * sy)
			local scale = length > 0 and cell * math.sqrt(0.5) / length or 1
			sx, sy = sx * scale, sy * scale
			for i = 1, 4 do
				local p, move = points[q[i]], moves[q[i]]
				move[1], move[2], move[3] = move[1] + cx + sx - p.x, move[2] + cy + sy - p.y, move[3] + 1
				sx, sy = -sy, sx
			end
		end
		for i, p in ipairs(points) do
			p.x, p.y = p.x + 0.5 * moves[i][1] / moves[i][3], p.y + 0.5 * moves[i][2] / moves[i][3]
		end
	end
end

-- The edge of a grid as a polygon, counterclockwise: usually not convex.
function M.outline(g)
	local after, start = {}, nil
	local twice = {}
	for _, q in ipairs(g.quads) do
		for i = 1, 4 do
			local k = edge_key(q[i], q[i % 4 + 1])
			twice[k] = twice[k] ~= nil
		end
	end
	for _, q in ipairs(g.quads) do
		for i = 1, 4 do
			local a, b = q[i], q[i % 4 + 1]
			if not twice[edge_key(a, b)] then
				after[a], start = b, start or a
			end
		end
	end
	local polygon, p = {}, start
	repeat
		polygon[#polygon + 1] = { x = g.points[p].x, y = g.points[p].y }
		p = after[p]
	until p == start
	return polygon
end

-- cell: the side the quads should get. method: "square" (the default) or
-- "average", see above.
function M.relax(points, quads, iterations, cell, method)
	RELAX[method or "square"](points, quads, iterations, cell)
end

-- options: seed; rings, triangles from the center to the rim (each is
-- about two cells); cell, the average side of a quad (m); iterations;
-- tidy, how much to smooth the lines: 0 not at all, 10 a lot (default 3);
-- relax, the method.
-- regular: optional function(x, y), true where the grid should be regular,
-- like a square grid along X and Y.
-- Returns { points = { { x, y, rim } }, quads = { { 4 point indices } } },
-- around 0, 0. Quads are counterclockwise.
function M.generate(options, regular)
	local side = options.cell / QUAD_SIDE
	local points, triangles = hexagon(options.rings, side)
	local faces = merge(points, triangles, new_random(options.seed), side * math.sqrt(3) / 2,
		regular or function() return false end, options.tidy or 3)
	local quads = subdivide(points, faces)
	M.relax(points, quads, options.iterations or 400, options.cell, options.relax)
	return { points = points, quads = quads }
end

return M
