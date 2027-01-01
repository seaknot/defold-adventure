local csv = require "story.csv"
local expression = require "story.expression"
local runner = require "dialog.runner"
local sheet = require "story.sheet"
local Store = require "playlogic.store"

describe("csv", function()
    it("reads quotes, commas, line breaks and empty rows", function()
        local rows = csv.parse('\239\187\191a,b\r\n\r\n"x, ""y""",\n"1\r\n2",日本語')
        assert.same({ { "a", "b" }, { "" }, { 'x, "y"', "" }, { "1\n2", "日本語" } }, rows)
    end)
    it("reads a file ending in a comma or a line break", function()
        assert.same({ { "a", "" } }, csv.parse("a,"))
        assert.same({ { "a" } }, csv.parse("a\n"))
        assert.same({}, csv.parse(""))
    end)
end)

describe("expression", function()
    local store
    local function lookup(name)
        return store:has(name) and store:param(name) or nil
    end
    local function setup()
        store = Store:new()
        store:define("yes", true)
        store:define("no", false)
        store:define("coins", 5)
        store:define("mood", "happy")
    end
    local function check(source)
        return expression.condition(source, lookup).value
    end
    it("evaluates conditions", function()
        setup()
        for source, expected in pairs({
            ["yes"] = true, ["!yes"] = false, ["!!yes"] = true,
            ["yes & no"] = false, ["yes | no"] = true,
            ["yes | no & no"] = true, ["(yes | no) & no"] = false,
            ["!(yes & no)"] = true, ["!no & yes"] = true,
            ["coins >= 5"] = true, ["coins > 5"] = false, ["coins<6"] = true,
            ["coins = 5"] = true, ["coins == 5"] = true, ["coins != 5"] = false,
            ["!coins <= 4"] = true, ["mood = 'happy'"] = true, ['mood != "sad"'] = true,
        }) do
            assert(check(source) == expected, source)
        end
    end)
    it("follows its parameters", function()
        setup()
        local state = expression.condition("no & coins >= 10", lookup)
        assert.is_false(state.value)
        store:param("no"):set(true)
        store:param("coins"):set(10)
        assert.is_true(state.value)
    end)
    it("changes parameters in order", function()
        setup()
        expression.assignments("!yes; no; coins + 10; coins - 3; mood = 'sad';", lookup)()
        assert.same({ yes = false, no = true, coins = 12, mood = "sad" }, store:save())
        expression.assignments("coins = 1; coins + coins", lookup)()
        assert.equals(2, store:param("coins"):get())
    end)
    it("explains mistakes", function()
        setup()
        for source, message in pairs({
            ["typo"] = "unknown parameter: typo",
            ["coins"] = "coins is a number",
            ["yes &"] = "found the end",
            ["(yes"] = "expected ')'",
            ["yes no"] = "expected the end but found 'no'",
            ["coins = 'a'"] = "can't compare",
            ["mood > 'a'"] = "only works on numbers",
            ["mood = 'a"] = "missing '",
            ["yes # no"] = "unexpected '#'",
        }) do
            assert.has_error(function() expression.condition(source, lookup) end, message)
        end
        for source, message in pairs({
            ["coins"] = "write what to set it to",
            ["!coins"] = "can't be set with !",
            ["yes = 3"] = "can't set yes",
            ["yes + 1"] = "only work on numbers",
            ["yes no"] = "expected ';'",
            ["3"] = "expected a parameter name",
        }) do
            assert.has_error(function() expression.assignments(source, lookup) end, message)
        end
    end)
end)

local HEADER = "mark,label,character,text,when,set,goto\n"

local function compile(rows)
    local store = Store:new()
    local dialogs, problems = sheet.compile(HEADER .. rows, store)
    return dialogs, problems, store
end

local function good(rows)
    local dialogs, problems, store = compile(rows)
    assert(#problems == 0, table.concat(problems, "\n"))
    return dialogs, store
end

-- What the player sees: "line [choice/choice]", or "end".
local function screen(r)
    if r:is_finished() then return "end" end
    local choices = {}
    for _, c in ipairs(r:choices()) do choices[#choices + 1] = c.texts.en end
    local text = r:current_line() and r:current_line().texts.en or ""
    return #choices > 0 and text .. " [" .. table.concat(choices, "/") .. "]" or text
end

describe("sheet", function()
    it("shows lines, choices and shared endings", function()
        local d = good([[
dialog,bob,Bob,,,,
beat,hello,,,,,
,,Bob,one,,,
,,Ann,two,,,
choice,,,A,,,a
choice,,,B,,,bye
choice,,,leave,,,
beat,a,,,,,
,,Bob,nested,,,
choice,,,C,,,bye
beat,bye,,,,,
,,Bob,bye,,,
]]).bob
        local r = runner.new(d)
        assert.equals("Bob", r:current_line().speaker)
        assert.equals("one", screen(r))
        r:advance()
        assert.equals("Ann", r:current_line().speaker)
        assert.equals("two [A/B/leave]", screen(r))
        r:advance(1)
        assert.equals("nested [C]", screen(r))
        r:advance(1)
        assert.equals("bye", screen(r))
        r:advance()
        assert.equals("end", screen(r))
        r = runner.new(d)
        r:advance()
        r:advance(3)
        assert.equals("end", screen(r))
    end)
    it("applies when and set on every kind of row", function()
        local dialogs, store = good([[
dialog,bob,Bob,,,,
param,coins,,0,,,
start,,,,coins >= 100,,rich
start,,,,,,work
beat,work,,,,coins + 1,
,,Bob,first,coins = 1,coins + 10,
,,Bob,later,coins != 11,,
choice,,,again,coins < 20,coins + 5,work
choice,,,never,coins > 1000,,
goto,,,,coins >= 20,coins = 100,rich
beat,rich,,,,,
,,Bob,rich,,,
]])
        local r = runner.new(dialogs.bob)
        assert.equals("first", screen(r)) -- 11 coins, so "later" is skipped
        r:advance()
        assert.equals("first [again]", screen(r)) -- the line stays up
        r:advance(1) -- 17 coins
        assert.equals("later [again]", screen(r))
        r:advance(1) -- 23 coins: no choice is offered
        assert.equals("later", screen(r))
        r:advance()
        assert.equals("rich", screen(r))
        assert.equals(100, store:param("bob.coins"):get())
        assert.equals("rich", screen(runner.new(dialogs.bob)))
    end)
    it("uses full names for other dialogs' parameters, in any order", function()
        local dialogs = good([[
dialog,ann,Ann,,,,
beat,a,,,,,
,,Ann,Bob told me!,bob.told,,
,,Ann,What?,!bob.told,bob.told,
dialog,bob,Bob,,,,
param,told,,false,,,
beat,a,,,,,
,,Bob,hi,,,
]])
        assert.equals("What?", screen(runner.new(dialogs.ann)))
        assert.equals("Bob told me!", screen(runner.new(dialogs.ann)))
    end)
    it("finds columns by name and reads translations", function()
        local dialogs, problems = sheet.compile(
            "text_ja,goto,set,when,text,character,label,mark,memo\n"
            .. ",,,,,Bob,bob,dialog,x\n,,,,,,a,beat,\nやあ,,,,Hi,Bob,,,\n", Store:new())
        assert.equals(0, #problems)
        assert.same({ en = "Hi", ja = "やあ" }, runner.new(dialogs.bob):current_line().texts)
    end)
    it("stops goto loops", function()
        local d = good("dialog,bob,Bob,,,,\nbeat,a,,,,,\ngoto,,,,,,a\n").bob
        assert.has_error(function() runner.new(d) end, "goto loops")
    end)
    it("reports mistakes with their row", function()
        local start = "dialog,bob,Bob,,,,\nparam,x,,false,,,\nbeat,a,,,,,\n,,Bob,hi,,,\n" -- rows 2-5
        for rows, expected in pairs({
            ["choice,,,A,,,nowhere"] = "row 6: goto: there's no beat called nowhere in bob",
            ["choice,,,A,y,,"] = "row 6: when: unknown parameter: y",
            ["choice,,,A,,y,"] = "row 6: set: unknown parameter: y",
            ["choise,,,A,,,"] = "row 6: unknown mark: choise",
            [",,Bob,,,,"] = "row 6: a line needs something in the text column",
            ["goto,,,,,,"] = "row 6: goto needs something in the goto column",
            [",,Bob,hi,,,a"] = "row 6: a line doesn't use the goto column",
            ["beat,a,,,,,"] = "row 6: there's already a beat called a",
            ["param,x,,1,,,"] = "row 6: there's already a parameter called bob.x",
            ["param,x y,,1,,,"] = "row 6: a parameter name can only have letters, numbers and _: x y",
            ["dialog,bob,Bob,,,,\nbeat,a,,,,,"] = "row 6: there's already a dialog called bob",
            ["choice,,,A,,,\n,,Bob,hi,,,"] = "row 7: a line can't come after choices; put it in another beat",
            ["goto,,,,,,a\n,,,,,,\n,,Bob,hi,,,"] = "row 8: never reached: the goto above always jumps",
            ["choice,,,A,,,\nchoice,,,A,,,\nchoice,,,A,,,\nchoice,,,A,,,\nchoice,,,A,,,"] = "row 10: more than 4 choices",
            ["start,,,,x,,a"] = "row 2: bob needs a last start row without `when`",
            ["dialog,ann,Ann,,,,"] = "row 6: ann has no beats",
        }) do
            local _, problems = compile(start .. rows .. "\n")
            assert(#problems == 1 and problems[1] == expected, rows .. " -> " .. table.concat(problems, " | "))
        end
        local _, problems = compile("beat,a,,,,,\n")
        assert.equals("row 2: beat before the first dialog", problems[1])
        _, problems = sheet.compile("mark,text\n", Store:new())
        assert.equals("row 1: missing column: label", problems[1])
    end)
    it("gives lines their character's color", function()
        local header = "mark,label,character,color,text,when,set,goto\n"
        local rest = "beat,a,,,,,,\n,,Bob,,hi,,,\n,,Ann,,hi,,,\n"
        local dialogs, problems = sheet.compile(header .. "dialog,bob,Bob,#12abEF,,,,\n" .. rest, Store:new())
        assert.same({}, problems)
        assert.equals("#12abEF", dialogs.bob.beats.a.steps[1].color)
        assert.is_nil(dialogs.bob.beats.a.steps[2].color)
        _, problems = sheet.compile(header .. "dialog,bob,Bob,red,,,,\n" .. rest, Store:new())
        assert.same({ "row 2: a color looks like #f2d64b, not red" }, problems)
    end)

    it("keeps working around mistakes", function()
        local dialogs = compile("dialog,bob,Bob,,,,\nbeat,a,,,,,\n,,Bob,hi,,typo,\nchoice,,,A,typo,,\nchoice,,,B,,,nowhere\n")
        local r = runner.new(dialogs.bob)
        assert.equals("hi [B]", screen(r))
        r:advance(1)
        assert.equals("end", screen(r))
    end)
end)
