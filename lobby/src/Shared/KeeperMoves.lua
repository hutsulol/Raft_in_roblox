--[[
	ОРУЖЕЙНИК АРСЕНАЛА — движения кодом, без загруженных анимаций.

	Риг: обычный R6, лицом в -Z, ступни на Y = 0, центр торса на Y = 3.
	Клип — функция времени, возвращает позу:
	  lean/side/twist — наклон вперёд, вбок (к правой руке), поворот корпуса (градусы)
	  bob             — вверх-вниз (стады)
	  hp/hy/hr        — голова: вверх, влево, набок (градусы)
	  R/L             — рука: { p, o, t } (вперёд-вверх, в сторону, кручение)
	                    или { at = точка в мире рига, t = кручение }
	  gun             — 0 лежит на прилавке, 1 в руках у груди, 2 у глаза
	  face            — имя картинки лица, look — насколько смотреть на игрока
	Руки у R6 прямые, поэтому «потрогать лицо» здесь нет: кулак прошёл бы сквозь голову.
]]
local M = {}
local rad, sin, cos, pi = math.rad, math.sin, math.cos, math.pi

M.COUNTER = 2.07        -- верх прилавка над полом
M.GUN_REST = Vector3.new(0.15, M.COUNTER + 0.15, -1.72)

local function sm(x) x = math.clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function win(t, a, b, i, o) return sm((t - a) / (i or 0.3)) * (1 - sm((t - b) / (o or 0.35))) end
local function bump(t, c, w) local d = math.abs(t - c) return d < w and 0.5 * (1 + cos(pi * d / w)) or 0 end
local function mix(a, b, k) return a + (b - a) * k end
M.sm = sm

local PIV = { R = Vector3.new(1, 3.5, 0), L = Vector3.new(-1, 3.5, 0) }
local TIP = { R = Vector3.new(0.5, -1.45, 0), L = Vector3.new(-0.5, -1.45, 0) }

local function between(a, b)
	a, b = a.Unit, b.Unit
	local d = a:Dot(b)
	if d > 0.9999 then return CFrame.new() end
	return CFrame.fromAxisAngle(a:Cross(b).Unit, math.acos(math.clamp(d, -1, 1)))
end

-- Наклон считается вокруг бёдер: ноги остаются на месте.
local function body(p)
	local rot = CFrame.Angles(0, rad(p.twist or 0), 0) * CFrame.Angles(-rad(p.lean or 0), 0, -rad(p.side or 0))
	return CFrame.new(0, 2 + (p.bob or 0), 0) * rot * CFrame.new(0, -2, 0)
end

local function arm(side, s, torso)
	local m = side == "R" and 1 or -1
	if not s then s = { 2, 3 } end
	if s.mixTo then return arm(side, s[1], torso):Lerp(arm(side, s.mixTo, torso), math.clamp(s.k, 0, 1)) end
	if s.at then
		local want = torso:PointToObjectSpace(s.at) - PIV[side]
		return between(TIP[side], want) * CFrame.Angles(0, rad(s.t or 0) * m, 0)
	end
	return CFrame.Angles(rad(s[1]), 0, 0) * CFrame.Angles(0, 0, rad(s[2] or 0) * m) * CFrame.Angles(0, rad(s[3] or 0) * m, 0)
end
local function to(a, b, k) return { a, mixTo = b, k = k } end

-- Ружьё: на прилавке плашмя стволом влево от игрока; в руках поперёк груди; у глаза.
local REST = CFrame.new(M.GUN_REST) * CFrame.Angles(0, rad(90), 0) * CFrame.Angles(0, 0, rad(90))
local HOLD = CFrame.new(0.45, 2.95, -1.45) * CFrame.Angles(0, rad(62), 0) * CFrame.Angles(rad(24), 0, 0)
local SIGHT = CFrame.new(0.55, 3.55, -1.55) * CFrame.Angles(0, rad(42), 0) * CFrame.Angles(rad(9), 0, 0)
function M.gun(k)
	if k <= 1 then
		local c = REST:Lerp(HOLD, sm(k))
		return c + Vector3.new(0, 0.35 * sin(pi * math.clamp(k, 0, 1)), 0)
	end
	return HOLD:Lerp(SIGHT, sm(k - 1))
end
local GRIP, FORE = Vector3.new(0, -0.25, 0.25), Vector3.new(0, -0.12, -1.25)
local function onGun(k, p) return M.gun(k):PointToWorldSpace(p) end

local function breath(t) return sin(t * 2 * pi / 3.6) end
local C = M.COUNTER
local function palm(x, z) return { at = Vector3.new(x, C + 0.02, z or -1.15) } end

M.clips = {}
local function clip(name, kind, len, f) M.clips[name] = { name = name, kind = kind, len = len, f = f } end

-- 1. Протирает ружьё тряпкой: гладит вдоль ствола, дует на грязь, трёт пятно
clip("Polish", "idle", 7.2, function(t)
	local spot = win(t, 3.4, 5.4)
	local x = mix(0.75 * sin(t * 3.1), -0.55 + 0.16 * sin(t * 15), spot)
	local close = 7 * spot
	local up = win(t, 6.0, 6.8, 0.25, 0.3)
	return {
		lean = 17 + breath(t) + close - 6 * up, twist = 5 * sin(t * 3.1) * (1 - spot), side = 3 * spot,
		hp = -20 + 12 * up, hy = 8 * sin(t * 3.1) * (1 - spot), hr = 7 * spot,
		R = { at = Vector3.new(0.35 + x, C + 0.28, -1.72) },
		L = { at = Vector3.new(-1.15, C + 0.22, -1.62) },
		gun = 0, rag = true, look = up, face = up > 0.4 and "Happy" or "Focused",
	}
end)

-- 2. Берёт ружьё, целится мимо покупателя, одобрительно кивает и кладёт на место
clip("CheckSights", "idle", 7.4, function(t)
	local k = win(t, 0.5, 5.7, 0.7, 0.8) + win(t, 1.7, 3.9, 0.5, 0.5)
	local grab = win(t, 0.1, 6.5, 0.35, 0.4)
	local aim = win(t, 1.8, 3.9, 0.5, 0.5)
	return {
		lean = mix(15, 3, sm(k)) + breath(t), twist = -10 * aim, side = 0,
		hp = mix(-14, -2, sm(k)) + 9 * (bump(t, 4.7, 0.2) + bump(t, 5.1, 0.2)) * -1, hy = 6 * aim, hr = -9 * aim,
		R = to(palm(0.9), { at = onGun(k, GRIP) }, grab),
		L = to(palm(-0.9), { at = onGun(k, FORE) }, grab),
		gun = k, look = win(t, 4.3, 6.4), face = t > 4.4 and t < 6 and "Happy" or aim > 0.5 and "Focused" or "Idle",
	}
end)

-- 3. Опёрся о прилавок, посматривает по сторонам, барабанит рукой
clip("LeanOver", "idle", 6.4, function(t)
	local yaw = 38 * win(t, 0.7, 2.0, 0.45, 0.45) - 36 * win(t, 2.7, 4.0, 0.45, 0.45)
	local tap = t > 4.4 and t < 5.8 and math.max(0, sin((t - 4.4) * 2 * pi * 2.8)) * 0.16 or 0
	return {
		lean = 19 + breath(t), twist = yaw * 0.22, side = 4 * sin(t * 0.9),
		hp = 2, hy = yaw * 0.8, hr = 4,
		R = { at = Vector3.new(1.1, C + 0.03 + tap, -1.2) }, L = palm(-1.1, -1.2),
		gun = 0, look = win(t, 4.3, 6.2), face = "Idle",
	}
end)

-- 4. Разминает плечи и потягивается
clip("Stretch", "idle", 5.2, function(t)
	local up = win(t, 0.6, 2.4, 0.7, 0.6)
	local roll = win(t, 3.2, 4.5)
	return {
		lean = mix(12, -7, up) * (1 - 0.6 * roll), side = 9 * sin((t - 0.6) * 2.6) * up + 7 * sin(t * 5) * roll, bob = 0.05 * up,
		hp = 16 * up, hr = 8 * sin(t * 5) * roll,
		R = to(palm(0.95), { 168, 16 }, up), L = to(palm(-0.95), { 160, 20 }, up),
		gun = 0, look = 0.2, face = up > 0.5 and "Tired_1" or "Idle",
	}
end)

-- ── покупатель подошёл или открыл меню ──
clip("Greet", "greet", 2.6, function(t)
	local e = win(t, 0.1, 1.95, 0.3, 0.45)
	return {
		lean = 6 - 4 * e, side = -5 * e, bob = 0.05 * bump(t, 0.35, 0.25),
		hp = 4 * e - 8 * bump(t, 1.7, 0.22), hr = 6 * e,
		R = to(palm(0.95), { 150, 26 + 20 * sin(t * 11), 0 }, e), L = palm(-1.0),
		gun = 0, look = 1, face = "Happy",
	}
end)
clip("Listen", "attend", 4.4, function(t)
	return {
		lean = 15 + breath(t), side = 3, hr = 6 * sin(t * 0.9),
		hp = -9 * (bump(t, 1.3, 0.2) + bump(t, 1.7, 0.2) + bump(t, 3.2, 0.22)),
		R = palm(1.0), L = palm(-1.0), gun = 0, look = 1, face = "Idle",
	}
end)
clip("Pitch", "attend", 4.2, function(t)
	local e = win(t, 0.15, 3.7)
	return {
		lean = 9 + 2 * sin(t * 2.3), twist = 7 * sin(t * 1.7) * e, hp = 3 * sin(t * 4.2), hr = 3 * sin(t * 2.1),
		R = to(palm(0.95), { 52 + 20 * sin(t * 4.3), 8 + 7 * sin(t * 2.9), 25 }, e),
		L = to(palm(-0.95), { 40 + 15 * sin(t * 3.4 + 1.4), 10, 25 }, e),
		gun = 0, look = 0.95, talk = true, face = "Happy",
	}
end)
-- показывает на стену с оружием за спиной, потом на пушки на воде
clip("ShowWall", "attend", 4.4, function(t)
	local a, b = win(t, 0.2, 1.7), win(t, 2.2, 3.8)
	return {
		lean = 5, twist = -34 * a + 30 * b, side = 4 * a - 4 * b,
		hy = -34 * a + 34 * b, hp = 5 * a,
		R = to(palm(0.95), { 72, 64 }, a), L = to(palm(-0.95), { 78, 52 }, b),
		gun = 0, look = 1 - math.max(a, b), talk = true, face = "Happy",
	}
end)
-- поднимает ружьё с прилавка и показывает покупателю
clip("ShowGun", "attend", 4.8, function(t)
	local k = win(t, 0.45, 3.7, 0.65, 0.7)
	local grab = win(t, 0.05, 4.4, 0.35, 0.35)
	return {
		lean = mix(14, 4, k) + 1.5 * sin(t * 5) * k, twist = 6 * sin(t * 2.4) * k,
		R = to(palm(0.9), { at = onGun(k, GRIP) }, grab), L = to(palm(-0.9), { at = onGun(k, FORE) }, grab),
		gun = k, look = 0.9, talk = t > 0.9 and t < 3.8, face = "Happy",
	}
end)

-- ── сделка ──
clip("Sold", "react", 3.0, function(t)
	local up = win(t, 0.2, 1.05, 0.18, 0.22)
	local slap = win(t, 1.25, 2.4, 0.18, 0.4)
	return {
		lean = mix(4, -7, up) + 12 * slap, bob = -0.10 * bump(t, 0.12, 0.12) + 0.22 * bump(t, 0.42, 0.24) - 0.05 * bump(t, 1.42, 0.10),
		hp = 14 * up - 9 * bump(t, 2.0, 0.2) - 9 * bump(t, 2.4, 0.2),
		R = to({ 168, 14 + 8 * sin(t * 30) }, palm(0.7, -1.3), sm((t - 1.1) / 0.25)),
		L = to({ 160, 24 }, palm(-0.95), sm((t - 1.1) / 0.3)),
		gun = 0, look = 1, face = "Happy",
	}
end)
clip("NoMoney", "react", 2.6, function(t)
	local e = win(t, 0.15, 1.8, 0.28, 0.45)
	return {
		lean = 5, bob = 0.05 * e, hy = 20 * sin((t - 0.2) * 2 * pi * 1.9) * e, hp = -5 * e, hr = 9 * e,
		R = to(palm(0.95), { 42, 40, 60 }, e), L = to(palm(-0.95), { 42, 40, 60 }, e),
		gun = 0, look = 0.5, face = e > 0.3 and "Surprised" or "Idle",
	}
end)
clip("Farewell", "react", 2.2, function(t)
	local s, o = win(t, 0.1, 0.95, 0.28, 0.15), win(t, 1.0, 1.35, 0.15, 0.4)
	return {
		lean = 3, hp = -9 * bump(t, 0.7, 0.2),
		R = to(to(palm(0.95), { 132, 6 }, s), { 105, 40 }, o), L = palm(-1.0),
		gun = 0, look = 1, face = "Happy",
	}
end)

M.IDLE = { "Polish", "CheckSights", "Polish", "LeanOver", "Polish", "Stretch" }
M.ATTEND = { "Listen", "Pitch", "ShowGun", "Listen", "ShowWall" }

local TALK = { "TalkA", "TalkE", "TalkO", "TalkA", "Happy", "TalkE", "TalkO", "TalkE" }

-- Поза → повороты суставов. lookP/lookY — углы взгляда на игрока (градусы) или nil.
function M.solve(p, lookP, lookY)
	local D = body(p)
	local o = { torso = D, rag = p.rag == true, gun = M.gun(p.gun or 0), face = p.face or "Idle" }
	o.R, o.L = arm("R", p.R, D), arm("L", p.L, D)
	local hp, hy = p.hp or 0, p.hy or 0
	if lookP then
		local k = math.clamp(p.look or 0, 0, 1)
		hp, hy = mix(hp, lookP + hp * 0.5, k), mix(hy, lookY + hy * 0.4, k)
	end
	o.head = CFrame.Angles(0, rad(hy), 0) * CFrame.Angles(rad(hp), 0, rad(p.hr or 0))
	o.leg = (D - D.Position):Inverse()
	return o
end
function M.pose(name, t, lookP, lookY)
	local c = M.clips[name]
	t = math.clamp(t, 0, c.len)
	local p = c.f(t)
	if p.talk then p.face = TALK[math.floor(t * 8.5) % #TALK + 1] end
	return M.solve(p, lookP, lookY)
end
function M.blend(a, b, k)
	local o = { face = b.face, rag = b.rag }
	for _, n in { "torso", "gun", "R", "L", "head", "leg" } do o[n] = a[n]:Lerp(b[n], k) end
	return o
end
M.PIV = PIV

-- Поза → где деталь стоит относительно той, к которой прикреплена.
-- Клиент переводит это в Motor6D.Transform: C0:Inverse() * place * C1.
local REST_ARM = { R = Vector3.new(1.5, 3, 0), L = Vector3.new(-1.5, 3, 0) }
function M.places(o)
	local up = Vector3.new(0, 3, 0)
	local torso = CFrame.new(-up) * o.torso * CFrame.new(up)
	local foot = (o.torso * CFrame.new(up)):Inverse()
	local function armAt(s) return CFrame.new(PIV[s] - up) * o[s] * CFrame.new(REST_ARM[s] - PIV[s]) end
	return {
		RootJoint = torso,
		Neck = CFrame.new(0, 1, 0) * o.head * CFrame.new(0, 0.5, 0),
		["Right Shoulder"] = armAt("R"),
		["Left Shoulder"] = armAt("L"),
		["Right Hip"] = foot * CFrame.new(0.5, 1, 0),
		["Left Hip"] = foot * CFrame.new(-0.5, 1, 0),
	}
end
return M
