--[[
	Парная сцена «пират и связанный пленный». Обе роли лежат на ОДНОЙ шкале времени,
	поэтому удар и реакция, меч и запрокинутая голова всегда совпадают.

	Оси поз — как в StartCoveActorAnimation: X вправо, Y вверх, Z назад.
	Стойка пирата — IK по точкам стоп, поэтому стопы не скользят и стоят на земле.
	Точки «меч у горла» и «нога в рёбра» вычисляются из реальной геометрии ригов.
]]
local Scene = {}
Scene.Length = 42
Scene.ThroatTime = 19.4
Scene.KickTime = 27.3
Scene.Beats = {
	{ "Обход", 0 }, { "Путы", 10.8 }, { "Меч к горлу", 17.6 }, { "Пинок", 25.6 }, { "Станция", 28.2 }, { "Дозор", 37.6 },
}

local JOINTS = {
	Torso = "RootJoint", Head = "Neck", ["Left Arm"] = "Left Shoulder", ["Right Arm"] = "Right Shoulder",
	["Left Leg"] = "Left Hip", ["Right Leg"] = "Right Hip",
}
local rad, sin, cos, clamp = math.rad, math.sin, math.cos, math.clamp
local STRIDE = 0.62

local function E(p, y, r) return CFrame.fromEulerAnglesYXZ(rad(p), rad(y), rad(r)) end
local function aim(from, to)
	if to.Magnitude < 1e-4 then return CFrame.identity end
	local a, b = from.Unit, to.Unit
	local c = a:Cross(b)
	if c.Magnitude < 1e-5 then return CFrame.identity end
	return CFrame.fromAxisAngle(c.Unit, math.atan2(c.Magnitude, a:Dot(b)))
end
-- Поворот головы к цели; за спиной плавно гаснет, чтобы голова не перескакивала через затылок.
local function lookAngles(neck, target, maxYaw, minPitch, maxPitch, pitchBias)
	local v = neck:PointToObjectSpace(target)
	local a = math.deg(math.atan2(-v.X, -v.Z))
	local s = clamp((165 - math.abs(a)) / 55, 0, 1)
	s = s * s * (3 - 2 * s)
	local pitch = math.deg(math.atan2(v.Y, math.sqrt(v.X * v.X + v.Z * v.Z))) + pitchBias
	return clamp(pitch, minPitch, maxPitch) * s, clamp(a, -maxYaw, maxYaw) * s
end
local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function yawOf(look) return math.atan2(-look.X, -look.Z) end

------------------------------------------------------------------------
-- ПОЗЫ
------------------------------------------------------------------------
local PIRATE_BASE = {
	tP = 0, tY = 0, tR = 0, hP = 0, hY = 0, hR = 0, look = 0, laugh = 0,
	laP = 0, laY = 0, laR = -6, raP = 0, raY = 0, raR = 6, raT = 0, swingL = 1, swingR = 1,
	lfx = -0.56, lfz = 0.08, rfx = 0.56, rfz = -0.08, lik = 1, rik = 1, planted = 0, rlP = 0, rlY = 0, rlR = 0,
}
local CAPTIVE_BASE = {
	tP = 5, tY = 0, tR = 0, ox = 0, oy = 0, oz = 0, hP = -10, hY = 0, hR = 0, look = 0.8, shake = 0.15,
	hx = 0, hy = -0.22, hz = -2.15, hs = 0.25, rdx = 0, rdy = 0, rdz = 0, llP = 84, llY = -3, llR = 0, rlP = 84, rlY = 3, rlR = 0,
}
local function pose(base, t)
	local p = table.clone(base)
	for k, v in t do p[k] = v end
	return p
end
local function P(t) return pose(PIRATE_BASE, t) end
local function C(t) return pose(CAPTIVE_BASE, t) end

local PP = {
	carry = P { tP = -2, raP = 60, raY = -10, raR = 8, laR = -10, look = 0.25 },
	scanL = P { tP = -2, raP = 60, raY = -10, raR = 8, laP = -8, laR = -30, hY = 55, hP = 5 },
	scanR = P { tP = -2, tY = -8, raP = 60, raY = -10, raR = 8, laP = -8, laR = -30, hY = -55, hP = 3 },
	guard = P { tP = -5, raP = 11, raR = 9, laR = -7, look = 0.85 },
	notice = P { tP = -5, tY = 7, hP = -15, hR = 7, raP = 8, raT = -28, raR = 17, laP = -8, look = 0.8 },
	loom = P { tP = -21, tY = -13, tR = 4, hP = 1, hR = -12, laP = 46, laR = -18, raP = -21, raR = 19, raT = -42, look = 1, lfz = -0.24, rfz = 0.3 },
	challenge = P { tP = -12, tY = -8, hP = 8, hR = -5, laP = 25, laR = -28, raP = -8, raR = 21, raT = -30, look = 0.95, lfz = -0.24, rfz = 0.3 },
	-- Профильные позы Nano Banana, перенос на R6 (ноги 60%, руки 50%).
	-- На контакте угол оружия и ноги уточняет fit по фактическим размерам актёров.
	advance = P { tP = -4, tY = 5, raP = -28, raR = 16, raT = -49, laP = 14, laR = -12, look = 0.95 },
	throatReady = P { tP = -17.1, hP = -6, look = 1, lfz = 0.45, rfz = -0.5, tY = 8, raR = 18, raT = -24, laP = 17, laR = -10 },
	throat = P { tP = -5.8, hP = -1.6, look = 1, lfz = 0.45, rfz = -0.5, raP = 8, raR = 4, laP = -27, laR = -22, hR = -7 },
	press = P { tP = -5.8, hP = -9.5, look = 1, lfz = 0.45, rfz = -0.5, raR = 4, laP = 33.4, laR = -23, hR = 8 },
	sweep = P { tP = -10, hP = -4, look = 1, lfz = 0.45, rfz = -0.5, tY = -14, tR = 4, raP = 12.3, raR = 32, raT = -70, laP = 25, laR = -26 },
	trail = P { tP = -1.8, hP = -7.9, look = 1, tY = -9, raP = -40.8, raR = 22, raT = -95, laP = 17, laR = -16 },
	settle = P { tP = -1.8, hP = -3, look = 1, planted = 1, lfx = -0.39, lfz = 0.04, tY = -9, raP = -38.8, raR = 19, raT = -102, laP = 23, laR = -16, rfz = 0.38 },
	load = P { tP = -1.2, hP = -1.7, look = 1, planted = 1, lfx = -0.39, lfz = 0.04, tR = 5, tY = 10, raP = -18, raR = 24, raT = -109, laP = 52, laR = -23, rfz = 0.38 },
	kickWind = P { tP = -10.2, hP = -7, look = 1, planted = 1, lfx = -0.39, lfz = 0.04, tY = 21, tR = 8, raP = -31, raR = 30, raT = -116, laP = 68, laR = -17, rfz = 0.38, rik = 0, rlP = -20, rlR = 6 },
	kickHit = P { tP = 20, hP = -8.5, look = 1, planted = 1, lfx = -0.39, lfz = 0.04, tR = 2, tY = -8, raP = -44.9, raR = 24, raT = -123, laP = -4, laR = -43, rik = 0, rlP = 65.2 },
	kickFollow = P { tP = 14.8, hP = -8.5, look = 1, planted = 1, lfx = -0.39, lfz = 0.04, tR = 1, tY = -14, raP = -39.4, raR = 28, raT = -120, laP = -20, laR = -35, rfz = -0.45, rik = 0, rlP = 57.2 },
	plant = P { tP = -7.8, hP = -3.6, look = 1, planted = 1, lfx = -0.39, lfz = 0.04, tY = -9, tR = -3, raP = -20.6, raR = 17, raT = -106, laP = 20, laR = -27, rfz = -0.45 },
	turn = P { tP = 1, tY = 24, hY = 42, hP = 6, raP = -12, raR = 22, raT = -121, laP = 10, laR = -35, lfz = 0.12, rfz = -0.25 },
	signal = P { tP = -4, tY = 32, hY = 16, hP = 7, laP = 86, laY = 35, laR = -34, raP = -20, raR = 24, raT = -128, lfz = 0.12, rfz = -0.25 },
	warning = P { tP = -6, tY = 26, look = 1, hR = 7, laP = 79, laY = 33, laR = -35, raP = -12, raR = 19, raT = -126, lfz = 0.12, rfz = -0.25 },
}
-- Позы вне сцены: тревога, бой, смерть пирата и освобождение пленного.
PP.alarmRadio = P { tP = -4, raP = 8, raR = 14, laP = 150, laY = 0, laR = 38, hP = -4, hR = 12, look = 0, swingL = 0, laugh = 0.18 }
PP.combat = P { tP = -10, raP = 42, raY = 6, raR = 10, laP = 10, laR = -24, look = 0 }
PP.startle = P { tP = 16, tR = 2, hP = 12, raP = 48, raY = 10, raR = 30, laP = 62, laR = -40, look = 0, lfz = -0.35, rfz = 0.3 }
PP.searchHip = P { tP = -14, tY = 12, tR = -9, hP = -32, hY = 22, raP = 26, raR = 22, laP = -14, laY = 0, laR = 4, look = 0, laugh = 0.35, swingL = 0 }
PP.searchChest = P { tP = -7, tY = -8, tR = 3, hP = -24, hY = -6, raP = 30, raR = 20, laP = 58, laY = -38, laR = 14, look = 0, laugh = 0.35, swingL = 0 }
PP.walk = P { tP = -2, raP = 18, raY = -4, raR = 8, laR = -8, look = 0 }
PP.attack = P { tP = -24, tR = -4, raP = 92, raY = 10, raR = 2, laP = -12, laR = -32, look = 0, lfz = 0.5, rfz = -0.6 }
PP.dead = P { tP = 0, raP = 0, raR = 30, laP = 0, laR = -30, look = 0, lik = 0, rik = 0 }

local CP = {
	watch = C {},
	cower = C { tP = -7, hP = -25, hy = 0.18, hz = -1.95, look = 0.42, shake = 0.34 },
	knot = C { tP = -11, tY = 8, hP = -31, hY = -6, hx = 0.12, hy = 0.21, hz = -1.96, hs = 0.38, look = 0, shake = 0.08 },
	tug = C { tP = 1, tY = -7, tR = -4, hP = -34, hY = 9, hx = -0.35, hy = 0.68, hz = -1.34, hs = 0.46, look = 0, shake = 0.24 },
	startled = C { tP = 9, tR = -4, hP = -4, hR = 5, hy = 0.27, hz = -1.75, look = 1, shake = 0.29 },
	bow = C { tP = -13, hP = -36.2, hy = 0.41, hz = -1.95, look = 0, shake = 0.14, hR = 4 },
	dread = C { tP = -8, hP = -9.1, hy = 0.37, hz = -1.89, look = 0.88, shake = 0.24, hY = 6 },
	recoil = C { tP = 3.8, hP = -8.4, hy = 0.34, hz = -1.86, look = 0.92, shake = 0.27, hY = -2 },
	chinUp = C { tP = 14.2, hP = 28.6, hy = -0.01, hz = -2.06, oz = 0.1, hY = -10, hR = 3, look = 0, shake = 0.19 },
	flinch = C { tP = 12, tR = 3, hP = -13, hY = -11, hR = -8, hy = 0.63, hz = -1.57, look = 0.4, shake = 0.31 },
	glance = C { tP = 4, tY = 6, hP = -3, hY = 26, hR = -3, hx = 0.12, hy = 0.29, hz = -1.81, look = 0, shake = 0.12 },
	brace = C { tP = -2.9, hP = -12.1, hy = 0.86, hz = -1.78, hR = -5, hx = -0.62, look = 1, shake = 0.21 },
	hit = C { tP = 23.1, hP = -12.4, hy = 1.13, hz = -1.68, hx = -0.60, tR = 11, ox = -0.24, oy = 0.1, oz = 0.26, hR = 2, look = 0, shake = 0, llP = 73, rlP = 78 },
	snap = C { tP = 33.1, hP = 14, hy = 1.18, hz = -1.57, hx = -0.38, tY = -7, tR = 15, ox = -0.37, oz = 0.41, hR = 11, look = 0, shake = 0, llP = 61, rlP = 70 },
	fold = C { tP = -24.6, hP = -24.5, hy = 0.28, hz = -1.54, hs = 0.47, tR = 9, ox = -0.16, oz = 0.18, hR = 8, look = 0, shake = 0.1, llP = 103, rlP = 107 },
	hurt = C { tP = -13.3, hP = -10, hy = 0.02, hz = -1.84, hs = 0.38, tR = 6, ox = -0.14, oz = 0.14, hR = 6, look = 0, shake = 0.18, llP = 98, rlP = 97 },
	hope = C { tP = -6, tY = 9, hP = 10, hY = 19, hR = 5, hx = -0.17, hy = 0.04, hz = -1.69, look = 0, shake = 0.09, llP = 91, rlP = 89 },
}

-- k = { время, поза, длительность перехода, [ease] }
local PIRATE_KEYS = {
	{ 0, "carry", 0 }, { 1, "guard", 0.5 }, { 10.74, "notice", 0.37 },
	{ 12.21, "loom", 0.56 }, { 13.04, "challenge", 0.42 }, { 14.56, "advance", 0.48 },
	{ 18.06, "throatReady", 0.42 }, { 18.81, "throat", 0.59 }, { 19.74, "press", 0.60 },
	{ 20.56, "sweep", 0.34 }, { 20.91, "trail", 0.48 },
	-- Левая стопа остаётся на земле от переноса веса до приземления правой.
	{ 25.15, "settle", 0.51 }, { Scene.KickTime - 0.79, "load", 0.32 },
	-- Одна дуга без промежуточного торможения с поднятой ногой.
	{ Scene.KickTime - 0.47, "kickWind", 0.23 },
	{ Scene.KickTime - 0.24, "kickHit", 0.24, "strike" },
	{ Scene.KickTime + 0.042, "kickFollow", 0.115 },
	{ Scene.KickTime + 0.157, "plant", 0.273 }, { 28.03, "trail", 0.43 },
	{ 29.14, "turn", 0.33 }, { 29.49, "signal", 0.34, "out" }, { 30.03, "warning", 0.42 }, { 31, "guard", 0.68 },
	{ 38.5, "carry", 0.5 }, { 39, "scanL", 0.55 }, { 40.2, "scanR", 0.75 }, { 41.3, "carry", 0.6 },
}
local CAPTIVE_KEYS = {
	{ 0, "watch", 0 }, { 3, "cower", 0.5 }, { 6, "watch", 0.5 }, { 8.6, "knot", 0.48 },
	{ 9.56, "tug", 0.32 }, { 10.12, "knot", 0.37 }, { 11.02, "tug", 0.26, "out" },
	{ 11.49, "knot", 0.3 }, { 11.91, "startled", 0.32, "out" }, { 12.61, "dread", 0.3 },
	{ 14.52, "knot", 0.58 }, { 16.78, "tug", 0.28, "out" }, { 17.15, "knot", 0.39 },
	{ 17.73, "bow", 0.57 }, { 18.37, "dread", 0.29 },
	{ 18.68, "recoil", 0.34 }, { 19.03, "chinUp", 0.37 },
	{ 20.68, "flinch", 0.21, "out" }, { 22.74, "glance", 0.38 }, { 23.62, "dread", 0.4 },
	{ 25.75, "watch", 0.55 }, { Scene.KickTime - 0.39, "brace", 0.32 },
	{ Scene.KickTime, "hit", 0.068, "out" }, { Scene.KickTime + 0.068, "snap", 0.10 },
	{ Scene.KickTime + 0.21, "fold", 0.31 }, { 27.86, "hurt", 0.36 },
	{ 28.63, "hope", 0.59 }, { 29.67, "watch", 0.46 }, { 31.27, "cower", 0.77 }, { 38.5, "watch", 1 },
}
local PIRATE_FACE = {
	{ 0, "Focused" }, { 12.16, "Calm" }, { 13.05, "Happy" }, { 14.4, "Focused" },
	{ 19.4, "Calm" }, { 20.25, "Focused" }, { 20.56, "Focused" }, { Scene.KickTime - 0.43, "Effort" },
	{ 27.96, "Calm" }, { 29.13, "Focused" }, { 30.27, "Happy" }, { 31.08, "Focused" },
}
local CAPTIVE_FACE = {
	{ 0, "Sad" }, { 3, "Fear" }, { 6, "Sad" }, { 9.55, "Effort" }, { 11.88, "Surprised" },
	{ 12.58, "Fear" }, { 15.3, "Sad" }, { 16.77, "Effort" }, { 18.1, "Fear" }, { 19.28, "Surprised" }, { 19.97, "Fear" },
	{ 20.68, "Effort" }, { 22.8, "Surprised" }, { 23.7, "Fear" }, { 27.1, "Effort" },
	{ Scene.KickTime, "Pain" }, { 27.67, "Effort" }, { 28.58, "Sad" }, { 29.84, "Fear" }, { 38.5, "Sad" },
}

CP.freeCut = C { tP = 8, hP = -12, hy = -0.05, hz = -1.85, look = 0, shake = 0.2 }
CP.freeHands = C { tP = 4, hP = 2, hs = 0.55, hy = -0.6, hz = -1.4, look = 0, shake = 0.05 }
CP.freeReach = C { tP = 6, hP = 14, hs = 0.6, hy = -0.6, hz = -1.4, rdx = 0.15, rdy = 1.45, rdz = -0.55, look = 0, shake = 0 }
CP.freeRise = C { tP = 14, hP = 8, oy = 0.8, oz = -0.35, hs = 0.6, hy = -0.1, hz = -1.2, rdx = 0.1, rdy = 1.2, rdz = -0.9,
	llP = 40, rlP = 40, look = 0, shake = 0 }
CP.freeStand = C { tP = 0, hP = 4, oy = 1.62, oz = -0.25, hs = 1.55, hy = 0.65, hz = -0.3, look = 0, shake = 0,
	llP = 0, llY = 0, rlP = 0, rlY = 0 }

local function smooth(s) return s * s * (3 - 2 * s) end
local EASE = {
	out = function(s) return 1 - (1 - s) ^ 3 end,
	["in"] = function(s) return s * s * s end,
	strike = function(s) return s * s * (1.67 - 0.67 * s) end,
}

local function samplePose(keys, set, t)
	local cur = table.clone(set[keys[1][2]])
	for i = 2, #keys do
		local k = keys[i]
		if t <= k[1] then break end
		local s = clamp((t - k[1]) / k[3], 0, 1)
		local a = (EASE[k[4]] or smooth)(s)
		local target = set[k[2]]
		for ch, v in target do cur[ch] += (v - cur[ch]) * a end
	end
	return cur
end
local function sampleFace(keys, t)
	local found = keys[1]
	for _, k in keys do
		if k[1] <= t then found = k else break end
	end
	return found[2], found[3] == true
end

------------------------------------------------------------------------
-- РИГ
------------------------------------------------------------------------
local function bind(model)
	local rig = { model = model, root = model:WaitForChild("HumanoidRootPart"), j = {} }
	for part, name in JOINTS do
		local m = model:FindFirstChild(name, true)
		local base = m:GetAttribute("CoveBaseC0") or m.C0
		rig.j[part] = { m = m, base = base, basis = base.Rotation, piv = CFrame.new(base.Position), o = base.Rotation * m.C1:Inverse(), size = m.Part1.Size }
	end
	rig.home = rig.root.CFrame
	-- Новые модели (CoveCrew): голова нарисована накладкой Skin_Head поверх детали R6.
	local skin = model:FindFirstChild("Skin_Head")
	local weld = skin and skin:FindFirstChildWhichIsA("Weld")
	rig.skin = skin ~= nil
	rig.skull = { at = skin and rig.j.Head and (weld and weld.C0.Position or model.Head.CFrame:PointToObjectSpace(skin.Position)) or Vector3.zero,
		size = skin and skin.Size or rig.j.Head.size }
	return rig
end
local function limbEnd(j, up) -- конец конечности относительно сустава
	local p = j.o.Position
	return Vector3.new(p.X, p.Y - j.size.Y / 2 + (up or 0), p.Z)
end
local function child(torso, j, q) return torso * j.piv * q * j.o end

function Scene.new(pirateModel, captiveModel, island)
	local self = {}
	local pirate, captive = bind(pirateModel), bind(captiveModel)
	local groundList = {}
	for _, name in { "Ground", "Shore" } do
		local f = island and island:FindFirstChild(name)
		if f then table.insert(groundList, f) end
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = groundList
	local function ground(x, z, fallback)
		local hit = workspace:Raycast(Vector3.new(x, (fallback or 8) + 18, z), Vector3.new(0, -50, 0), rp)
		return hit and hit.Position.Y or fallback or 5, hit and hit.Normal or Vector3.yAxis
	end

	-- Опора сцены: пленный остаётся там, куда его поставили, и смотрит туда же.
	local home = captive.home
	local gy, gn = ground(home.X, home.Z, home.Y - 3.24)
	local yaw = yawOf(flat(home.LookVector))
	local anchor = CFrame.new(home.X, gy, home.Z) * CFrame.Angles(0, yaw, 0)
	local seat = CFrame.new(home.X, gy, home.Z) * aim(Vector3.yAxis, gn) * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 1.5, 0)

	-- Руки новой модели толще: у клинка они опущены, чтобы не закрывать горло.
	if captive.skin then
		CP.chinUp.hy, CP.chinUp.hz, CP.chinUp.hs = -1.05, -1.75, 0.3
		CP.recoil.hy, CP.recoil.hz = -0.35, -1.85
	end
	-- Освобождённый встаёт ровно на подошвы, какой бы длины ни были ноги.
	if captive.skin then
		local l = captive.j["Left Leg"]
		CP.freeStand.oy = -(captive.j.Torso.o.Position.Y + l.piv.Position.Y + limbEnd(l).Y) - 1.5
	end

	-- ПЛЕННЫЙ
	local function evalCaptive(q, t)
		local n = q.shake
		local tr = t and n * (sin(t * 37) + 0.6 * sin(t * 23.3)) or 0
		local breath = t and sin(t * 2.8) * (0.7 + n) or 0
		local rootQ = CFrame.new(q.ox + tr * 0.012, q.oy, q.oz) * E(q.tP + breath, q.tY + tr * 0.4, q.tR + tr * 0.55)
		local r = captive.j
		local torso = seat * rootQ * r.Torso.o
		local out = { Torso = rootQ }
		local neck = torso * r.Head.piv
		local hP, hY = q.hP, q.hY
		if t and q.look > 0.001 and self.pirateHead then
			local lp, ly = lookAngles(neck, self.pirateHead, 68, -18, 34, 8)
			hP += q.look * lp
			hY += q.look * ly
		end
		out.Head = E(hP + tr * 0.5, hY + tr * 0.8, q.hR)
		for side, sx in { ["Left Arm"] = -1, ["Right Arm"] = 1 } do
			local j = r[side]
			local target = seat * Vector3.new(q.hx + sx * q.hs, q.hy + tr * 0.012, q.hz)
			if sx > 0 then target = target + seat:VectorToWorldSpace(Vector3.new(q.rdx, q.rdy, q.rdz)) end
			local shoulder = torso * j.piv
			out[side] = aim(limbEnd(j, 0.36), shoulder:PointToObjectSpace(target))
		end
		out["Left Leg"] = E(q.llP, q.llY, q.llR)
		out["Right Leg"] = E(q.rlP, q.rlY, q.rlR)
		return seat, out, torso
	end

	-- ПИРАТ
	local rightLeg, leftLeg = pirate.j["Right Leg"], pirate.j["Left Leg"]
	-- У новых моделей сустав сбоку от ноги, поэтому вектор до подошвы у каждой свой.
	local legV = { L = limbEnd(leftLeg), R = limbEnd(rightLeg) }
	local legLen = legV.R.Magnitude
	local grip = pirateModel:FindFirstChild("RightGrip", true)
	local handle = grip.Part1
	-- The curved tip and the grip centre are both off the bounds axis of this sabre.
	-- Keep the knuckle bow outside the fist and retain the original server weld for drops.
	local scale = handle.Size.Y / 3.2
	grip.C0 = CFrame.new(0, -grip.Part0.Size.Y * (pirate.skin and 0.42 or 0.305), -0.02) * CFrame.Angles(-math.pi/2, 0, 0) * CFrame.Angles(0, math.pi/2, 0)
	grip.C1 = CFrame.new(Vector3.new(0.115, -1.145, 0) * scale)
	local gripCF = grip.C0 * grip.C1:Inverse()
	local tipLocal = gripCF * (Vector3.new(-0.586, 1.59, 0) * scale)
	local bladeLocal = gripCF:VectorToWorldSpace(Vector3.yAxis)

	-- run 0..1: бег. Шаг длиннее, колени выше, корпус наклонён вперёд, руки машут сильнее.
	local function evalPirate(q, x, z, heading, t, gait, phase, surfY, surfN, run)
		run = run or 0
		local bob = t and sin(t * 1.7) * 0.7 * (1 - run) or 0
		local shake = t and q.laugh * sin(t * 17) or 0
		local tilt = gait * sin(phase) * (3 + 5 * run)
		local rootQ = E(q.tP + bob + shake * 3 - gait * 2 - run * 13, q.tY + tilt, q.tR - tilt * 0.6)
		local g0, gN = surfY, surfN
		if not g0 then g0, gN = ground(x, z, pirate.home.Y - 3.24) end
		local root = CFrame.new(x, g0 + 3.24, z) * CFrame.Angles(0, heading, 0)
		-- Шаг: опорная стопа едет назад ровно со скоростью тела и поэтому стоит на месте.
		-- Шагом стопа стоит на земле полцикла; на бегу — меньше трети, остальное время
		-- обе ноги в воздухе. Поэтому беговой цикл длинный (Scene.cycleLength) и ноги
		-- не семенят на месте.
		local A = STRIDE * (1 + 0.85 * run)
		local lift = 0.26 + 0.75 * run
		local stanceF = 0.5 - 0.22 * run
		local p = (phase / (2 * math.pi)) % 1
		local function stride(u)
			if u < stanceF then return A * (2 * u / stanceF - 1), 0, true end
			local s = (u - stanceF) / (1 - stanceF)
			return A * (1 - 2 * smooth(s)), lift * sin(math.pi * s), false
		end
		local lz, ll, lOn = stride(p)
		local rz, rl, rOn = stride((p + 0.5) % 1)
		local feet = {
			L = { x = q.lfx, z = q.lfz + (lz - q.lfz) * gait, lift = gait * ll, w = q.lik * (1 - gait + gait * (lOn and 1 or 0.08)), j = leftLeg, ik = q.lik },
			R = { x = q.rfx, z = q.rfz + (rz - q.rfz) * gait, lift = gait * rl, w = q.rik * (1 - gait + gait * (rOn and 1 or 0.08)), j = rightLeg, ik = q.rik },
		}
		local torso = root * rootQ * pirate.j.Torso.o
		local sum, weight = 0, 0
		for _, f in feet do
			local w = root * Vector3.new(f.x, 0, f.z)
			f.world = Vector3.new(w.X, g0 - (gN.X * (w.X - x) + gN.Z * (w.Z - z)) / gN.Y + f.lift, w.Z)
			if q.planted > 0 and gait == 0 then
				local floor = ground(w.X, w.Z, g0)
				f.world = f.world:Lerp(Vector3.new(w.X, floor, w.Z), q.planted)
			end
			local hip = (torso * f.j.piv).Position
			local dx, dz = f.world.X - hip.X, f.world.Z - hip.Z
			local v = math.sqrt(math.max(0.05, legLen * legLen - dx * dx - dz * dz))
			-- Высота тела считается от сглаженной земли: смена опорной ноги на склоне её не дёргает.
			sum += (g0 + v - hip.Y) * f.w
			weight += f.w
		end
		-- На бегу тело подпрыгивает на каждом шаге.
		local dy = sum / math.max(0.001, weight) + run * 0.28 * math.abs(sin(phase))
		root += Vector3.new(0, dy, 0)
		torso += Vector3.new(0, dy, 0)
		local out = { Torso = rootQ }
		for key, f in feet do
			local fk = key == "R" and E(q.rlP, q.rlY, q.rlR) or CFrame.identity
			local hip = torso * f.j.piv
			local ik = aim(legV[key], hip:PointToObjectSpace(f.world))
			local rotation = fk:Lerp(ik, f.ik)
			if q.planted > 0 and gait == 0 then
				-- На склоне R6 не может согнуть колено. Компенсируем зазор
				-- между подошвой и грунтом и приподнимаем носок при отрыве.
				local miss = f.world - hip * ik * legV[key]
				local lift = 0
				if key == "R" then
					lift = 0.17 * math.sin(math.pi * (1 - f.ik) ^ 0.62)
						+ 0.26 * (1 - f.ik) * math.exp(-((q.rlP / 23) ^ 2))
				end
				rotation += hip:VectorToObjectSpace((miss * f.ik + Vector3.yAxis * lift) * q.planted)
			end
			out[key == "R" and "Right Leg" or "Left Leg"] = rotation
		end
		local swing = gait * sin(phase) * (20 + 38 * run)
		out["Left Arm"] = E(q.laP - swing * q.swingL, q.laY, q.laR - shake * 3 - run * 10 * q.swingL)
		out["Right Arm"] = E(q.raP + swing * (0.2 + 0.35 * run) * q.swingR, q.raY, q.raR + shake * 2) * CFrame.Angles(0, rad(q.raT), 0)
		local neck = torso * pirate.j.Head.piv
		local hP, hY = q.hP + shake * 4, q.hY
		if t and q.look > 0.001 and self.captiveHead then
			local lp, ly = lookAngles(neck, self.captiveHead, 70, -42, 25, 0)
			hP += q.look * lp
			hY += q.look * ly
		end
		out.Head = E(hP, hY, q.hR)
		return root, out, torso
	end

	local function polar(phi, r)
		local a = rad(phi)
		return anchor * Vector3.new(r * sin(a), 0, -r * cos(a))
	end
	local function toPolar(p)
		local v = anchor:PointToObjectSpace(p)
		return math.deg(math.atan2(v.X, -v.Z)), math.sqrt(v.X * v.X + v.Z * v.Z)
	end

	-- Подгонка стойки: корень и нужный канал двигаются, пока точка не попадёт в цель.
	local function fit(q, channel, gain, startPhi, startR, target, wanted, measure)
		local start = polar(startPhi, startR)
		local x, z, heading = start.X, start.Z, yawOf(wanted)
		local err = math.huge
		for _ = 1, 14 do
			local root, out, torso = evalPirate(q, x, z, heading, nil, 0, 0)
			local point, dir = measure(root, out, torso)
			local d = flat(dir)
			if d.Magnitude > 0.01 then heading += wrap(yawOf(wanted) - yawOf(d)) * 0.8 end
			local miss = target - point
			x += miss.X * 0.85
			z += miss.Z * 0.85
			q[channel] += miss.Y * gain
			err = miss.Magnitude
		end
		return x, z, heading, err
	end

	local _, chinPose, chinTorso = evalCaptive(CP.chinUp)
	local chinHead = child(chinTorso, captive.j.Head, chinPose.Head)
	local skull = captive.skull
	local throatPoint = chinHead * (skull.at + Vector3.new(0, 0.155 - skull.size.Y / 2, 0.075 - skull.size.Z / 2)) - Vector3.yAxis * (captive.skin and 0.22 or 0.58)
	local throatDirFrom = polar(30, 4)
	local throatDir = flat(throatPoint - throatDirFrom).Unit
	local armR = pirate.j["Right Arm"]
	local function bladeMeasure(root, out, torso)
		local arm = child(torso, armR, out["Right Arm"])
		return arm * tipLocal, arm:VectorToWorldSpace(bladeLocal)
	end
	local tx, tz, tyaw, tErr = fit(PP.throat, "raP", 12, 30, 5, throatPoint, throatDir, bladeMeasure)
	PP.press.raP, PP.press.raY, PP.press.raR = PP.throat.raP, PP.throat.raY, PP.throat.raR
	PP.throatReady.raP = PP.throat.raP - 19.2

	local _, bracePose, braceTorso = evalCaptive(CP.brace)
	local kickFrom = polar(62, 4)
	local kickDir = flat(braceTorso.Position - kickFrom).Unit
	local kickPoint = braceTorso.Position + Vector3.new(0, 0.2, 0) - kickDir * 0.9
	local footPoint = limbEnd(rightLeg, 0.18)
	local function footMeasure(root, out, torso)
		local leg = torso * rightLeg.piv * out["Right Leg"]
		return leg * footPoint, root.LookVector
	end
	local kx, kz, kyaw, kErr = fit(PP.kickHit, "rlP", 22, 62, 3.4, kickPoint, kickDir, footMeasure)
	PP.kickFollow.rlP = PP.kickHit.rlP - 8
	self.fit = { throat = tErr, kick = kErr, throatPoint = throatPoint, kickPoint = kickPoint }

	-- ТРАЕКТОРИЯ
	local function rOrbit(phi) return 3.95 + 0.75 * math.max(0, cos(rad(phi))) ^ 2 end
	local tPhi, tR = toPolar(Vector3.new(tx, 0, tz))
	local kPhi, kR = toPolar(Vector3.new(kx, 0, kz))
	tPhi += 360
	kPhi += 360
	local PATH = {
		{ 0, -75, rOrbit(-75) }, { 1.2, -75, rOrbit(-75) }, { 11.64, 340, rOrbit(340) }, { 16.81, 340, rOrbit(340) },
		{ 18.23, tPhi, tR, tyaw }, { 24, tPhi, tR, tyaw }, { 25.18, kPhi, kR, kyaw }, { 28, kPhi, kR, kyaw }, { 29.1, kPhi - 28, kR + 0.9, nil, true }, { 33.5, kPhi - 28, kR + 0.9 },
		{ 38.5, 645, rOrbit(645) }, { 42, 645, rOrbit(645) },
	}
	local function pathAt(t)
		for i = 1, #PATH - 1 do
			local a, b = PATH[i], PATH[i + 1]
			if t <= b[1] then
				local T, ramp = b[1] - a[1], math.min(0.8, (b[1] - a[1]) / 2)
				local s = clamp(t - a[1], 0, T)
				local v = 1 / (T - ramp)
				local u
				if s < ramp then u = 0.5 * v * s * s / ramp
				elseif s > T - ramp then u = 1 - 0.5 * v * (T - s) ^ 2 / ramp
				else u = v * (s - ramp / 2) end
				local phi = a[2] + (b[2] - a[2]) * u
				local r = a[3] + (b[3] - a[3]) * u + rOrbit(phi) - (rOrbit(a[2]) + (rOrbit(b[2]) - rOrbit(a[2])) * u)
				return phi, r, b[4] or a[4], b[5] == true
			end
		end
		local z = PATH[#PATH]
		return z[2], z[3], z[4], true
	end
	local DT, table_ = 1 / 30, {}
	local count = math.floor(Scene.Length / DT)
	local hd, dist = rad(-75), 0
	for pass = 1, 2 do
		local prev = polar(pathAt(0))
		dist = 0
		for i = 0, count do
			local t = i * DT
			local phi, r, keyYaw, facing = pathAt(t)
			local p = polar(phi, r)
			local step = flat(p - prev)
			local speed = step.Magnitude / DT
			local want
			if speed > 0.5 and not facing then want = yawOf(step)
			elseif keyYaw then want = keyYaw
			else want = yawOf(flat(anchor.Position - p)) end
			hd += wrap(want - hd) * (1 - math.exp(-DT / 0.2))
			dist += step.Magnitude
			prev = p
			if pass == 2 then table_[i] = { x = p.X, z = p.Z, yaw = hd, speed = speed, dist = dist } end
		end
	end
	-- Высота и наклон земли вдоль пути сглажены: шаг через стык плит не дёргает пирата.
	do
		local raw = {}
		for i = 0, count do
			local y, n = ground(table_[i].x, table_[i].z, pirate.home.Y - 3.24)
			raw[i] = { y = y, n = n }
		end
		for i = 0, count do
			local y, n, c = 0, Vector3.zero, 0
			for k = -9, 9 do
				local r = raw[clamp(i + k, 0, count)]
				y += r.y; n += r.n; c += 1
			end
			table_[i].gy, table_[i].gn = y / c, (n / c).Unit
		end
	end
	local function track(t)
		local f = clamp(t / DT, 0, count - 0.001)
		local i = math.floor(f)
		local a, b, s = table_[i], table_[i + 1], f - i
		return a.x + (b.x - a.x) * s, a.z + (b.z - a.z) * s, a.yaw + wrap(b.yaw - a.yaw) * s, a.speed + (b.speed - a.speed) * s, a.dist + (b.dist - a.dist) * s, a.gy + (b.gy - a.gy) * s, a.gn:Lerp(b.gn, s).Unit
	end

	self.pirate, self.captive, self.anchor, self.seat = pirate, captive, anchor, seat
	-- Кадр вне сцены: пират стоит там, куда его поставил сервер, позы задаёт вызывающий.
	-- Земля под пиратом вне сцены: он может стоять и на настиле, и на камнях.
	local freeRp = RaycastParams.new()
	freeRp.FilterType = Enum.RaycastFilterType.Include
	do
		local list = table.clone(groundList)
		for _, name in { "Interior", "Rocks" } do
			local f = island and island:FindFirstChild(name)
			if f then table.insert(list, f) end
		end
		freeRp.FilterDescendantsInstances = list
	end
	-- pirateClock = nil: пират не дышит и не дрожит (мёртв).
	function self:evaluateFree(pq, pirateRoot, cq, clock, gait, phase, run, pirateClock)
		local look = flat(pirateRoot.LookVector)
		local heading = look.Magnitude > 0.01 and yawOf(look.Unit) or 0
		local p = pirateRoot.Position
		-- Земля под ногами: берём только правдоподобную высоту и сглаживаем её, иначе
		-- край камня или стык плит дёргал тело вверх-вниз на каждом шаге.
		local hit = workspace:Raycast(p + Vector3.new(0, 1, 0), Vector3.new(0, -9, 0), freeRp)
		local raw = p.Y - 3.24
		if hit and p.Y - hit.Position.Y > 1.8 and p.Y - hit.Position.Y < 5 then raw = hit.Position.Y end
		if not self.freeGy or math.abs(self.freeGy - raw) > 6 then self.freeGy = raw end
		self.freeGy += (raw - self.freeGy) * 0.18
		local gy = self.freeGy
		local pRoot, pOut, pTorso = evalPirate(pq, p.X, p.Z, heading, pirateClock, gait or 0, phase or 0, gy, Vector3.yAxis, run)
		self.pirateHead = (pTorso * pirate.j.Head.piv).Position + Vector3.new(0, 0.9, 0)
		local cRoot, cOut, cTorso = evalCaptive(cq, clock)
		self.captiveHead = (cTorso * captive.j.Head.piv).Position + Vector3.new(0, 0.7, 0)
		return { root = pRoot, pose = pOut }, { root = cRoot, pose = cOut, shake = cq.shake }
	end
	-- Один кадр сцены: возвращает позы и корни обоих персонажей.
	function self:evaluate(t, clock)
		t %= Scene.Length
		clock = clock or t -- дыхание и дрожь идут по непрерывным часам, чтобы на стыке цикла не было скачка
		local x, z, heading, speed, d, gy2, gn2 = track(t)
		local gait = smooth(clamp((speed - 0.3) / 1.2, 0, 1))
		local phase = d / (4 * STRIDE) * 2 * math.pi
		local pq, cq = samplePose(PIRATE_KEYS, PP, t), samplePose(CAPTIVE_KEYS, CP, t)
		local pRoot, pOut, pTorso = evalPirate(pq, x, z, heading, clock, gait, phase, gy2, gn2)
		self.pirateHead = (pTorso * pirate.j.Head.piv).Position + Vector3.new(0, 0.9, 0)
		local cRoot, cOut, cTorso = evalCaptive(cq, clock)
		self.captiveHead = (cTorso * captive.j.Head.piv).Position + Vector3.new(0, 0.7, 0)
		local pe, pt = sampleFace(PIRATE_FACE, t)
		local ce, ct = sampleFace(CAPTIVE_FACE, t)
		return { root = pRoot, pose = pOut, emotion = pe, talking = pt, gait = gait, stride = (phase / (2 * math.pi)) % 1 }, { root = cRoot, pose = cOut, emotion = ce, talking = ct, shake = cq.shake }
	end
	-- Вне сцены корень пирата двигает физика сервера: его не трогаем, а разницу
	-- между ним и рассчитанным корнем отдаём суставу туловища.
	function self.applyOnRoot(rig, rootCF, q)
		local offset = rig.root.CFrame:ToObjectSpace(rootCF)
		for part, j in rig.j do
			local c0 = j.piv * (q[part] or CFrame.identity) * j.basis
			j.m.C0 = part == "Torso" and offset * c0 or c0
			j.m.Transform = CFrame.identity
		end
	end
	function self.apply(rig, rootCF, q)
		rig.root.CFrame = rootCF
		for part, j in rig.j do
			j.m.C0 = j.piv * (q[part] or CFrame.identity) * j.basis
			j.m.Transform = CFrame.identity
		end
	end
	return self
end

Scene.PiratePoses, Scene.CaptivePoses = PP, CP
Scene.STRIDE = STRIDE
-- Путь тела за полный цикл шагов (две ступни): шагом 2.5 ст, бегом около 8.
function Scene.cycleLength(run)
	return 2 * STRIDE * (1 + 0.85 * run) / (0.5 - 0.22 * run)
end

-- УДАРЫ ПИРАТА: замах, удар, доводка, возврат. Меняют только корпус, голову и руки,
-- поэтому накладываются на бег: ноги продолжают бежать.
-- { время от начала удара, каналы }; HIT = 0.3 с, как у сервера.
local ATTACKS = {
	{ -- 1: рубящий сверху
		{ 0, {} },
		{ 0.2, { tP = 10, tY = -12, raP = 168, raY = 0, raR = 18, raT = 0, laP = 30, laR = -34, hP = 8 } },
		{ 0.32, { tP = -26, tY = 6, raP = 38, raY = 0, raR = 6, raT = 0, laP = -14, laR = -30, hP = -10 } },
		{ 0.48, { tP = -22, tY = 4, raP = 18, raY = 0, raR = 4, raT = 0, laP = -6, laR = -28, hP = -6 } },
		{ 0.8, {} },
	},
	{ -- 2: горизонтальный справа налево
		{ 0, {} },
		{ 0.22, { tP = -6, tY = -32, tR = -6, raP = 82, raY = 0, raR = 78, raT = -30, laP = 26, laR = -16 } },
		{ 0.33, { tP = -12, tY = 26, tR = 4, raP = 88, raY = 0, raR = -38, raT = 20, laP = -10, laR = -40 } },
		{ 0.5, { tP = -10, tY = 30, tR = 4, raP = 70, raY = 0, raR = -46, raT = 20, laP = -8, laR = -40 } },
		{ 0.8, {} },
	},
	{ -- 3: колющий выпад
		{ 0, {} },
		{ 0.2, { tP = 2, tY = -20, raP = 28, raY = 0, raR = 24, raT = 0, laP = 40, laR = -22 } },
		{ 0.3, { tP = -30, tY = 14, raP = 96, raY = 0, raR = 2, raT = 0, laP = -22, laR = -34, hP = -8 } },
		{ 0.46, { tP = -24, tY = 10, raP = 90, raY = 0, raR = 4, raT = 0, laP = -18, laR = -30, hP = -6 } },
		{ 0.8, {} },
	},
}
Scene.ATTACK_TIME = 0.8
-- Поза q с наложенным ударом kind через t секунд после его начала.
function Scene.attackOverlay(q, kind, t)
	local keys = ATTACKS[kind] or ATTACKS[1]
	if t < 0 or t >= keys[#keys][1] then return q end
	local out = table.clone(q)
	local a, b = keys[1], keys[2]
	for i = 1, #keys - 1 do
		if t >= keys[i][1] and t < keys[i + 1][1] then a, b = keys[i], keys[i + 1] break end
	end
	local s = smooth((t - a[1]) / (b[1] - a[1]))
	local function val(key, ch) local v = key[2][ch] if v == nil then return q[ch] end return v end
	local chans = {}
	for _, k in keys do for ch in k[2] do chans[ch] = true end end
	for ch in chans do
		out[ch] = val(a, ch) + (val(b, ch) - val(a, ch)) * s
	end
	-- Свободная рука не машет в такт бегу, пока идёт удар.
	out.swingR = q.swingR * (1 - math.min(1, t / 0.12, (Scene.ATTACK_TIME - t) / 0.2))
	return out
end
-- Плавный переход между позами: числовые каналы тянутся к цели.
function Scene.blend(cur, target, a)
	local out = table.clone(cur)
	for k, v in pairs(target) do
		out[k] = (cur[k] or v) + (v - (cur[k] or v)) * a
	end
	return out
end

return Scene
