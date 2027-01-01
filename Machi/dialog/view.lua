-- What the speech bubbles show, as plain data. Both views draw from it: the
-- Defold GUI (dialog/dialog.gui_script) and the HTML overlay in web builds
-- (dialog/html_view.lua).
--
--   {
--     language = "en",           -- the text's language code
--     prompt = "[E] Talk to Grandma" or nil,
--     dialog = nil or {
--       speech = nil or {          -- whoever says the current line
--         color = "#rrggbb",
--         bubbles = { { text, order, name = name or nil }... },
--                                  -- what they said, oldest first; the last
--                                  -- one is the current line; `order`
--                                  -- counts everything said by anyone
--         anchor = { x, y } or nil,  -- their head, as fractions of the
--                                  -- screen from the top left
--       },
--       reply = { bubbles, anchor },  -- the same for the player's answers
--                                  -- so far, all of them past
--       choices = { "text"... },   -- empty when there's only "continue"
--       selected = index,          -- into choices
--       continue = "[E] Continue" or nil,
--     },
--   }

local strings = require "text.strings"

local M = {}

-- Past lines kept on screen, for each of the two speakers.
M.MAX_PAST = 3
local DEFAULT_COLOR = "#f4eee0"

-- The last `count` things said that `matches` accepts, as bubbles.
local function bubbles(history, count, matches)
	local all = {}
	for order, item in ipairs(history) do
		if matches(item) then
			-- A name only on the character's first bubble.
			local name = #all == 0 and item.kind == "line" and strings.get(item.speaker) or nil
			all[#all + 1] = { text = strings.pick(item.texts), order = order, name = name }
		end
	end
	local last = {}
	for i = math.max(1, #all - count + 1), #all do
		last[#last + 1] = all[i]
	end
	return last
end

-- `state` is the dialog script's: runner (nil when closed), selected,
-- prompt_dialog (a compiled dialog, or nil), gamepad, and the heads' places
-- on screen: anchor (whoever says the current line) and player_anchor.
function M.build(state)
	local hint = state.gamepad and "[A]" or "[E]"
	local view = { language = strings.language }
	if state.runner == nil then
		if state.prompt_dialog then
			view.prompt = hint .. " " .. strings.get("ui.talk", { name = strings.get(state.prompt_dialog.name) })
		end
		return view
	end
	local line = state.runner:current_line()
	local choices = {}
	for i, choice in ipairs(state.runner:choices()) do
		choices[i] = strings.pick(choice.texts)
	end
	local history = state.runner:history()
	view.dialog = {
		speech = line and {
			color = line.color or DEFAULT_COLOR,
			bubbles = bubbles(history, M.MAX_PAST + 1, function(item)
				return item.kind == "line" and item.speaker == line.speaker
			end),
			anchor = state.anchor,
		} or nil,
		reply = {
			bubbles = bubbles(history, M.MAX_PAST, function(item) return item.kind == "choice" end),
			anchor = state.player_anchor,
		},
		choices = choices,
		selected = state.selected,
		continue = #choices == 0 and hint .. " " .. strings.get("ui.continue") or nil,
	}
	return view
end

return M
