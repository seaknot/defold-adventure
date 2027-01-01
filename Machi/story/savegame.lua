-- Reads and writes the save file: the story's parameters as a key-value
-- table, plus a version number.

local M = {}

-- Raise this when old saves need converting, and convert them in read().
M.VERSION = 1

local function path()
	return sys.get_save_file("machi", "save")
end

-- Returns the saved parameters, or nil if there's no usable save. A file
-- that can't be used (damaged, or from a newer version of the game) is
-- renamed to save.bad, so the next write doesn't destroy it.
function M.read()
	local file = path()
	if not sys.exists(file) then
		return nil
	end
	local ok, data = pcall(sys.load, file)
	if ok and type(data.version) == "number" and data.version <= M.VERSION and type(data.params) == "table" then
		return data.params
	end
	os.remove(file .. ".bad") -- Windows doesn't rename over a file
	os.rename(file, file .. ".bad")
	print("savegame: can't use " .. file .. ", moved it to " .. file .. ".bad")
	return nil
end

-- Writes the parameters. Returns false if that fails (e.g. a full disk);
-- the game goes on without saving.
function M.write(params)
	local ok, err = pcall(sys.save, path(), { version = M.VERSION, params = params })
	if not ok then
		print("savegame: can't save: " .. tostring(err))
	end
	return ok
end

return M
