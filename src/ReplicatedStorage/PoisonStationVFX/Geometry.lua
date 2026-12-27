-- Coordinates measured from PoisonStation_Connected, converted from Blender (x,y,z)
-- to the upright Roblox reference frame (x,z,-y). No mesh or texture file paths.
local G = {}
G.Tag = "PoisonStationVFX"
G.Radius = 0.048
-- Re-measured from SightGlass_Empty: Y .324707..549805, X radius .059326,
-- Z radius .052002. Leave a small gap from the glass and both metal collars.
G.TankBottom = Vector3.new(0.341308594, 0.328, 0.050781146)
G.TankHeight = 0.216
G.TankRadius = 0.047
G.TankRadiusX = 0.054
G.Inlets = {
	Left = Vector3.new(-0.494783203, 0.217041023, 0.1167),
	Right = Vector3.new(0.495759766, 0.19897461, 0.04809561),
}
G.Cuts = {
	Vector3.new(0, 0, 0), Vector3.new(0.55, 0, 0),
	Vector3.new(0.78, 0, 0.23), Vector3.new(0.78, 0, 0.51),
	Vector3.new(0.84736544, 0, 0.67263460), Vector3.new(1.10192394, 0, 0.92719305),
	Vector3.new(1.16928947, 0, 1.08982766), Vector3.new(1.16928947, 0, 1.73982763),
}
G.CutRings = { 1, 12, 24, 30, 36, 44, 50, 63 }
G.CutAxes = {
	Vector3.xAxis, Vector3.xAxis, Vector3.zAxis, Vector3.zAxis,
	Vector3.new(1, 0, 1).Unit, Vector3.new(1, 0, 1).Unit, Vector3.zAxis, Vector3.zAxis,
}
G.CurveHandles = { 0, 4 / 3 * math.tan(math.pi / 8) * 0.23, 0,
	4 / 3 * math.tan(math.pi / 16) * 0.23, 0, 4 / 3 * math.tan(math.pi / 16) * 0.23, 0 }

function G.nameMatches(name, expected)
	return name == expected or name:sub(1, #expected + 1) == expected .. "_"
		or name:sub(1, #expected + 1) == expected .. "."
end

function G.findPart(model, name)
	for _, item in ipairs(model:GetDescendants()) do
		if G.nameMatches(item.Name, name) then
			if item:IsA("BasePart") then return item end
			local mesh = item:FindFirstChildWhichIsA("BasePart", true)
			if mesh then return mesh end
		end
	end
	return nil
end

function G.getReferences(model)
	local refs = {}
	for _, side in ipairs({ "Left", "Right" }) do
		refs[side] = {}
		for i = 0, 7 do
			local part = G.findPart(model, side .. "_MetalCoupling_" .. string.format("%02d", i))
			if not part then return nil, "Waiting for " .. side .. " coupling " .. i end
			refs[side][i + 1] = part
		end
	end
	refs.Tank = G.findPart(model, "SightGlass_Empty")
	if not refs.Tank then return nil, "Waiting for SightGlass_Empty" end
	return refs
end

function G.frame(refs)
	local p0, p1 = refs.Left[1].Position, refs.Left[2].Position
	local dx = p0 - p1
	local dz = refs.Left[8].Position - refs.Left[7].Position
	if dx.Magnitude < 0.00001 or dz.Magnitude < 0.00001 then return nil end
	local x, z = dx.Unit, dz.Unit
	if math.abs(x:Dot(z)) > 0.02 then return nil end
	local up = z:Cross(x).Unit
	z = x:Cross(up).Unit
	local scale = dx.Magnitude / 0.55
	local basis = CFrame.fromMatrix(Vector3.zero, x, up, z)
	local origin = p0 - basis:VectorToWorldSpace(G.Inlets.Left * scale)
	return CFrame.fromMatrix(origin, x, up, z), scale
end

function G.validate(refs)
	local frame, scale = G.frame(refs)
	if not frame then return false, "Pipe axes are not perpendicular" end
	for side, inlet in pairs(G.Inlets) do
		local sign = side == "Left" and -1 or 1
		for i, cut in ipairs(G.Cuts) do
			local expected = frame:PointToWorldSpace((inlet + Vector3.new(cut.X * sign, 0, cut.Z)) * scale)
			if (refs[side][i].Position - expected).Magnitude > scale * 0.009 then
				return false, "Coupling positions changed: " .. side .. " " .. i
			end
		end
	end
	return true
end

function G.branch(side)
	local points, lengths = { Vector3.zero }, { 0 }
	local pos, heading = Vector3.zero, 0
	local function append(p)
		lengths[#lengths + 1] = lengths[#lengths] + (p - points[#points]).Magnitude
		points[#points + 1] = p
	end
	local function straight(length)
		local start = pos
		local dir = Vector3.new(math.cos(heading), 0, math.sin(heading))
		local count = math.max(2, math.ceil(length / 0.05))
		for i = 1, count do append(start + dir * length * i / count) end
		pos = points[#points]
	end
	local function bend(degrees)
		local angle, radius = math.rad(degrees), 0.23
		local sign = angle > 0 and 1 or -1
		local center = pos + Vector3.new(-math.sin(heading), 0, math.cos(heading)) * sign * radius
		local delta = pos - center
		local count = math.max(6, math.ceil(math.abs(degrees) / 7.5))
		for i = 1, count do
			local a = angle * i / count
			append(center + Vector3.new(delta.X * math.cos(a) - delta.Z * math.sin(a), 0,
				delta.X * math.sin(a) + delta.Z * math.cos(a)))
		end
		pos, heading = points[#points], heading + angle
	end
	straight(0.55); bend(90); straight(0.28); bend(-45); straight(0.36); bend(45); straight(0.65)
	local sign = side == "Left" and -1 or 1
	for i, p in ipairs(points) do points[i] = G.Inlets[side] + Vector3.new(sign * p.X, 0, p.Z) end
	return { points = points, lengths = lengths, length = lengths[#lengths] }
end

function G.sample(path, distance)
	distance = math.clamp(distance, 0, path.length)
	for i = 2, #path.points do
		if path.lengths[i] >= distance then
			local t = (distance - path.lengths[i - 1]) / (path.lengths[i] - path.lengths[i - 1])
			return path.points[i - 1]:Lerp(path.points[i], t)
		end
	end
	return path.points[#path.points]
end

-- Positive solution to y(t)=surfaceY; used by ribbons and droplet lifetimes alike.
function G.fallTime(height, verticalSpeed, gravity)
	return (verticalSpeed + math.sqrt(verticalSpeed * verticalSpeed + 2 * gravity * math.max(0, height))) / gravity
end

return G
