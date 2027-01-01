-- What debug builds show on top of the game. The debug menu
-- (debug/debug_menu.gui_script) switches these; the code that draws each one
-- reads it here. To add one: a value, and a row in `items`.

local M = {
	-- The irregular grid's lines (levels/blocks/blocks.script).
	grid = true,
	-- The path the player is following (player/player.script).
	path = true,
	-- Whether the menu is open.
	menu = false,
}

-- The menu's rows, from the top.
M.items = {
	{ key = "grid", label = "Grid (G)" },
	{ key = "path", label = "Path" },
}

function M.toggle(key)
	M[key] = not M[key]
end

-- All values on one line, for the debug control port.
function M.describe()
	local parts = { "menu=" .. (M.menu and "open" or "closed") }
	for _, item in ipairs(M.items) do
		parts[#parts + 1] = item.key .. "=" .. (M[item.key] and "on" or "off")
	end
	return table.concat(parts, " ")
end

return M
