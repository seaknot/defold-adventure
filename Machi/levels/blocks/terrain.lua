-- Kinds of ground, from the bottom up. Where kinds meet, the higher one is
-- drawn over the next, cut along the grid. `color` is for the placeholder
-- pieces, and `border` for a strip around the kind (a road's sidewalk), a
-- quarter of a cell wide. Kinds with `blocked` can't be walked on, and must come first.
-- Kinds with `tiles` are drawn with road tiles instead (roads.lua), one cell to
-- each side of their points.

return {
	{ name = "water", color = { 0.24, 0.5, 0.71 }, blocked = true },
	{ name = "grass", color = { 0.34, 0.56, 0.25 } },
	{ name = "dirt", color = { 0.54, 0.42, 0.29 } },
	{ name = "road", color = { 0.45, 0.48, 0.5 }, tiles = true },
}
