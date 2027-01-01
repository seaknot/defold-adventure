-- Roads made of KayKit's square tiles, cut into quarters
-- (tools/make_road_pieces.py) to fit the irregular grid.
--
-- A tile is centered on a grid point of the road, and each cell around the
-- point gets the quarter on that side, bent to the cell. So a road is two cells
-- wide, curbs included, and tiles sit on every other point along it.

local M = {}

-- How high the curbs are (m). Low, because characters walk through them.
local CURB = 0.06
-- The same in the pieces (cells).
local PIECE_CURB = 0.03

-- Tiles by which sides have a road, "1" or "0" from +X counterclockwise. Other
-- cases are turns of these.
local TILES = {
	["0101"] = "road_straight",
	["1001"] = "road_corner_curved",
	["1101"] = "road_tsplit",
	["1111"] = "road_junction",
}
-- Tiles that look the same turned by 180 degrees have only two pieces.
local QUARTERS = {
	road_straight = 2, road_straight_crossing = 2, road_junction = 2,
	road_corner_curved = 4, road_tsplit = 4,
}

local function piece_name(tile, quarter)
	return tile .. "_" .. quarter % QUARTERS[tile]
end

-- The cells around each point, counterclockwise:
-- { quad = index, turn = the point's place in the quad, next, prev = points }.
-- `next` and `prev` are the ends of the cell's sides at the point. On the
-- level's edge the list starts at the edge.
local function cells_around(g)
	local around = {}
	for i = 1, #g.points do
		around[i] = {}
	end
	for index, quad in ipairs(g.quads) do
		for i = 1, 4 do
			table.insert(around[quad[i]], {
				quad = index, turn = i - 1, next = quad[i % 4 + 1], prev = quad[(i - 2) % 4 + 1],
			})
		end
	end
	for i, cells in ipairs(around) do
		local by_next, is_prev, first = {}, {}, cells[1]
		for _, cell in ipairs(cells) do
			by_next[cell.next], is_prev[cell.prev] = cell, true
		end
		for _, cell in ipairs(cells) do
			if not is_prev[cell.next] then
				first = cell
			end
		end
		local sorted, cell = {}, first
		repeat
			sorted[#sorted + 1] = cell
			cell = by_next[cell.prev]
		until not cell or cell == first
		around[i] = sorted
	end
	return around
end

-- Tile and turn for a point with 4 sides, or nil for a road's end.
local function tile_for(cells, is_road)
	for turn = 0, 3 do
		local key = ""
		for side = 0, 3 do
			local cell = cells[(side - turn) % 4 + 1]
			key = key .. (is_road[cell.next] and "1" or "0")
		end
		if TILES[key] then
			return TILES[key], turn
		end
	end
	return nil
end

-- A quarter, and whether to fan it out, chosen by the cell's own two sides, for points on the level's edge,
-- with other than 4 sides, or at a road's end.
local function quarter_alone(cell, is_road)
	local next_road, prev_road = is_road[cell.next], is_road[cell.prev]
	if next_road and prev_road then
		return piece_name("road_junction", 0)
	elseif next_road then
		return piece_name("road_straight", 1)
	elseif prev_road then
		return piece_name("road_straight", 0)
	end
	-- The road goes around the point here: a straight piece, fanned out.
	return piece_name("road_straight", 0), true
end

-- is_road: whether each point is on a road, by index.
-- Returns the road piece of each cell that has one, by the quad's index:
-- { name, turn = how many corners to turn it by, fan }. With `fan`, the piece
-- covers only the triangle of its first corner and the two beside it: its side
-- from the first to the last corner shrinks to the first.
function M.lay(g, is_road)
	local around = cells_around(g)
	local neighbors, junctions, points = {}, {}, {}
	for p in ipairs(g.points) do
		if is_road[p] then
			local seen, list = {}, {}
			for _, cell in ipairs(around[p]) do
				for _, n in ipairs({ cell.next, cell.prev }) do
					if is_road[n] and not seen[n] then
						seen[n] = true
						list[#list + 1] = n
					end
				end
			end
			neighbors[p] = list
			points[#points + 1] = p
			if #list > 2 then
				junctions[#junctions + 1] = p
			end
		end
	end

	-- Steps along the road from the nearest junction. Tiles go on even ones.
	local steps, queue = {}, {}
	local function start(p)
		if not steps[p] then
			steps[p] = 0
			queue[#queue + 1] = p
		end
	end
	local head = 1
	local function spread()
		while queue[head] do
			local p = queue[head]
			head = head + 1
			for _, n in ipairs(neighbors[p]) do
				if not steps[n] then
					steps[n] = steps[p] + 1
					queue[#queue + 1] = n
				end
			end
		end
	end
	for _, p in ipairs(junctions) do
		start(p)
	end
	spread()
	-- Roads without a junction.
	for _, p in ipairs(points) do
		start(p)
		spread()
	end

	table.sort(points, function(a, b)
		local odd_a, odd_b = steps[a] % 2, steps[b] % 2
		if odd_a ~= odd_b then return odd_a < odd_b end
		if steps[a] ~= steps[b] then return steps[a] < steps[b] end
		return a < b
	end)
	local pieces = {}
	-- Points at odd steps only get cells that no tile reached: where more than
	-- 4 cells meet.
	for _, p in ipairs(points) do
		local cells = around[p]
		local tile, turn
		if #cells == 4 and not g.points[p].rim then
			tile, turn = tile_for(cells, is_road)
		end
		if tile == "road_straight" and steps[p] == 2 and #junctions > 0 then
			tile = "road_straight_crossing"
		end
		for i, cell in ipairs(cells) do
			if not pieces[cell.quad] then
				local name, fan
				if tile then
					name = piece_name(tile, (i - 1 + turn) % 4)
				else
					name, fan = quarter_alone(cell, is_road)
				end
				pieces[cell.quad] = { name = name, turn = cell.turn, fan = fan }
			end
		end
	end
	return pieces
end

-- The pieces' height scale for CURB.
M.HEIGHT = CURB / PIECE_CURB

return M
