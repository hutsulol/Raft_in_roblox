-- Место и позы пассажира. Координаты в системе катера, нос вдоль -Z.
local Civilian = {}

local function extent(cf, size)
	local a, b, c = cf.RightVector, cf.UpVector, cf.LookVector
	local function half(x, y, z)
		return (math.abs(x)*size.X + math.abs(y)*size.Y + math.abs(z)*size.Z) * .5
	end
	return Vector3.new(half(a.X,b.X,c.X), half(a.Y,b.Y,c.Y), half(a.Z,b.Z,c.Z))
end

function Civilian.position(spec, scale, posts, parts, hull)
	local anchor, center, bounds
	local reserved, obstacles = {}, {}
	for _, post in ipairs(posts) do
		if post.name == spec.anchor then anchor = post.standV end
		table.insert(reserved, post.standV)
		if post.seatV then table.insert(reserved, post.seatV) end
		for _, v in ipairs(post.fireV) do table.insert(reserved, v) end
		for _, v in ipairs(post.patrolV or {}) do table.insert(reserved, v) end
	end
	if not anchor then return nil end
	local goal = anchor + spec.offsetM * scale
	for _, e in ipairs(parts) do
		local p, cf = e.part, e.rel
		if p == hull then
			center, bounds = cf.Position, extent(cf, p.Size)
		elseif p.Transparency < .95 then
			local half = extent(cf, p.Size)
			local low, high = cf.Position - half, cf.Position + half
			if high.Y > goal.Y + .1 and low.Y < goal.Y + 5.2 then
				table.insert(obstacles, { low, high })
			end
		end
	end
	if not bounds then return nil end

	-- У ног уже, чем в плечах. Перед руками оставляем место для инструмента.
	local loader = spec.model == "Crew_loader"
	local function free(v, face)
		local across = face.X ~= 0
		if math.abs(v.X-center.X) + (across and 1.5 or 2.1) > bounds.X
			or math.abs(v.Z-center.Z) + (across and 2.1 or 1.5) > bounds.Z then return false end
		for _, other in ipairs(reserved) do
			if (other-v).Magnitude < 3.5 then return false end
		end
		for _, box in ipairs(obstacles) do
			local lo, hi = box[1], box[2]
			local width = hi.Y < v.Y + 1.9 and 1.05 or 2.05
			local reach = hi.Y < v.Y + 1.9 and .75 or 1.95
			local right = across and .75 or width
			local back = across and width or .75
			if v.X + (face.X > 0 and reach or right) > lo.X and v.X - (face.X < 0 and reach or right) < hi.X
				and v.Z + (face.Z > 0 and reach or back) > lo.Z and v.Z - (face.Z < 0 and reach or back) < hi.Z then
				return false
			end
		end
		return true
	end
	-- В узком проходе между ящиками грузчик может встать боком. Механик смотрит на корму.
	local faces = loader and { -Vector3.zAxis, Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis } or { Vector3.zAxis }
	local best, direction, distance = nil, nil, math.huge
	for _, face in ipairs(faces) do
		if free(goal, face) then return goal, face end
	end
	for x = -6, 6 do
		for z = -10, 10 do
			local d = x*x + z*z
			if d >= distance then continue end
			local v = goal + Vector3.new(x*.5, 0, z*.5)
			for _, face in ipairs(faces) do
				if free(v, face) then
					best, direction, distance = v, face, d
					break
				end
			end
		end
	end
	return best, direction
end

function Civilian.state(now, lastShot, defeated)
	if defeated then return "Surrender", "Sad" end
	if lastShot and now - lastShot < 5 then return "Cower", "Scared" end
	return "Work", now % 6 < 4 and "Focused" or "Idle"
end

-- У R6 плечи зеркальны, подъём вперёд идёт по локальной Z.
function Civilian.pose(loader, state, t)
	local rad, angles = math.rad, CFrame.Angles
	local wave = math.sin(t * math.pi)
	local left, right, head, inward = 0, 0, 0, 0
	local pose = { Torso = CFrame.identity, ["Left Leg"] = CFrame.identity, ["Right Leg"] = CFrame.identity }
	if state == "Surrender" then
		left, right, head = 165 + wave*2, 163 - wave*2, 15
	elseif state == "Cower" then
		local shake = math.sin(t*16)
		left, right, head, inward = 146 + shake*3, 144 - shake*3, 24, -23
		pose.Torso = CFrame.new(0, -.2, -.7) * angles(rad(25), 0, 0)
		pose["Left Leg"] = CFrame.new(-.18, .8, .08) * angles(0, 0, rad(-32))
		pose["Right Leg"] = CFrame.new(.18, .8, .08) * angles(0, 0, rad(18))
	else
		local work = math.clamp(math.min(t%6, 4-t%6)*3, 0, 1)
		head = 4 + work*(16 + 4*wave)
		if loader then
			left = 56 + work*(15 + 13*wave)
			right, inward = left + 4, 20
		else
			left, right, inward = 12 + work*29, 18 + work*(45 + 19*math.sin(t*7)), 14
		end
	end
	pose.Head = angles(rad(head), 0, 0)
	pose["Left Arm"] = angles(rad(inward), 0, rad(-left))
	pose["Right Arm"] = angles(rad(inward), 0, rad(right))
	return pose
end

return Civilian
