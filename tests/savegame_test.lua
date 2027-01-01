require "defold_stubs"
local savegame = require "story.savegame"
local runner = require "dialog.runner"

-- A fake disk: file path -> table, or "damaged".
local function with_disk(files, fn)
    local old_sys, old_remove, old_rename, old_print = sys, os.remove, os.rename, print
    sys = {
        load_resource = old_sys.load_resource,
        get_save_file = function(app, name) return app .. "/" .. name end,
        exists = function(p) return files[p] ~= nil end,
        load = function(p)
            if files[p] == "damaged" then error("damaged") end
            return files[p]
        end,
        save = function(p, t)
            if files.full then error("disk full") end
            files[p] = t
        end,
    }
    os.remove = function(p) files[p] = nil end
    os.rename = function(a, b) files[a], files[b] = nil, files[a] end
    print = function() end
    local ok, err = pcall(fn, files)
    sys, os.remove, os.rename, print = old_sys, old_remove, old_rename, old_print
    if not ok then error(err, 0) end
end

-- The story module as a newly started game sees it.
local function restart()
    package.loaded["story.story"] = nil
    return require "story.story"
end

describe("savegame", function()
    it("reads back what it wrote", function()
        with_disk({}, function()
            assert.is_nil(savegame.read())
            assert.is_true(savegame.write({ a = true, n = 3 }))
            assert.same({ a = true, n = 3 }, savegame.read())
        end)
    end)
    it("sets unusable files aside", function()
        for _, bad in ipairs({ "damaged", {}, { version = savegame.VERSION + 1, params = {} } }) do
            with_disk({ ["machi/save"] = bad, ["machi/save.bad"] = "older" }, function(files)
                assert.is_nil(savegame.read())
                assert.is_nil(files["machi/save"])
                assert.equals(bad, files["machi/save.bad"])
            end)
        end
    end)
    it("survives a failed write", function()
        with_disk({ full = true }, function()
            assert.is_false(savegame.write({}))
        end)
    end)
end)

local function opening(story)
    return runner.new(story.current.dialogs.shop_keeper).beat.label
end

describe("story saving", function()
    it("keeps the story across restarts until it's reset", function()
        with_disk({}, function()
            local story = restart()
            story.load()
            story.current.store:param("shop_keeper.met"):set(true)
            story.save()

            story = restart()
            assert.equals("first_meeting", opening(story))
            story.load()
            assert.equals("friendly", opening(story))

            story.reset()
            story = restart()
            story.load()
            assert.equals("first_meeting", opening(story))
        end)
    end)
    it("starts over with ?new_game in web builds", function()
        with_disk({}, function()
            local story = restart()
            story.load()
            story.current.store:param("shop_keeper.met"):set(true)
            story.save()

            local function open_page(answer)
                html5 = { run = function() return answer end }
                story = restart()
                local ok, err = pcall(story.load)
                html5 = nil
                assert(ok, err)
                return opening(story)
            end
            assert.equals("friendly", open_page(""))
            assert.equals("first_meeting", open_page("yes"))
            assert.equals("first_meeting", open_page("")) -- the save is gone
        end)
    end)
    it("doesn't reload over unsaved changes", function()
        with_disk({}, function()
            local story = restart()
            story.load()
            story.save()
            story.current.store:param("shop_keeper.met"):set(true)
            story.load()
            assert.is_true(story.current.store:param("shop_keeper.met"):get())
        end)
    end)
end)
