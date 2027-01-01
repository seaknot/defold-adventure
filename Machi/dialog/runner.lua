-- Steps through a dialog. Plain Lua: no drawing or input (see
-- dialog/dialog.gui_script for those).
--
-- Dialogs are written in story/dialogs.csv and compiled by story/sheet.lua,
-- which describes the format. A compiled dialog is:
--
--   { id, name, first = label, start = { item... }, beats = { [label] = { label, set, steps = { item... } } } }
--
-- An item is { kind, speaker, texts, color, when, set, target }: kind is "start",
-- "line", "choice" or "goto", `when` a playlogic state, `set` a function
-- that changes parameters, and `target` the label to jump to.

local M = {}

-- The dialog box has this many lines for choices.
M.MAX_CHOICES = 4
-- Jumps in a row without showing anything, before it counts as a loop.
local MAX_JUMPS = 100

local Runner = {}
Runner.__index = Runner

local function applies(item)
	return item.when == nil or item.when.value
end

local function apply(item)
	if item.set then
		item.set()
	end
end

-- Starts a dialog. It may be finished right away if there's nothing to say.
function M.new(dialog)
	local self = setmetatable({ dialog = dialog, offered = {}, said = {} }, Runner)
	local label = dialog.first
	if #dialog.start > 0 then
		label = nil
		for _, item in ipairs(dialog.start) do
			if applies(item) then
				label = item.target
				break
			end
		end
	end
	self:enter(label)
	self:proceed()
	return self
end

-- Goes to the top of a beat; nil ends the dialog. (Used internally.)
function Runner:enter(label)
	self.beat = label and self.dialog.beats[label]
	self.position = 1
	if self.beat then
		apply(self.beat)
	end
end

-- Collects the choices at the current position. (Used internally.)
function Runner:collect_choices()
	local steps = self.beat.steps
	while steps[self.position] and steps[self.position].kind == "choice" do
		if applies(steps[self.position]) then
			table.insert(self.offered, steps[self.position])
		end
		self.position = self.position + 1
	end
end

-- Runs up to the next line or choices. (Used internally.)
function Runner:proceed()
	local jumps = 0
	self.offered = {}
	while self.beat do
		local item = self.beat.steps[self.position]
		if not item then
			self.beat = nil
		elseif item.kind == "choice" then
			self:collect_choices()
			if #self.offered > 0 then
				return -- the line before stays on screen
			end
		else
			self.position = self.position + 1
			if applies(item) then
				apply(item)
				if item.kind == "line" then
					self.line = item
					table.insert(self.said, item)
					self:collect_choices() -- shown together with the line
					return
				end
				jumps = jumps + 1
				if jumps > MAX_JUMPS then
					error("dialog " .. self.dialog.id .. ": goto loops without a line, at beat " .. self.beat.label)
				end
				self:enter(item.target)
			end
		end
	end
end

function Runner:is_finished()
	return self.beat == nil
end

-- The line on screen: { speaker, texts }, or nil if there was none yet.
function Runner:current_line()
	return self.line
end

-- Everything said so far, oldest first, up to the current line: lines, and
-- the choices the player took (kind "choice").
function Runner:history()
	return self.said
end

-- The choices offered now; an empty list if there's only "continue".
function Runner:choices()
	return self.offered
end

-- Goes on, taking a choice (by index in choices()) if there are any.
function Runner:advance(choice_index)
	if self:is_finished() then
		return
	end
	if #self.offered > 0 then
		local choice = self.offered[choice_index] or error("dialog: no such choice: " .. tostring(choice_index))
		table.insert(self.said, choice)
		apply(choice)
		self:enter(choice.target)
	end
	self:proceed()
end

return M
