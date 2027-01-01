-- Turns story/dialogs.csv into dialogs for dialog/runner.lua.
--
-- Columns, found by name, so their order doesn't matter: mark, label,
-- character, when, set, goto, color, text. Columns named text_<language> (text_ja)
-- hold translations; others are ignored.
--
--   mark    label  character  when  set  goto     text
--   dialog  id     name                                         starts a dialog; `color` (x), like
--                                                               #f2d64b, is for that character's lines
--   param   name                                  first value   true, false, a number or a text
--   start                     (x)        label                  the first whose `when` is true
--                                                               is where a talk begins
--   beat    label                   (x)                         starts a beat
--   (none)         (speaker)  (x)   (x)           line          one line in the dialog box
--   choice                    (x)   (x)  (label)  what to say   an option; without a label it
--                                                               ends the dialog
--   goto                      (x)   (x)  label                  jumps to another beat
--   note                                                        ignored, like empty rows
--
-- (x) is optional. `when` and `set` are described in story/expression.lua.
-- Everything after a `dialog` row belongs to it. Without `start` rows, a
-- talk begins at the first beat. A beat that runs out of rows ends the
-- dialog. Choices come after a beat's lines; only `goto` can follow them,
-- for when no choice is offered.
--
-- A parameter `met` in the dialog `shop_keeper` is really named
-- `shop_keeper.met`; other dialogs use that full name.

local csv = require "story.csv"
local expression = require "story.expression"
local runner = require "dialog.runner"

local M = {}

-- Which columns each mark uses: true is required, "optional" may be empty.
-- Anything in another column is reported, since it would be ignored.
local MARKS = {
	dialog = { label = true, character = true, color = "optional" },
	param = { label = true, text = true },
	start = { when = "optional", ["goto"] = true },
	beat = { label = true, set = "optional" },
	[""] = { character = "optional", text = true, when = "optional", set = "optional" },
	choice = { text = true, when = "optional", set = "optional", ["goto"] = "optional" },
	["goto"] = { when = "optional", set = "optional", ["goto"] = true },
}
local COLUMNS = { "mark", "label", "character", "when", "set", "goto", "color", "text" }

local function trim(s)
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function parse_value(text)
	if text == "true" or text == "false" then
		return text == "true"
	end
	return tonumber(text) or text
end

local function full_name(dialog, name)
	return name:find(".", 1, true) and name or dialog.id .. "." .. name
end

-- The rows as tables by column name, with `n`, the row number, and `texts`,
-- the text by language. Returns nil if the header isn't right.
local function read_rows(data, problem)
	local rows = csv.parse(data)
	local index = {}
	for i, name in ipairs(rows[1] or {}) do
		index[trim(name)] = i
	end
	for _, name in ipairs(COLUMNS) do
		if not index[name] and name ~= "color" then -- older sheets have no colors
			problem(1, "missing column: " .. name)
			return nil
		end
	end
	local result = {}
	for n = 2, #rows do
		local row = { n = n, texts = {}, color = "" }
		for name, i in pairs(index) do
			local cell = trim(rows[n][i] or "")
			row[name] = cell
			local language = name == "text" and "en" or name:match("^text_(%w+)$")
			if language and cell ~= "" then
				row.texts[language] = cell
			end
		end
		result[#result + 1] = row
	end
	return result
end

-- Compiles the sheet, defining its parameters in `store`. Returns the
-- dialogs by id and a list of problems ("row 12: ..."), empty if it's fine.
-- Parts with problems are left out or never happen, so the rest still works.
function M.compile(data, store)
	local dialogs, problems = {}, {}
	local function problem(n, ...)
		problems[#problems + 1] = "row " .. n .. ": " .. string.format(...)
	end
	local rows = read_rows(data, problem)
	if not rows then
		return dialogs, problems
	end

	-- First the structure and parameters: conditions and jumps may refer to
	-- things further down.
	local dialog, beat
	local order = {}
	local colors = {} -- by character
	local used = {} -- { row, item, dialog } to finish in the second pass
	local function add_item(row, list, kind)
		local item = { kind = kind, speaker = row.character, texts = row.texts }
		list[#list + 1] = item
		used[#used + 1] = { row = row, item = item, dialog = dialog }
	end

	for _, row in ipairs(rows) do
		local mark, n = row.mark, row.n
		local columns = MARKS[mark]
		local empty = true
		for _, name in ipairs(COLUMNS) do
			empty = empty and row[name] == ""
		end
		local valid = true
		if columns and not empty then
			for i = 2, #COLUMNS do
				local name = COLUMNS[i]
				if columns[name] == true and row[name] == "" then
					problem(n, "%s needs something in the %s column", mark == "" and "a line" or mark, name)
					valid = false
				elseif not columns[name] and row[name] ~= "" then
					problem(n, "%s doesn't use the %s column", mark == "" and "a line" or mark, name)
				end
			end
		end
		if empty or mark == "note" or not valid then
			-- nothing to do
		elseif not columns then
			problem(n, "unknown mark: %s", mark)
		elseif mark == "dialog" then
			dialog = { id = row.label, name = row.character, start = {}, beats = {} }
			beat = nil
			if row.color:match("^#%x%x%x%x%x%x$") then
				colors[dialog.name] = row.color
			elseif row.color ~= "" then
				problem(n, "a color looks like #f2d64b, not %s", row.color)
			end
			if dialogs[dialog.id] then
				problem(n, "there's already a dialog called %s", dialog.id)
			else
				dialogs[dialog.id] = dialog
				order[#order + 1] = { row = row, dialog = dialog }
			end
		elseif not dialog then
			problem(n, "%s before the first dialog", mark == "" and "a line" or mark)
		elseif mark == "param" then
			local name = full_name(dialog, row.label)
			if not name:match("^[%a_][%w_]*%.[%a_][%w_%.]*$") then
				problem(n, "a parameter name can only have letters, numbers and _: %s", row.label)
			elseif store:has(name) then
				problem(n, "there's already a parameter called %s", name)
			else
				store:define(name, parse_value(row.text))
			end
		elseif mark == "start" then
			add_item(row, dialog.start, "start")
		elseif mark == "beat" then
			beat = { label = row.label, steps = {} }
			used[#used + 1] = { row = row, item = beat, dialog = dialog }
			if dialog.beats[beat.label] then
				problem(n, "there's already a beat called %s", beat.label)
			else
				dialog.beats[beat.label] = beat
				dialog.first = dialog.first or beat.label
			end
		elseif not beat then
			problem(n, "%s before the first beat", mark == "" and "a line" or mark)
		else
			local last = beat.steps[#beat.steps]
			if last and last.kind == "choice" and mark == "" then
				problem(n, "a line can't come after choices; put it in another beat")
			elseif last and last.kind == "goto" and mark == "choice" then
				problem(n, "a choice can't come after goto")
			elseif beat.closed then
				problem(n, "never reached: the goto above always jumps")
			end
			if mark == "goto" and row.when == "" then
				beat.closed = true
			end
			if mark == "choice" then
				beat.choice_count = (beat.choice_count or 0) + 1
				if beat.choice_count > runner.MAX_CHOICES then
					problem(n, "more than %d choices", runner.MAX_CHOICES)
				end
			end
			add_item(row, beat.steps, mark == "" and "line" or mark)
		end
	end

	-- Then the conditions, changes and jumps.
	for _, u in ipairs(used) do
		local row, item, owner = u.row, u.item, u.dialog
		local function lookup(name)
			name = full_name(owner, name)
			return store:has(name) and store:param(name) or nil
		end
		local function compile(column, compiler, fallback)
			if row[column] == "" or not MARKS[row.mark][column] then
				return nil
			end
			local ok, result = pcall(compiler, row[column], lookup)
			if ok then
				return result
			end
			problem(row.n, "%s: %s", column, result)
			return fallback
		end
		item.color = item.kind == "line" and colors[item.speaker] or nil
		item.when = compile("when", expression.condition, { value = false })
		item.set = compile("set", expression.assignments, nil)
		if MARKS[row.mark]["goto"] and row["goto"] ~= "" then
			if owner.beats[row["goto"]] then
				item.target = row["goto"]
			else
				problem(row.n, "goto: there's no beat called %s in %s", row["goto"], owner.id)
			end
		end
	end

	for _, o in ipairs(order) do
		local d = o.dialog
		if not d.first then
			problem(o.row.n, "%s has no beats", d.id)
		end
		local always = #d.start == 0
		for _, s in ipairs(d.start) do
			always = always or s.when == nil
		end
		if not always then
			problem(o.row.n, "%s needs a last start row without `when`", d.id)
		end
	end
	return dialogs, problems
end

return M
