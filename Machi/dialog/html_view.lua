-- The speech bubbles as an HTML overlay, in web builds only. The page side is in
-- bundle/web/hud/ (hud.js, hud.html, hud.css), copied next to the game's
-- index.html when bundling.
--
-- Lua sends the view (dialog/view.lua) as JSON with html5.run, only when it
-- changes. The page queues what the player does with the mouse, and poll()
-- takes the queue once per frame:
--
--   { type = "hover", index = n }   the pointer is over choice n
--   { type = "choose", index = n }  choice n was clicked
--   { type = "continue" }           a bubble was clicked with no choices
--
-- Keyboard and gamepad stay with Defold: the engine listens on the window,
-- so the overlay never takes them.

local M = {}

local LOAD = [[(function () {
	if (document.getElementById("machi-hud-script")) return;
	var s = document.createElement("script");
	s.id = "machi-hud-script";
	s.src = "hud/hud.js";
	document.head.appendChild(s);
})()]]

local View = {}
View.__index = View

-- True when the game runs in a browser.
function M.available()
	return html5 ~= nil
end

-- Loads the page side; it's ready a few frames later.
function M.new()
	html5.run(LOAD)
	return setmetatable({ ready = false, sent = nil, pending = nil }, View)
end

-- Shows a view from dialog/view.lua.
function View:show(view)
	local encoded = json.encode(view)
	if encoded == self.sent or encoded == self.pending then
		return
	end
	if self.ready then
		html5.run("machiHud.show(" .. encoded .. ")")
		self.sent = encoded
	else
		self.pending = encoded
	end
end

-- The player's actions since the last call, oldest first.
function View:poll()
	if not self.ready then
		self.ready = html5.run("typeof machiHud") == "object"
		if self.ready and self.pending then
			html5.run("machiHud.show(" .. self.pending .. ")")
			self.sent, self.pending = self.pending, nil
		end
		return {}
	end
	local queued = html5.run("machiHud.drain()")
	if queued == "" then
		return {}
	end
	return json.decode(queued)
end

return M
