require "defold_stubs"
local runner = require "dialog.runner"
local story = require "story.story"
local strings = require "text.strings"
local view = require "dialog.view"

describe("dialog view", function()
    it("shows the prompt when closed", function()
        local grandma = story.new().dialogs.grandma
        assert.same({ language = "en" }, view.build({}))
        local v = view.build({ prompt_dialog = grandma })
        assert.equals("[E] Talk to Grandma", v.prompt)
        assert.is_nil(v.dialog)
        assert.equals("[A] Talk to Grandma", view.build({ prompt_dialog = grandma, gamepad = true }).prompt)
    end)

    it("shows the line with choices, or continue without", function()
        local s = story.new()
        local r = runner.new(s.dialogs.grandma)
        local d = view.build({ runner = r, selected = 2 }).dialog
        assert.equals("Grandma", d.speech.bubbles[1].name)
        assert.equals("#f4a9b8", d.speech.color)
        assert.equals(0, #d.reply.bubbles)
        assert.equals(2, #d.choices)
        assert.equals("Not yet. I just moved in.", d.choices[1])
        assert.equals(2, d.selected)
        assert.is_nil(d.continue)

        r:advance(1)
        d = view.build({ runner = r, selected = 1, gamepad = true }).dialog
        assert.equals(0, #d.choices)
        assert.equals("[A] Continue", d.continue)
        -- What was said before stays, with the name on the first bubble only.
        assert.equals(2, #d.speech.bubbles)
        assert.equals("Grandma", d.speech.bubbles[1].name)
        assert.is_nil(d.speech.bubbles[2].name)
        assert.same({ { text = "Not yet. I just moved in.", order = 2 } }, d.reply.bubbles)
    end)

    it("keeps only the latest lines", function()
        local line = { kind = "line", speaker = "Bob", texts = { en = "last" } }
        local history = {}
        for i = 1, 10 do
            history[i] = { kind = "line", speaker = "Bob", texts = { en = "line " .. i } }
        end
        history[11] = { kind = "line", speaker = "Ann", texts = { en = "not Bob" } }
        history[12] = line
        local d = view.build({ runner = {
            history = function() return history end,
            current_line = function() return line end,
            choices = function() return {} end,
        }, selected = 1 }).dialog
        assert.equals(view.MAX_PAST + 1, #d.speech.bubbles)
        assert.equals("line 10", d.speech.bubbles[view.MAX_PAST].text)
        assert.equals("last", d.speech.bubbles[view.MAX_PAST + 1].text)
        assert.is_nil(d.speech.bubbles[1].name)
    end)

    it("shows Japanese when chosen", function()
        local s = story.new()
        strings.set_language("ja")
        local v = view.build({ prompt_dialog = s.dialogs.grandma })
        assert.equals("ja", v.language)
        assert.equals("[E] おばあちゃんと話す", v.prompt)
        local d = view.build({ runner = runner.new(s.dialogs.grandma), selected = 1 }).dialog
        assert.equals("おばあちゃん", d.speech.bubbles[1].name)
        assert.equals("まだです。引っ越してきたばかりなんです。", d.choices[1])
        strings.set_language("en")
    end)
end)
