-- The NPCs in the level. npc.script adds and removes itself; the player
-- collides with them and looks here for someone to talk to.
--
-- An entry is { id, x, y, radius, dialog }: game object id, position and
-- half the width of the square footprint (m), and a dialog id, or nil for
-- NPCs with nothing to say.

local M = {}

-- Also used as the obstacle list of levels/collision.lua, so this
-- table is changed in place, never replaced.
M.npcs = {}

function M.add(npc)
	table.insert(M.npcs, npc)
	return npc
end

function M.remove(npc)
	for i, n in ipairs(M.npcs) do
		if n == npc then
			table.remove(M.npcs, i)
			return
		end
	end
end

-- The NPC to talk to from x, y within `range`, or nil. Nearest first, but
-- one in front (unit vector fx, fy) wins over one slightly closer behind.
function M.find_talker(x, y, fx, fy, range)
	local best, best_score
	for _, n in ipairs(M.npcs) do
		if n.dialog then
			local dx, dy = n.x - x, n.y - y
			local dist = math.sqrt(dx * dx + dy * dy)
			if dist <= range then
				local front = dist > 0 and (dx * fx + dy * fy) / dist or 1
				local score = dist - 0.5 * front
				if not best_score or score < best_score then
					best, best_score = n, score
				end
			end
		end
	end
	return best
end

return M
