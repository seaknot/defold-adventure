-- Where world points appear on screen, for code that can't ask the camera
-- itself, like GUI scripts. camera/iso_camera.script updates it every frame.

local M = {}

-- The camera's projection * view, or nil before the camera has run.
M.view_projection = nil

-- A world point as fractions of the screen from the bottom left (0..1 when
-- on screen), or nil if there's no camera yet.
function M.to_screen(p)
	if not M.view_projection then
		return nil
	end
	local c = M.view_projection * vmath.vector4(p.x, p.y, p.z, 1)
	if c.w == 0 then
		return nil
	end
	return (c.x / c.w + 1) / 2, (c.y / c.w + 1) / 2
end

return M
