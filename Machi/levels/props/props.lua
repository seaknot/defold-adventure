-- Kinds of props (buildings, cars, trees, street furniture): how much ground each one
-- blocks, as half its width and depth (m) at zero rotation. Trees and
-- streetlights block only where the trunk or pole is.
--
-- Each kind has a game object <kind>.go here and a factory in props.go.

local M = {}

M.kinds = {
	bench = { 0.9, 0.34 },
	building_A = { 2.72, 2.9 },
	building_B = { 3.62, 2.9 },
	building_D = { 3.62, 2.9 },
	building_E = { 4.52, 2.9 },
	building_F = { 4.52, 2.9 },
	building_G = { 4.52, 2.9 },
	building_H = { 4.52, 2.9 },
	car_sedan = { 0.94, 2.12 },
	car_taxi = { 0.94, 2.12 },
	dumpster = { 1.27, 0.79 },
	firehydrant = { 0.3, 0.3 },
	streetlight = { 0.15, 0.15 },
	tree_A = { 0.24, 0.24 },
}

-- The ground a prop { kind, x, y, angle } blocks, as a polygon for
-- levels/walls.lua. The angle is in degrees, counterclockwise from above.
function M.footprint(prop)
	local half = assert(M.kinds[prop[1]], "unknown prop")
	local a = math.rad(prop[4] or 0)
	local c, s = math.cos(a), math.sin(a)
	local polygon = {}
	for i, corner in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
		local x, y = corner[1] * half[1], corner[2] * half[2]
		polygon[i] = { x = prop[2] + c * x - s * y, y = prop[3] + s * x + c * y }
	end
	return polygon
end

return M
