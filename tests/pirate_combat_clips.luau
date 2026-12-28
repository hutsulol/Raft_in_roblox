-- ./bin/lune.exe run tests/pirate_combat_clips.luau
local fs, luau = require("@lune/fs"), require("@lune/luau")
local R = require("@lune/roblox")
local CFrame, Vector3 = R.CFrame, R.Vector3
local data = require("../src/ReplicatedStorage/PirateCombatClips")
local preview = require("@lune/serde").decode("json", fs.readFile("tools/pirate_anims/preview.json"))
local player = fs.readFile("src/ReplicatedStorage/CrewClips.lua")
local joints = luau.load("return " .. assert(player:match("local STD_R6 = (%b{})")), { environment = { CFrame = CFrame } })()
local motors = { Torso = "RootJoint", Head = "Neck", ["Left Arm"] = "Left Shoulder", ["Right Arm"] = "Right Shoulder",
	["Left Leg"] = "Left Hip", ["Right Leg"] = "Right Hip" }
local parts = { "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }
local loops = { RifleIdle = 3, RifleWalk = .6, RifleRun = .46, SabreGuard = 2, Suppressed = 1.2, WoundedWalk = .84, SearchLook = 4 }
local once = { RifleShoot = .35, DodgeL = .7, DodgeR = .7, DiveCover = .8, ThrowBomb = 1.4, SignalFlank = 1.1,
	SignalAdvance = 1, SignalHold = .9, ShoutAlert = 1.2, Spot = .8, Feint_Sabre = .7, Taunt_Sabre = 1.6,
	Parry_Sabre = .5, HitFront = .45, HitBack = .45, Stagger = 1 }
-- Скорость по X/Z и доля цикла в опоре.
local gait = { RifleWalk = { 0, -10, .5 }, RifleRun = { 0, -16, .35 }, WoundedWalk = { 0, -6, .5 },
	StrafeL = { -9, 0, .39 }, StrafeR = { 9, 0, .39 }, BackStep = { 0, 8, .5 },
	CrouchWalk = { 0, -7, .5 }, SprintLow = { 0, -18, .3 }, SearchWalk = { 0, -8, .5 } }
for _, weapon in { "_Pistol", "_Rifle", "_Sabre" } do
	for name, length in { CoverIdle = 3, StrafeL = .46, StrafeR = .46, BackStep = .62, CrouchWalk = .72,
		SprintLow = .44, SearchWalk = .7 } do
		loops[name .. weapon] = length
	end
	if weapon ~= "_Sabre" then
		loops["Aim" .. weapon], loops["PeekL" .. weapon], loops["PeekR" .. weapon] = 2, 1.6, 1.6
		once["BlindFire" .. weapon], once["Reload" .. weapon] = .8, if weapon == "_Pistol" then 1.8 else 2.2
	end
end
local expectedMarks = { ThrowBomb = "release", BlindFire_Pistol = "hit", BlindFire_Rifle = "hit" }

-- Настоящий load() с часами вместо ожидания Rojo. Проверяем и старую копию без боевого модуля.
local function checkLoad(arrival, library)
	local now = 0
	local base = { clips = { PistolIdle = { loop = true, length = 1, keys = {} } } }
	local storage = {}
	function storage:FindFirstChild(name)
		if name == "PirateCrewClips" or (name == "PirateCombatClips" and now >= arrival) then
			return { Name = name, IsA = function(_, class) return class == "ModuleScript" end }
		end
	end
	local env = {
		CFrame = CFrame, warn = error, print = function() end,
		game = { GetService = function(_, name)
			return if name == "RunService" then { IsServer = function() return true end } else storage
		end },
		require = function(mod) return if mod.Name == "PirateCrewClips" then library or base else data end,
		os = { clock = function() return now end },
		task = { wait = function(dt) now += dt assert(now <= 10) end },
	}
	local crew = luau.load(player, { environment = env })()
	assert(crew.has("PistolIdle") and now == math.min(10, arrival))
	for name in data.clips do assert(crew.has(name) == (arrival <= 10), name) end
	return crew
end
checkLoad(.5)
checkLoad(math.huge)

local function checked(v, label)
	assert(#v == 12, label)
	for _, x in v do assert(math.abs(x) < math.huge, label) end
	local cf = CFrame.new(table.unpack(v))
	local x, y, z = cf.XVector, cf.YVector, cf.ZVector
	assert(math.abs(x.Magnitude - 1) < .00004 and math.abs(y.Magnitude - 1) < .00004
		and math.abs(x:Dot(y)) < .00004 and (x:Cross(y) - z).Magnitude < .00004, label)
	return cf
end

local function worldPose(p)
	local world = {}
	for _, part in parts do
		local j = joints[motors[part]]
		world[part] = (world.Torso or CFrame.identity) * j[1] * p[part] * j[2]:Inverse()
	end
	return world
end

local function sample(keys, t)
	local a, b = keys[1], keys[2]
	for i = 2, #keys do
		a, b = keys[i - 1], keys[i]
		if t <= b.t then break end
	end
	local alpha = math.clamp((t - a.t) / (b.t - a.t), 0, 1)
	local p = {}
	for _, part in parts do
		p[part] = a.p[part]:Lerp(b.p[part], alpha)
	end
	return worldPose(p)
end

local worst = {}
local function measure(metric, value, label)
	if not worst[metric] or value > worst[metric][1] then worst[metric] = { value, label } end
end
local down = Vector3.new(0, -1, 0)
local function ground(cf)
	return cf.Y - math.abs(cf.YVector.Y) - .5 * (math.abs(cf.XVector.Y) + math.abs(cf.ZVector.Y))
end
local function horizontal(p)
	return Vector3.new(p.X, 0, p.Z)
end

-- Насколько ось руки входит внутрь расширенного на радиус руки корпуса.
local function penetration(torso, arm)
	local localArm = torso:ToObjectSpace(arm)
	local depth = 0
	for i = -10, 10 do
		local p = localArm * Vector3.new(0, i / 10, 0)
		local d = Vector3.new(math.max(0, math.abs(p.X) - 1), math.max(0, math.abs(p.Y) - 1), math.max(0, math.abs(p.Z) - .5))
		depth = math.max(depth, .5 - d.Magnitude)
	end
	return depth
end
local marine = { Aim_Rifle = true, RifleShoot = true, Reload_Rifle = true, RifleWalk = true,
	StrafeL_Rifle = true, StrafeR_Rifle = true }
local grip
local count = 0
local function check(name, length, loop)
	local clip = assert(data.clips[name], name)
	count += 1
	assert(clip.length == length and clip.loop == loop and #clip.keys >= 2 and #clip.keys <= 24, name)
	assert(clip.keys[1].t == 0 and clip.keys[#clip.keys].t == length, name)
	local mark = expectedMarks[name]
	if mark then assert(clip.marks and clip.marks[mark], name) end
	for _, t in clip.marks or {} do assert(t > 0 and t < length, name) end
	local keys = {}
	for i, k in clip.keys do
		assert(i == 1 or k.t > keys[i-1].t, name)
		local p = {}
		for _, part in parts do
			p[part] = checked(k.p[part], name .. part)
			if loop and i == #clip.keys then
				for j, v in k.p[part] do assert(v == clip.keys[1].p[part][j], name .. part) end
			end
		end
		keys[i] = { t = k.t, p = p }
	end
	local frames = preview.clips[name].frames
	if mark then
		local at = sample(keys, clip.marks[mark])
		local hand = (if mark == "release" then at["Left Arm"] else at["Right Arm"]) * down
		assert(hand.Y > at.Head.Y + .5, name .. " — рука ниже головы в момент события")
	end
	assert(#frames == 8, name)
	for j, frame in frames do
		assert(math.abs(frame.t - (j-1)*length/(if loop then 8 else 7)) < .000006, name)
		local pose = sample(keys, frame.t)
		for _, part in parts do
			local p, q = pose[part], checked(frame.p[part], name .. part)
			measure("preview", math.max((p.Position-q.Position).Magnitude, (p.XVector-q.XVector).Magnitude,
				(p.YVector-q.YVector).Magnitude, (p.ZVector-q.ZVector).Magnitude), name .. part)
		end
	end
	local motion = gait[name:match("^[^_]+")]
	local dodge = name:match("^Dodge")
	local first, prev = sample(keys, 0), nil
	if dodge then
		local dir = if name == "DodgeL" then -1 else 1
		local air, land = sample(keys, .31), sample(keys, .57)
		assert(-dir * air.Torso.XVector.Y > .4 and dir * air.Torso.X > .2, name)
		assert(land.Torso.Y < air.Torso.Y - .4 and sample(keys, length).Torso.Y > land.Torso.Y + .5, name)
		for _, leg in { "Left Leg", "Right Leg" } do
			assert(ground(air[leg]) > -2.55 and math.abs(ground(land[leg])+3) < .04, name)
		end
	elseif name == "BlindFire_Rifle" then
		local raised = sample(keys, clip.marks.hit)
		assert(raised.Torso.XVector.Y - first.Torso.XVector.Y > .15, name)
		local function recoil(t)
			local p = sample(keys, t)
			for _, arm in { "Left Arm", "Right Arm" } do
				assert((p[arm]*down).Y > p.Head.Y + .5, name)
			end
			return (p["Right Arm"]*down).Z
		end
		for _, t in { .364, .473, .582 } do
			local pulse = recoil(t) - math.max(recoil(t-.037), recoil(t+.055))
			assert(pulse > .09, name .. " " .. pulse)
			print(("отдача %.3f с %.4f"):format(t, pulse))
		end
	end
	local stance = {}
	-- Контакт и пересечения проверяем вчетверо чаще, чем скачки между кадрами 30 Гц.
	for i = 0, math.ceil(length * 120) do
		local t = math.min(i/120, length)
		local u = t / length
		local pose = sample(keys, t)
		local label = ("%s %.4f "):format(name, t)
		if i % 4 == 0 or t == length then
			if prev then
				for _, part in parts do
					local a, b = prev[part], pose[part]
					measure("jump", (a.Position-b.Position).Magnitude, label .. part)
					local rel = a:ToObjectSpace(b)
					local angle = math.acos(math.clamp((rel.XVector.X + rel.YVector.Y + rel.ZVector.Z - 1)/2, -1, 1))
					measure("angle", math.deg(angle), label .. part)
					if dodge then measure("dodgeAngle", math.deg(angle), label .. part) end
				end
			end
			prev = pose
		end
		if dodge then
			assert(pose.Torso.YVector.Y > .65 and pose.Torso.Y < .05, label)
		elseif name == "BlindFire_Rifle" then
			assert(pose.Head.Y < first.Head.Y + .04 and pose.Head.LookVector.Y < -.18, label)
		end
		for j, side in { "Left", "Right" } do
			local leg, arm = side .. " Leg", side .. " Arm"
			local cf = pose[leg]
			local foot = cf * down
			local floor = ground(cf)
			measure("sink", -3-floor, label .. leg)
			measure("arm", penetration(pose.Torso, pose[arm]), label .. arm)
			if motion then
				local elapsed = (u + (j-1)*.5)%1
				if elapsed <= motion[3] then
					local planted = horizontal(foot) + Vector3.new(motion[1], 0, motion[2]) * (elapsed * length)
					stance[j] = stance[j] or planted
					measure("travel", (planted-stance[j]).Magnitude, label .. leg)
					measure("float", floor+3, label .. leg)
				end
			elseif not dodge or u <= .12 or u >= .82 then
				measure("slide", horizontal(foot-first[leg]*down).Magnitude, label .. leg)
				if dodge then measure("dodgeSlide", horizontal(foot-first[leg]*down).Magnitude, label .. leg) end
				for _, x in { -.5, .5 } do
					for _, z in { -.5, .5 } do
						local corner = Vector3.new(x, -1, z)
						measure("corner", horizontal(cf*corner-first[leg]*corner).Magnitude, label .. leg)
					end
				end
				measure("float", floor+3, label .. leg)
			end
		end
		if name:find("Rifle") then
			local delta = pose["Left Arm"]*down - pose["Right Arm"]*down
			measure("grip", math.abs(delta.Magnitude - 1.3), label)
			measure("front", math.abs(delta.Z + 1.3), label)
			if marine[name] then
				local right = pose["Right Arm"]
				grip = grip or right
				measure("handguard", (delta - Vector3.new(0,0,-1.3)).Magnitude, label)
				measure("wrist", math.max((grip.XVector-right.XVector).Magnitude,
					(grip.YVector-right.YVector).Magnitude, (grip.ZVector-right.ZVector).Magnitude), label)
			end
		end
	end
end

assert(data.fps == 30 and preview.fps == 30)
for name, length in loops do check(name, length, true) end
for name, length in once do check(name, length, false) end
for name in data.clips do assert(loops[name] or once[name], name) end

local defs = require("../src/ReplicatedStorage/PirateIslandDefs")
local anim = defs.ANIM
local legacy = luau.load(fs.readFile("src/ReplicatedStorage/PirateCrewClips.lua"), {
	environment = { CFrame = CFrame, script = { Parent = { FindFirstChild = function() end } } },
})()
local crew = checkLoad(0, legacy)
local function distance(a, b)
	local d = 0
	for _, part in parts do d = math.max(d, (a[part].Position-b[part].Position).Magnitude) end
	return d
end
local function endpoint(key)
	local p = {}
	for _, part in parts do p[part] = CFrame.new(table.unpack(key.p[part])) end
	return worldPose(p)
end

-- Разовые клипы возвращаются к нулевой фазе цикла. Reload накладывается на текущую.
local function transition(from, to)
	local a, b = data.clips[from] or legacy.clips[from], data.clips[to] or legacy.clips[to]
	local start = endpoint(b.keys[1])
	local gap = distance(endpoint(a.keys[#a.keys]), start)
	local list = {}
	for _, motor in motors do
		table.insert(list, { Name = motor, IsA = function(_, class) return class == "Motor6D" end,
			IsDescendantOf = function() return true end, Transform = CFrame.identity })
	end
	local actor = crew.attach({ Name = "Pirate", GetDescendants = function() return list end,
		GetAttribute = function() end })
	local function step(dt)
		actor:step(dt)
		local p = {}
		for part, motor in actor.motors do p[part] = motor.Transform end
		return worldPose(p)
	end
	local dt = 1/data.fps
	local function frames(n)
		local pose
		for _ = 1, n do
			pose = step(dt)
			if from == "Reload_Rifle" and actor.ovClip then
				local delta = pose["Left Arm"]*down - pose["Right Arm"]*down
				measure("overlay", (delta - Vector3.new(0,0,-1.3)).Magnitude, from)
			end
		end
		return pose
	end
	local before
	if a.loop then
		actor:play(from)
		before = frames(math.round((if from:match("^Aim") then defs.COMBAT.aimTime else a.length)*data.fps))
		if b.loop then actor:play(to) else actor:once(to) end
	else
		actor:play(to)
		frames(12)
		if from:match("^Reload") then
			actor:overlay(from, { ["Left Arm"] = true, ["Right Arm"] = true, Head = true })
		else
			actor:once(from)
		end
		before = frames(math.ceil(a.length*data.fps)-1)
	end
	local jump = distance(before, step(dt+1e-7))
	local label = from .. " -> " .. to
	print(("%s  позы %.4f  кадр %.4f"):format(label, gap, jump))
	-- В старом SabreChase левая нога уже в воздухе. Даже верхняя граница
	-- высоты центра опорного блока ниже неё больше чем на полстуда.
	if (to == anim.melee.run or to == anim.melee.run .. "_Lean") and start["Left Leg"].Y > -3 + math.sqrt(1.5) + .5 then
		measure("chase", gap, label)
	else
		measure("seam", gap, label)
	end
	measure("transition", jump, label)
end
for _, weapon in { "_Pistol", "_Rifle" } do
	local aim, cover = "Aim" .. weapon, "CoverIdle" .. weapon
	local shot = if weapon == "_Pistol" then anim.ranged.attack else "RifleShoot"
	transition(aim, shot)
	transition(shot, aim)
	transition("Reload" .. weapon, aim)
	for _, peek in { "PeekL" .. weapon, "PeekR" .. weapon } do
		transition(cover, peek)
		transition(peek, cover)
	end
end
for _, dodge in { "DodgeL", "DodgeR" } do
	transition(dodge, anim.ranged.run)
	transition(dodge, "RifleRun")
	transition(dodge, anim.melee.run)
	transition(dodge, anim.melee.run .. "_Lean")
	for _, weapon in { "_Pistol", "_Sabre", "_Rifle" } do
		transition(dodge, "SprintLow" .. weapon)
	end
end
for _, idle in { anim.ranged.idle, anim.melee.idle, "RifleIdle", "SabreGuard" } do transition("Stagger", idle) end

for metric, record in worst do print(("%s %.6f (%s)"):format(metric, record[1], record[2])) end
local limits = { slide = .15, corner = .15, sink = .12, float = .06, jump = .85, angle = 42, arm = .3,
	dodgeAngle = 25, dodgeSlide = .03, handguard = .02, wrist = .002, overlay = .05, seam = .5, transition = .5,
	travel = .04, grip = .06, front = .30, preview = .0002 }
for metric, limit in limits do assert(worst[metric][1] < limit, metric .. " " .. worst[metric][2]) end
print(("OK %d клипов"):format(count))

