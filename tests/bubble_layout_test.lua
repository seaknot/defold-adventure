local layout = require "dialog.bubble_layout"

local W, H, GAP, MARGIN, SPACE = 1280, 720, 20, 10, 5

-- A column at x, y (or without a speaker) with bubbles { h, order, past }.
local function column(w, x, y, ...)
    local bubbles = {}
    for i, b in ipairs({ ... }) do
        bubbles[i] = { h = b[1], order = b[2], past = b[3] }
    end
    return { w = w, anchor = x and { x = x, y = y }, bubbles = bubbles }
end

local function place(...)
    layout.place({ ... }, W, H, GAP, MARGIN, SPACE)
    local result = {}
    for _, c in ipairs({ ... }) do
        for _, b in ipairs(c.bubbles) do result[#result + 1] = b end
    end
    return unpack(result)
end

describe("bubble layout", function()
    it("centers a bubble above the head", function()
        local b = place(column(200, 600, 300, { 100, 1 }))
        assert.equals(500, b.x)
        assert.equals(180, b.y)
    end)

    it("keeps bubbles on screen", function()
        local b = place(column(200, 20, 50, { 100, 1 }))
        assert.equals(MARGIN, b.x)
        assert.equals(MARGIN, b.y)
        b = place(column(200, 1500, 900, { 100, 1 }))
        assert.equals(W - MARGIN - 200, b.x)
        assert.equals(H - MARGIN - 100, b.y)
    end)

    it("moves overlapping columns apart, above both heads", function()
        local line, reply = place(
            column(400, 700, 350, { 100, 1 }),
            column(300, 640, 400, { 80, 2 }))
        assert.equals(line.x, reply.x + 300 + MARGIN) -- the speaker on the right stays there
        assert.equals(350 - GAP, reply.y + reply.h)
        assert.equals(reply.y - SPACE, line.y + line.h) -- never side by side
    end)

    it("keeps a pair apart at the screen's edges", function()
        for _, x in ipairs({ 0, W }) do
            local a, b = place(column(580, x, 400, { 100, 1 }), column(580, x, 400, { 100, 2 }))
            assert.equals(a.x + 580 + MARGIN, b.x)
            assert.equals(true, a.x >= MARGIN and b.x + 580 <= W - MARGIN)
        end
    end)

    it("orders bubbles by time even when the columns are far apart", function()
        local a, b = place(column(200, 300, 400, { 100, 1 }), column(200, 900, 400, { 100, 2 }))
        assert.equals(200, a.x)
        assert.equals(800, b.x)
        assert.equals(280, b.y)
        assert.equals(280 - SPACE - 100, a.y)
    end)

    it("stacks past bubbles across the columns, off the screen if need be", function()
        local first, now, answer = place(
            column(200, 600, 300, { 150, 1, true }, { 100, 3 }),
            column(200, 600, 300, { 50, 2, true }))
        assert.equals(180, now.y)
        assert.equals(now.y - SPACE - 50, answer.y)
        assert.equals(answer.y - SPACE - 150, first.y)
        assert.equals(true, first.y < 0)
    end)

    it("moves down when the current bubbles don't fit above the heads", function()
        local line, reply = place(column(200, 600, 200, { 150, 1 }), column(200, 600, 200, { 100, 2 }))
        assert.equals(MARGIN, line.y)
        assert.equals(MARGIN + 150 + SPACE, reply.y)
    end)

    it("puts a bubble without a speaker at the bottom", function()
        local b = place(column(200, nil, nil, { 100, 1 }))
        assert.equals(540, b.x)
        assert.equals(H - MARGIN, b.y + b.h)
    end)
end)
