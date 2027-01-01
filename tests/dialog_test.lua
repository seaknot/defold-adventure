require "defold_stubs"
local runner = require "dialog.runner"
local registry = require "npc.registry"
local story = require "story.story"
local strings = require "text.strings"

describe("strings", function()
    it("fills in placeholders and shows missing keys", function()
        assert.equals("Talk to Bob", strings.get("ui.talk", { name = "Bob" }))
        assert.equals("no.such.key", strings.get("no.such.key"))
        assert.equals("Hi", strings.pick({ en = "Hi", ja = "x" }))
    end)
    it("switches language, falling back to English", function()
        assert.equals("ja", strings.set_language("ja-JP"))
        assert.equals("x", strings.pick({ en = "Hi", ja = "x" }))
        assert.equals("Hi", strings.pick({ en = "Hi" }))
        assert.equals("次へ", strings.get("ui.continue"))
        assert.equals("en", strings.set_language("fr"))
        assert.equals("en", strings.set_language(nil))
    end)
end)

describe("registry.find_talker", function()
    local function with(npcs, fn)
        for _, n in ipairs(npcs) do registry.add(n) end
        fn()
        for _, n in ipairs(npcs) do registry.remove(n) end
    end
    it("finds the nearest NPC in range that has a dialog", function()
        local silent = { x = 0.5, y = 0 }
        local near = { x = 1, y = 0, dialog = "a" }
        local far = { x = 3, y = 0, dialog = "b" }
        with({ silent, far, near }, function()
            assert.equals(near, registry.find_talker(0, 0, 1, 0, 1.6))
            assert.is_nil(registry.find_talker(0, 5, 1, 0, 1.6))
        end)
        assert.equals(0, #registry.npcs)
    end)
    it("prefers the one in front", function()
        local front = { x = 1.2, y = 0, dialog = "a" }
        local behind = { x = -1, y = 0, dialog = "b" }
        with({ behind, front }, function()
            assert.equals(front, registry.find_talker(0, 0, 1, 0, 1.6))
        end)
    end)
end)

describe("story", function()
    it("has no problems in story/dialogs.csv", function()
        local problems = story.new().problems
        assert(#problems == 0, "\n" .. table.concat(problems, "\n"))
    end)
end)

-- Talks, taking the given choices, and returns the beats passed through.
local function talk_to(dialog, ...)
    local r = runner.new(dialog)
    local seen = { r.beat.label }
    local choices = { ... }
    while true do
        local choice = #r:choices() > 0 and (table.remove(choices, 1) or #r:choices()) or nil
        r:advance(choice)
        if r:is_finished() then break end
        if seen[#seen] ~= r.beat.label then seen[#seen + 1] = r.beat.label end
    end
    assert.equals(0, #choices)
    return table.concat(seen, " ")
end

describe("Grandma", function()
    local function talk(s, ...) return talk_to(s.dialogs.grandma, ...) end
    it("introduces herself once", function()
        local s = story.new()
        assert.equals("first_meeting mistaken welcome", talk(s, 2))
        assert.equals("chat", talk(s, 2))
        assert.equals("chat news", talk(s, 1))
    end)
    it("mentions the cola once", function()
        local s = story.new()
        talk(s, 1)
        s.store:param("shop_keeper.gave_cola"):set(true)
        assert.equals("cola gossip", talk(s, 1))
        assert.equals("chat", talk(s, 2))
    end)
    it("has news about a rude player", function()
        local s = story.new()
        talk(s, 1)
        local function news()
            local r = runner.new(s.dialogs.grandma)
            r:advance(1)
            return r:current_line().texts.en
        end
        assert(news():find("Not a thing", 1, true))
        s.store:param("shop_keeper.offended"):set(true)
        assert(news():find("say sorry", 1, true))
    end)
end)

describe("Shop Keeper", function()
    local function talk(s, ...) return talk_to(s.dialogs.shop_keeper, ...) end
    it("is friendly after a polite answer", function()
        local s = story.new()
        assert.equals("first_meeting welcome", talk(s, 1))
        assert.equals("friendly", talk(s, 1))
    end)
    it("stays cold after a rude answer until you apologize", function()
        local s = story.new()
        assert.equals("first_meeting rude", talk(s, 2))
        assert.equals("cold", talk(s, 2)) -- leave
        assert.equals("cold forgiven", talk(s, 1))
        assert.equals("friendly", talk(s, 1))
    end)
    it("gives one free cola, with a joke if you were rude", function()
        local s = story.new()
        talk(s, 1)
        assert.equals("friendly cola", talk(s, 2))
        assert.equals(1, #runner.new(s.dialogs.shop_keeper):choices())

        s = story.new()
        talk(s, 2)
        talk(s, 1)
        assert.equals("friendly cola_teasing", talk(s, 2))
    end)
end)
