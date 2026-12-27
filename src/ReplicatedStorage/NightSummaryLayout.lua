-- Координаты относительно безопасной области. Сначала пробуем под часами,
-- на узком экране можно сдвинуться вбок от трекера или уведомления.
local Layout = { width = 320, height = 150, row = 25 }
local GAP = 8

function Layout.place(width, bottom, height, factor, obstacles)
	local scale = math.min(factor, (width - 2 * GAP) / Layout.width)
	if scale <= 0 then return end
	local w = Layout.width * scale
	local center = (width - w) / 2
	local candidates = { center }
	for _, r in ipairs(obstacles) do
		table.insert(candidates, r.x + r.w + GAP)
		table.insert(candidates, r.x - w - GAP)
	end
	local bestX, bestY, bestScale
	for _, x in ipairs(candidates) do
		if x < GAP or x + w > width - GAP then continue end
		local y = GAP
		for _, r in ipairs(obstacles) do
			if x < r.x + r.w + GAP and x + w + GAP > r.x then
				y = math.max(y, r.y + r.h + GAP)
			end
		end
		local fit = math.min(scale, (bottom - y - GAP) / height)
		if fit >= 0.7 and (not bestScale or fit > bestScale) then
			bestX, bestY, bestScale = x + (w - Layout.width * fit) / 2, y, fit
			if fit == scale then break end
		end
	end
	return bestX, bestY, bestScale
end

return Layout
