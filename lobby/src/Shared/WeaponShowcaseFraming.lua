-- Fit visible weapon geometry to a screen rectangle using the display marker's orientation.
local Framing = {}

local function projectedAxis(points, axis, slope, radius)
	local lower, upper = -math.huge, math.huge
	for _, point in ipairs(points) do
		local depth = -point.Z
		lower = math.max(lower, point[axis] - (slope + radius) * depth)
		upper = math.min(upper, point[axis] - (slope - radius) * depth)
	end
	-- Pulling back opens the frustum until a translation can fit both edges.
	return (lower - upper) / (2 * radius)
end

local function centerAxis(points, axis, slope, back)
	local offset = 0
	for _ = 1, 6 do
		local lo, hi = math.huge, -math.huge
		local nearEdgeDepth, farEdgeDepth = 1, 1
		for _, point in ipairs(points) do
			local depth = back - point.Z
			local screen = (point[axis] - offset) / depth
			if screen < lo then lo, nearEdgeDepth = screen, depth end
			if screen > hi then hi, farEdgeDepth = screen, depth end
		end
		local error = (lo + hi) / 2 - slope
		if math.abs(error) < 0.0001 then break end
		offset += 2 * error / (1 / nearEdgeDepth + 1 / farEdgeDepth)
	end
	return offset
end

function Framing.cameraFrame(marker, model, viewport, verticalFov, center, size)
	if not model or viewport.Y < 1 then return marker end
	local points = {}
	local closest = math.huge
	local function include(part)
		if not part:IsA("BasePart") or part.Transparency >= 0.99 or part.LocalTransparencyModifier >= 0.99 then return end
		local relative = marker:ToObjectSpace(part.CFrame)
		local half = part.Size * 0.5
		for x = -1, 1, 2 do
			for y = -1, 1, 2 do
				for z = -1, 1, 2 do
					local point = relative * Vector3.new(x * half.X, y * half.Y, z * half.Z)
					table.insert(points, point)
					closest = math.min(closest, -point.Z)
				end
			end
		end
	end
	include(model)
	for _, part in ipairs(model:GetDescendants()) do include(part) end
	if #points == 0 then return marker end

	local focal = viewport.Y / (2 * math.tan(math.rad(verticalFov / 2)))
	local aimX = (center.X - viewport.X / 2) / focal
	local aimY = (viewport.Y / 2 - center.Y) / focal
	local back = math.max(0, 1 - closest,
		projectedAxis(points, "X", aimX, size.X / (2 * focal)),
		projectedAxis(points, "Y", aimY, size.Y / (2 * focal)))
	local x = centerAxis(points, "X", aimX, back)
	local y = centerAxis(points, "Y", aimY, back)
	return marker * CFrame.new(x, y, back)
end

return Framing
