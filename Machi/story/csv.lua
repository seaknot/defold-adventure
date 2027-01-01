-- Reads CSV as spreadsheets export it. Plain Lua.

local M = {}

-- Returns a list of rows, each a list of cells (strings). Row numbers match
-- the spreadsheet's: empty rows are kept, and a quoted cell may hold commas,
-- "" for a quote, and line breaks.
function M.parse(data)
	if data:sub(1, 3) == "\239\187\191" then
		data = data:sub(4) -- UTF-8 byte order mark
	end
	data = data:gsub("\r\n?", "\n")
	local rows, row = {}, {}
	local i, n = 1, #data
	while i <= n do
		local cell
		if data:sub(i, i) == '"' then
			local parts = {}
			i = i + 1
			while true do
				local q = data:find('"', i, true)
				if not q then -- never closed: take the rest
					parts[#parts + 1] = data:sub(i)
					i = n + 1
					break
				end
				parts[#parts + 1] = data:sub(i, q - 1)
				i = q + 1
				if data:sub(i, i) ~= '"' then
					break
				end
				parts[#parts + 1] = '"'
				i = i + 1
			end
			cell = table.concat(parts)
		else
			cell = ""
		end
		-- Up to the next separator (after a quoted cell, normally nothing).
		local e = data:find("[,\n]", i) or n + 1
		row[#row + 1] = cell .. data:sub(i, e - 1)
		i = e + 1
		if data:sub(e, e) ~= "," then
			rows[#rows + 1] = row
			row = {}
		elseif i > n then
			row[#row + 1] = "" -- the file ends with a comma
		end
	end
	if #row > 0 then
		rows[#rows + 1] = row
	end
	return rows
end

return M
