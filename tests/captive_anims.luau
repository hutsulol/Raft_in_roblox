-- Проверка на суставах пленного и деталях настоящего чемодана.
local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, CF = R.Vector3.new, R.CFrame
local transforms = {}
R.implementProperty("Motor6D", "Pose", function(j) return transforms[j] or CF.new() end, function(j, v) transforms[j] = v end)
local function load(name)
	local code = fs.readFile("src/ReplicatedStorage/" .. name .. ".lua"):gsub("%.Transform", ".Pose")
	return luau.load(code, { environment = R, debugName = name })()
end
local Scene, Case, Rig = load("CaptiveScene"), load("CaptiveSuitcase"), load("FishingRig")
local man = R.deserializeModel(fs.readFile("assets/models/MarineModels.rbxm"))[1].Captive
local rig, case = assert(Rig.attach(man)), Case.build()
local joints, parts = {}, case:GetChildren()
for _, j in man:GetDescendants() do
	if j:IsA("Motor6D") then table.insert(joints, j) end
end
local function solve(root)
	local w = { HumanoidRootPart = root }
	for _ = 1, 2 do
		for _, j in joints do
			if w[j.Part0.Name] then w[j.Part1.Name] = w[j.Part0.Name] * j.C0 * j.Pose * j.C1:Inverse() end
		end
	end
	return w
end

local function box(cf, size)
	return { cf = cf, r = size / 2, cf.RightVector, cf.UpVector, cf.ZVector }
end
local function radius(b, n)
	return math.abs(b[1]:Dot(n)) * b.r.X + math.abs(b[2]:Dot(n)) * b.r.Y + math.abs(b[3]:Dot(n)) * b.r.Z
end
-- Глубина пересечения двух ориентированных коробок по разделяющим осям.
local function overlap(a, b)
	local delta = b.cf.Position - a.cf.Position
	if delta.Magnitude > a.r.Magnitude + b.r.Magnitude then return 0 end
	local depth = math.huge
	local function axis(n)
		depth = math.min(depth, radius(a, n) + radius(b, n) - math.abs(delta:Dot(n)))
		return depth <= 0
	end
	for i = 1, 3 do
		if axis(a[i]) or axis(b[i]) then return 0 end
		for j = 1, 3 do
			local n = a[i]:Cross(b[j])
			if n.Magnitude > 1e-5 and axis(n.Unit) then return 0 end
		end
	end
	return depth
end
local function distance(p, b)
	local q = b.cf:PointToObjectSpace(p)
	return V(math.max(0, math.abs(q.X) - b.r.X), math.max(0, math.abs(q.Y) - b.r.Y), math.max(0, math.abs(q.Z) - b.r.Z)).Magnitude
end
local function turn(a, b)
	local _, angle = a:ToObjectSpace(b):ToAxisAngle()
	return math.deg(math.abs(angle))
end
local function equal(a, b)
	for k, x in a do assert(math.abs(x - b[k]) < 1e-5, k) end
end
local stand = Scene.walk(Scene.WALK)
equal(stand, Scene.talk(0))
equal(Scene.talk(12), Scene.unpack(0))
for i = 1, 3 do
	equal(Scene.talk(1.3, i), Scene.talk((i - 1) * 4 + 1.3))
	equal(Scene.talk(4, i), stand)
end
assert(Scene.talk(1.2).lz > 20 and Scene.talk(5.3).hy > 15 and Scene.talk(9.8).rz > 15)
local _, distanceLeft = Scene.walk(0)
assert(math.abs(distanceLeft - (Scene.WALK - .35) * Scene.SPEED) < 1e-5)

-- Группы определяем по движению модели, включая ремни и латунные уголки.
local lid, closed = {}, {}
Case.pose(case, CF.new(), 0, 0)
for _, p in parts do closed[p] = p.CFrame end
Case.pose(case, CF.new(), 1, 0)
for _, p in parts do lid[p] = (closed[p].Position - p.CFrame.Position).Magnitude > .001 end

local path = require("@lune/process").args[1]
local frames = {}
local steps = { { "walk", Scene.WALK }, { "talk", 12 }, { "unpack", Scene.UNPACK } }
local up = V(0, 1, 0)
local function horizontal(v)
	return V(v.X, 0, v.Z).Magnitude
end
local function run(dt)
	table.clear(transforms)
	local peaks, where, prev, old = {}, {}, nil, {}
	local at, anchor, which, lastLeft, lastPoint
	local function measure(k, n, detail)
		if n > (peaks[k] or -1) then peaks[k], where[k] = n, at .. " " .. (detail or "") end
	end
	for _, step in steps do
		local phase = step[1]
		local prevDown, prevOpen, prevOut = 0, 0, 0
		for frame = 0, math.round(step[2] * 30) do
			local t = frame / 30
			at = ("%s %.3f"):format(phase, t)
			local v, left, down, open, out = nil, 0, 0, 0, 0
			if phase == "walk" then v, left = Scene.walk(t)
			elseif phase == "talk" then v = Scene.talk(t)
			else v, down, open, out = Scene.unpack(t) end
			assert(down >= prevDown and open >= prevOpen and out >= prevOut and down <= 1 and open <= 1 and out <= 1)
			assert((open == 0 or down == 1) and (out == 0 or open == 1))
			prevDown, prevOpen, prevOut = down, open, out
			rig:apply(v, dt)
			local w = solve(CF.new(0, 3, left))
			local grip = w["Right Arm"] * V(0, -1.1, 0)
			local carry = CF.new(grip) * CF.Angles(0, math.pi / 2, 0) * CF.Angles(math.pi / 2, 0, 0) * CF.new(0, -.36, 1.03)
			Case.pose(case, carry:Lerp(Scene.CASE, down), open, out)
			if phase == "walk" then
				local pair = math.min(3, math.floor(t / .58))
				local right = t - pair * .58 < .27
				local index = 2 * pair + (right and 0 or 1)
				local leg = w[right and "Right Leg" or "Left Leg"]
				-- При перекате меняется ребро опоры, мировая точка на палубе сохраняется.
				local edge = leg.ZVector.Y < 0 and .5 or -.5
				local point = leg * V(right and .5 or -.5, -1, edge) - V(0, 0, edge)
				if index == which then
					measure("strideDrift", horizontal(point - anchor))
					measure("strideFrame", horizontal(point - lastPoint))
					if t >= .2 and point.Y < .01 and lastPoint.Y < .01 then
						measure("loadedFrame", horizontal(point - lastPoint))
					end
				else
					anchor, which = point, index
				end
				lastPoint = point
				if lastLeft then
					assert(lastLeft >= left)
					measure("advance", lastLeft - left)
				end
				lastLeft = left
			end
			local torso = box(w.Torso, man.Torso.Size)
			local limbs, palms, gaps = {}, {}, {}
			for name, cf in w do
				if prev then
					measure("turn", turn(prev[name], cf), name)
					measure("jointTurn", turn(prev.Torso:ToObjectSpace(prev[name]), w.Torso:ToObjectSpace(cf)), name)
				end
				local leg = name:find("Leg")
				if leg or name:find("Arm") then
					local b = box(cf, man[name].Size)
					limbs[name] = b
					measure("head", overlap(b, box(w.Head, man.Head.Size)), name)
					-- Коробки у оси сустава заходят друг в друга даже при обычном шаге.
					-- Отдельно проверяем ось конечности и полную ширину её дальнего конца.
					measure(leg and "hip" or "shoulder", overlap(b, torso), name)
					local tip = box(cf * CF.new(0, -.75, 0), V(1, .5, 1))
					measure("tipTorso", overlap(tip, torso), name)
					measure("axisTorso", overlap(box(cf * CF.new(0, -.5, 0), V(.1, 1, .1)), torso), name)
					if leg then
						measure("sink", radius(b, up) - cf.Y, name)
						if phase == "talk" or (phase == "unpack" and t <= 1.52) then
							local foot = cf * V(0, -1, 0)
							measure("standing", horizontal(foot - V(name == "Left Leg" and -.5 or .5, 0, 0)), name)
						elseif phase == "unpack" and t >= 2.4 then
							measure("kneeling", horizontal(cf.Position - V(name == "Left Leg" and -.4 or .6, 0, .14)), name)
						end
					else
						palms[name], gaps[name] = cf * V(0, -1, 0), math.huge
					end
				end
			end
			local holding = phase == "unpack" and t >= 2.34 and t <= 3.39
			local head = box(w.Head, man.Head.Size)
			local forearm = box(w["Right Arm"] * CF.new(0, .1, 0), V(1, 1.8, 1))
			for i, p in parts do
				local b = box(p.CFrame, p.Size)
				measure("caseSink", radius(b, up) - b.cf.Y, p.Name)
				for name, l in limbs do
					local depth = overlap(l, b)
					if name == "Right Arm" and down < 1 then
						measure("hand", depth, p.Name)
						if not p.Name:find("^Grip") and not p.Name:find("^Handle") then
							measure("trim", depth, p.Name)
						end
						if p.Name:match("^Front") or p.Name:match("^Side") or p.Name:match("^Top") or p.Name:match("^Back") then
							measure("shell", depth, p.Name)
						end
						measure("caseBody", overlap(forearm, b), p.Name)
					else
						measure("caseBody", depth, name .. " " .. p.Name)
					end
				end
				measure("caseBody", overlap(torso, b), p.Name)
				measure("headCase", overlap(head, b), p.Name)
				if down == 0 and p.Name:match("^Handle") then measure("carry", (grip - b.cf.Position).Magnitude) end
				if holding and lid[p] then
					for name, pos in palms do gaps[name] = math.min(gaps[name], distance(pos, b)) end
				end
				if old[i] then measure("caseTurn", turn(old[i], b.cf), p.Name) end
				old[i] = b.cf
			end
			if holding then
				for name, gap in gaps do measure("lid " .. name, gap) end
			end
			prev = w
			if path and dt < 1 then
				local f = { phase, t, {} }
				local function add(name, cf, s, color)
					table.insert(f[3], { name, { cf:GetComponents() }, { s.X, s.Y, s.Z }, { color.R, color.G, color.B } })
				end
				for name, cf in w do if name ~= "HumanoidRootPart" then add(name, cf, man[name].Size, man[name].Color) end end
				for _, p in parts do add(p.Name, p.CFrame, p.Size, p.Color) end
				table.insert(frames, f)
			end
		end
		if phase == "unpack" then assert(prevDown == 1 and prevOpen == 1 and prevOut == 1) end
	end
	print(dt == 10 and "Цели" or "FishingRig, 30 кадров/с")
	for k, n in peaks do print(k, ("%.5f"):format(n), where[k]) end
	return peaks
end
local raw, live = run(10), run(1/30)
for _, p in { raw, live } do
	assert(p.sink <= .1 and p.caseSink <= .001, "проход сквозь палубу")
	assert(p.carry <= .25 and p["lid Left Arm"] <= .25 and p["lid Right Arm"] <= .25, "потерян контакт")
	assert(math.max(p.turn, p.caseTurn, p.jointTurn) <= 25, "скачок угла")
	assert(math.max(p.axisTorso, p.tipTorso, p.caseBody, p.headCase, p.shell) < .001, "пересечение")
	assert(p.trim < .1 and p.hand < .15, "глубокий захват фурнитуры")
	assert(p.advance < .21, "рывок корня")
end
assert(math.max(raw.strideDrift, raw.standing, raw.kneeling) < .0001, "сдвиг опоры")
assert(live.loadedFrame < .01 and live.standing < .02 and live.kneeling < .002, "дрейф после сглаживания")

-- Клиент может сразу перейти к распаковке на любом кадре реплики.
-- Измеряем этот стык отдельно от полных реплик.
local function interruption()
	local worst, when = 0, 0
	table.clear(transforms)
	for i = 0, 360 do
		local pose = Scene.talk(i / 30)
		equal(pose, Scene.unpack(0))
		rig:apply(pose, 1/30)
		local saved = table.clone(transforms)
		local a = solve(CF.new(0, 3, 0))
		for frame = 0, 12 do
			rig:apply(Scene.unpack(frame / 30), 1/30)
			local b = solve(CF.new(0, 3, 0))
			for name, cf in a do
				local angle = turn(cf, b[name])
				if angle > worst then worst, when = angle, i / 30 end
			end
			a = b
		end
		transforms = saved
	end
	assert(worst <= 25)
	print(("Прерывание на %.2f с, поворот %.2f°"):format(when, worst))
end
interruption()

print("OK")
if path then fs.writeFile(path, require("@lune/serde").encode("json", frames)) end
