-- The test level's ground and blocks, on an irregular grid
-- (levels/blocks/town.lua), and its props.
--
-- Each grid point takes the kind of ground (levels/blocks/terrain.lua) of the
-- last shape over it: a line { x1, y1, x2, y2, ... }, which follows the grid (a
-- road reaches one cell to each side of it, so keep blocks two cells away); or a box { x1, y1, x2, y2 }. The grid also bends a little
-- to make the lines straighter.
--
-- Each block is { x, y, floors } and goes to the grid point nearest to x, y,
-- about one cell from the next. Neighbors join into one building.
--
-- Each prop is { kind, x, y, angle } and stands exactly there, whatever the
-- grid. Kinds are in levels/props/props.lua; the angle is in degrees,
-- counterclockwise from above. At 0, cars and buildings face -Y and
-- streetlights reach toward -X.

return {
	-- `cell` is the width of a block, and half that of a road (m). Changing any of these
	-- moves the grid's points, so everything may shift a little. `tidy`: more
	-- gives calmer lines, less gives more bends.
	grid = { seed = 21, rings = 6, cell = 3.6, tidy = 3 },
	ground = {
		{ "grass" }, -- everywhere
		{ "dirt", box = { 11, 2, 18, 5 } },
		{ "water", box = { -10.5, 6, -4, 12 } },
		{ "road", line = { -45, -3.5, 45, -3.5 } },
		{ "road", line = { 4.5, -40.5, 4.5, 40.5 } },
	},
	-- Height of one floor (m).
	floor_height = 2,
	blocks = {
		-- North, behind the pond.
		{ -9, 17.1, 1 }, { -5.6, 17.3, 2 },
		-- West.
		{ -15.9, 7.1, 1 }, { -14.8, 4.2, 1 },
		-- Southwest: two huts touching at a corner, and one on its own.
		{ -13.1, -11.7, 1 }, { -9.1, -11.7, 1 }, { -6.1, -18.3, 1 },
		-- Farther out, in rows along the grid's curves: north, northwest, west,
		-- southwest, southeast and east.
		{ 12.6, 28.7, 2 }, { 14.5, 25.8, 3 }, { 17.8, 27.1, 1 },
		{ -23.4, 20.8, 1 }, { -26.2, 23.6, 2 }, { -28.4, 26.6, 1 },
		{ -32.4, 7.2, 1 }, { -32.2, 10.7, 2 },
		{ -21.6, -19.3, 1 }, { -19.6, -22, 2 }, { -17.5, -25, 1 },
		{ 14.6, -19.8, 1 }, { 17.8, -20.6, 2 }, { 21, -21.3, 1 },
		{ 30.4, 7.2, 2 }, { 34.1, 7, 1 },
	},
	props = {
		-- Buildings, where the camera sees their fronts and they don't hide the
		-- roads: north of the road along X, and east of the one along Y.
		{ "building_H", -23.8, 5, 0 }, { "building_E", 22.6, 5, 0 },
		{ "building_G", 13, 18, -90 }, { "building_A", 13, 35, -90 },
		{ "building_F", 13, -29, -90 },
		-- At the crossing: northeast, and southeast. The second is low and set
		-- back, because it's in front of the road along X.
		{ "building_D", 13, 8.5, -90 }, { "building_B", 13, -14, -90 },
		-- In the right-hand lanes, waiting at the crosswalks.
		{ "car_sedan", -7.2, -4.6, 90 }, { "car_taxi", 3.4, 8.6, 0 },
		-- Beside the roads.
		{ "streetlight", 8.6, 5.2, 0 }, { "streetlight", 0.4, -9.5, 180 },
		{ "firehydrant", 0.2, 4.5, 0 },
		-- By the pond.
		{ "bench", -3.2, 9.5, 90 },
		-- Trees hide what's behind them (toward +X +Y): keep characters clear.
		{ "tree_A", -2.5, 13, 0 }, { "tree_A", -4, -14, 130 },
		-- Against the side of the building in the northeast.
		{ "dumpster", 12, 3.95, 0 },
	},
}
