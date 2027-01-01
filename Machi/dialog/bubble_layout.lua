-- Where speech bubbles go on screen. Plain Lua, used by the Defold GUI;
-- bundle/web/hud/hud.js places the HTML bubbles by the same rules.
--
-- Each speaker has a column of bubbles above their head. Two columns that
-- would overlap move apart sideways, above the higher of the two heads so
-- they cover neither. Down the screen, bubbles are in the order they were
-- said, across both columns, so two are never side by side. Old ones go off
-- the top.

local M = {}

local function clamp(v, low, high)
	return math.max(low, math.min(high, v))
end

-- `columns` is a list of one or two { w, anchor = { x, y } or nil, bubbles },
-- where a bubble is { h, order, past }: `order` is higher for newer ones,
-- `past` true for those that may leave the screen. All sizes are in the
-- same units as the screen's, y down from the top. `gap` is the space
-- between a head and its bubble, `margin` between columns and to the
-- screen's edges, `space` between a bubble and the next. Sets x, y (the top
-- left corner) on each bubble. Without an anchor, a column starts at the
-- bottom of the screen.
function M.place(columns, screen_w, screen_h, gap, margin, space)
	for _, c in ipairs(columns) do
		c.x = (c.anchor and c.anchor.x or screen_w / 2) - c.w / 2
		c.bottom = c.anchor and c.anchor.y - gap or screen_h - margin
	end
	local a, b = columns[1], columns[2]
	if b and a.anchor and b.anchor then
		local left, right = a, b
		if b.anchor.x < a.anchor.x then
			left, right = b, a
		end
		local overlap = left.x + left.w + margin - right.x
		if overlap > 0 then
			left.x = left.x - overlap / 2
			right.x = right.x + overlap / 2
			-- Keep the pair on screen without closing the space between.
			local shift = math.max(0, margin - left.x)
			shift = shift + math.min(0, screen_w - margin - (right.x + right.w + shift))
			left.x, right.x = left.x + shift, right.x + shift
			a.bottom = math.min(a.bottom, b.bottom)
			b.bottom = a.bottom
		end
	end

	local all = {}
	for _, c in ipairs(columns) do
		c.x = clamp(c.x, margin, math.max(margin, screen_w - margin - c.w))
		for _, bubble in ipairs(c.bubbles) do
			bubble.x, bubble.bottom = c.x, c.bottom
			all[#all + 1] = bubble
		end
	end
	table.sort(all, function(p, q) return p.order > q.order end)
	local limit, top = screen_h - margin, math.huge
	for _, bubble in ipairs(all) do
		bubble.y = math.min(bubble.bottom, limit) - bubble.h
		limit = bubble.y - space
		if not bubble.past then
			top = math.min(top, bubble.y)
		end
	end
	-- If the current ones don't fit, showing them matters more than the heads.
	if top < margin then
		local room = math.max(0, screen_h - margin - (all[1].y + all[1].h))
		local down = math.min(margin - top, room)
		for _, bubble in ipairs(all) do
			bubble.y = bubble.y + down
		end
	end
end

return M
