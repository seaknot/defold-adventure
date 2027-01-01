-- The story: the parameter store (the part to save) and every dialog.
--
-- Dialogs are written in story/dialogs.csv (see story/sheet.lua). To use
-- one, set the `dialog` property of an NPC in a level to its id.

local Store = require "playlogic.store"
local savegame = require "story.savegame"
local sheet = require "story.sheet"

-- Has to be in custom_resources in game.project.
local PATH = "/story/dialogs.csv"

local M = {}

-- A fresh story: { store, dialogs, problems }, dialogs by id.
function M.new()
	local story = { store = Store:new(), dialogs = {}, problems = {} }
	local data = sys.load_resource(PATH)
	if data then
		story.dialogs, story.problems = sheet.compile(data, story.store)
	else
		story.problems = { "can't load it; is it in custom_resources in game.project?" }
	end
	for _, problem in ipairs(story.problems) do
		print(PATH .. ": " .. problem)
	end
	return story
end

-- The story of the running game, shared by all scripts. load() and reset()
-- replace it, so don't keep parameters or dialogs from it across those.
M.current = M.new()

local loaded = false

-- In web builds, ?new_game in the page's address starts the story over. This
-- takes it out of the address too, so reloading the page keeps the new story.
local TAKE_NEW_GAME = [[(function () {
	var url = new URL(location.href);
	if (!url.searchParams.has("new_game")) return "";
	url.searchParams.delete("new_game");
	history.replaceState(history.state, "", url);
	return "yes";
})()]]

-- Loads the saved story. Only the first call does anything, so entering
-- another level doesn't undo what happened since the last save. In web
-- builds, ?new_game erases the save instead.
function M.load()
	if loaded then
		return
	end
	loaded = true
	if html5 and html5.run(TAKE_NEW_GAME) == "yes" then
		M.reset()
		return
	end
	local params = savegame.read()
	if params then
		M.current.store:load(params)
	end
end

-- Saves the story. Call it when something is settled, like the end of a
-- dialog; saving halfway would let a restart skip the rest of it.
function M.save()
	return savegame.write(M.current.store:save())
end

-- Starts the story over and saves that.
function M.reset()
	M.current = M.new()
	return M.save()
end

-- The current story's dialog for a hashed id (script properties and
-- messages carry hashes), or nil.
function M.find_dialog(id_hash)
	for id, dialog in pairs(M.current.dialogs) do
		if hash(id) == id_hash then
			return dialog
		end
	end
	return nil
end

return M
