--[[
	MerchantAnim — анимации торговца кодом, без публикации ассетов.

	Почему кодом: в неопубликованном плейсе AnimationId молча не играет, а поза,
	записанная прямо в Motor6D.Transform, работает везде (см. ANIMATIONS.md проекта).

	Риг торговца: R6 на Motor6D, у всех C0/C1 нулевой поворот, лицо смотрит в +Z
	модели. Поэтому оси Transform совпадают с осями торса:
	  X — к ЛЕВОМУ боку торговца, Y — вверх, Z — вперёд (к покупателю).

	Знаки (проверены по геометрии рига, а не по чужим таблицам):
	  root.lean  +  наклон вперёд (поворот вокруг линии бёдер, ноги остаются вертикально)
	  root.twist +  грудь к левому боку
	  root.side  +  крен к левому боку
	  head.pitch +  кивок вниз;  head.yaw + взгляд к левому боку
	  arm.pitch  +  рука вперёд-вверх;  arm.out + рука в сторону от тела
	  arm.aim    — точка в пространстве торса (для ПРАВОЙ руки, левая зеркалится по X)
	  arm.plant  — "auto": ладонь на прилавок; Vector3: ладонь в эту мировую точку

	Клип = { duration, eval(t, ctx) -> params }. Сервер выбирает клип и пишет атрибуты
	модели, клиенты проигрывают одно и то же по серверному времени.
]]

local M = {}

local rad, sin, cos, sqrt, pi = math.rad, math.sin, math.cos, math.sqrt, math.pi
local clamp, max, abs, exp = math.clamp, math.max, math.abs, math.exp
local UP = Vector3.yAxis

M.FACES = { "Neutral", "Blink", "TalkA", "TalkO", "Delighted", "Curious" }
M.JOINTS = {
	Root = "RootJoint",
	Neck = "Neck",
	R = "Right Shoulder",
	L = "Left Shoulder",
	RL = "Right Hip",
	LL = "Left Hip",
}
M.BLEND = 0.35 -- секунд на переход между клипами
-- радиус монеты в стадах: кулак R6 шириной ~1 стад, монета мельче него теряется
M.COIN_RADIUS = 0.5
M.COIN_HALF_THICK = 0.05

-- ───────────────────────────── математика ─────────────────────────────

local function sm(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- ключи {t0, v0, t1, v1, ...}, между ключами сглаженно
local function keys(t, k)
	if t <= k[1] then
		return k[2]
	end
	for i = 1, #k - 2, 2 do
		local t1 = k[i + 2]
		if t <= t1 then
			local t0, v0, v1 = k[i], k[i + 1], k[i + 3]
			return v0 + (v1 - v0) * sm((t - t0) / (t1 - t0))
		end
	end
	return k[#k]
end

-- колокол с центром c, полушириной w и высотой a
local function bump(t, c, w, a)
	local d = abs(t - c)
	if d >= w then
		return 0
	end
	return a * 0.5 * (1 + cos(pi * d / w))
end

local function breath(t)
	return sin(t * 2 * pi / 3.4)
end

local function between(t, a, b)
	return t >= a and t < b
end

-- окно: 0 до a, плавно 1 к a+fi, держится до b, плавно 0 к b+fo
local function window(t, a, b, fi, fo)
	return sm((t - a) / (fi or 0.2)) * (1 - sm((t - b) / (fo or 0.2)))
end

M.sm, M.keys, M.bump = sm, keys, bump

local function rotBetween(a, b)
	a, b = a.Unit, b.Unit
	local d = a:Dot(b)
	if d > 0.99999 then
		return CFrame.identity
	end
	if d < -0.99999 then
		local ax = a:Cross(Vector3.xAxis)
		if ax.Magnitude < 1e-3 then
			ax = a:Cross(Vector3.zAxis)
		end
		return CFrame.fromAxisAngle(ax.Unit, pi)
	end
	return CFrame.fromAxisAngle(a:Cross(b).Unit, math.acos(d))
end

-- ───────────────────────────── риг ─────────────────────────────

function M.isRig(m)
	return m:IsA("Model")
		and m:FindFirstChild("HumanoidRootPart") ~= nil
		and m:FindFirstChild("Torso") ~= nil
		and m:FindFirstChild("RootJoint", true) ~= nil
end

-- Ищет торговца: сначала вверх от набора (если набор положили внутрь модели),
-- потом модель с именем Merchant где угодно в Workspace.
function M.findRig(from)
	local p = from
	while p and p ~= game do
		if M.isRig(p) then
			return p
		end
		p = p.Parent
	end
	for _, d in workspace:GetDescendants() do
		if d.Name == "Merchant" and M.isRig(d) then
			return d
		end
	end
	return nil
end

function M.rig(model)
	local r = { model = model, hrp = model:FindFirstChild("HumanoidRootPart"), j = {}, r0 = {} }
	for k, n in M.JOINTS do
		local m = model:FindFirstChild(n, true)
		if not (m and m:IsA("Motor6D") and m.Part0 and m.Part1) then
			return nil, "нет сустава " .. n
		end
		r.j[k] = m
	end
	-- масштаб считаем по детали, а не по Model:GetScale — так переживёт и ручной ресайз
	r.s = r.j.R.Part1.Size.Y / 1.6
	-- кончик кисти в системе детали руки (меш свисает ниже детали)
	r.handLocal = Vector3.new(0, -0.95, 0.05) * r.s
	-- вектор «плечо → кисть» в покое, в системе сустава
	r.r0.R = r.j.R.C1:PointToObjectSpace(r.handLocal)
	r.r0.L = r.j.L.C1:PointToObjectSpace(r.handLocal)
	return r
end

local function forward(r)
	return r.hrp.CFrame:VectorToWorldSpace(Vector3.zAxis)
end

-- Верх прилавка перед торговцем (мировая Y) или nil.
-- Ручная правка: атрибут модели CounterTopY (число).
function M.detectCounter(r)
	local manual = r.model:GetAttribute("CounterTopY")
	if typeof(manual) == "number" then
		return manual
	end
	local s = r.s
	local hrp = r.hrp.CFrame
	local torso = hrp * r.j.Root.C0 * r.j.Root.C1:Inverse()
	local shoulderY = (torso * r.j.R.C0).Y
	local fwd = forward(r)
	local side = hrp:VectorToWorldSpace(Vector3.xAxis)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { r.model }
	for _, pl in game:GetService("Players"):GetPlayers() do
		if pl.Character then
			table.insert(ignore, pl.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local best
	-- прилавок в Arsenal Shop начинается ~2 стада перед торговцем, ищем до 3
	for _, dz in { 1.0, 1.4, 1.8, 2.2, 2.6, 3.0 } do
		for _, dx in { -0.5, 0, 0.5 } do
			local origin = Vector3.new(torso.X, shoulderY + 0.3 * s, torso.Z) + fwd * dz * s + side * dx * s
			local hit = workspace:Raycast(origin, -UP * 4 * s, params)
			if hit and hit.Normal.Y > 0.7 then
				local y = hit.Position.Y
				if y > hrp.Y - 2.4 * s and y < shoulderY - 0.25 * s and (not best or y > best) then
					best = y
				end
			end
		end
	end
	return best
end

-- ───────────────────────────── сборка позы ─────────────────────────────

local function plantPoint(r, side, torsoCF, spec, top)
	local s = r.s
	local m = r.j[side]
	local pivot = (torsoCF * m.C0).Position
	local L = r.r0[side].Magnitude
	local hrp = r.hrp.CFrame
	local fwd = forward(r)
	local inward = hrp:VectorToWorldSpace(Vector3.xAxis) * (side == "R" and 1 or -1)
	local surface = (top or (pivot.Y - L * 0.9)) + (0.04 + (spec.hover or 0)) * s
	local dy = pivot.Y - surface
	if dy >= L then
		return pivot - UP * L
	end
	local b = (spec.inward or 0.2) * s
	local a = sqrt(max(L * L - dy * dy - b * b, 0))
	return Vector3.new(pivot.X, surface, pivot.Z) + fwd * a + inward * b
end

local function limbAngles(spec, mirror)
	if not spec then
		return CFrame.identity
	end
	return CFrame.Angles(-rad(spec.pitch or 0), 0, 0)
		* CFrame.Angles(0, 0, -mirror * rad(spec.out or 0))
		* CFrame.Angles(0, rad((spec.twist or 0) * mirror), 0)
end

local function armT(r, side, spec, torsoCF, out, top)
	if spec == nil then
		return CFrame.identity
	end
	local mirror = side == "R" and 1 or -1
	local T
	if spec.blend then
		local a = armT(r, side, spec.blend[1], torsoCF, out, top)
		local b = armT(r, side, spec.blend[2], torsoCF, out, top)
		T = a:Lerp(b, clamp(spec.blend[3], 0, 1))
	elseif spec.plant or spec.aim then
		local m = r.j[side]
		local target
		if spec.aim then
			target = Vector3.new(spec.aim.X * mirror, spec.aim.Y, spec.aim.Z) * r.s
		else
			local world = typeof(spec.plant) == "Vector3" and spec.plant or plantPoint(r, side, torsoCF, spec, top)
			out.plant[spec.tag or side] = world
			target = torsoCF:PointToObjectSpace(world)
		end
		T = rotBetween(r.r0[side], m.C0:PointToObjectSpace(target))
		if spec.twist then
			T = T * CFrame.fromAxisAngle(r.r0[side].Unit, rad(spec.twist * mirror))
		end
	else
		T = limbAngles(spec, mirror)
	end
	if spec.lift then
		T = CFrame.Angles(-rad(spec.lift), 0, 0) * T
	end
	return T
end

-- params -> { T = {Root, Neck, R, L, RL, LL}, torsoCF, plant }
function M.build(r, p, top)
	local out = { T = {}, plant = {} }
	if p.T then
		for k, v in p.T do
			out.T[k] = v
		end
	else
		local s = r.s
		local root = p.root or {}
		local R = CFrame.Angles(rad(root.lean or 0), rad(root.twist or 0), -rad(root.side or 0))
		local piv = Vector3.new(0, -0.95 * s, 0) -- линия бёдер
		out.T.Root = CFrame.new(0, (root.bob or 0) * s, (root.fwd or 0) * s)
			* CFrame.new(piv)
			* R
			* CFrame.new(-piv)
		local inv = R:Inverse() -- ноги остаются вертикальными при наклоне корпуса
		out.T.RL = inv * limbAngles(p.RL, 1)
		out.T.LL = inv * limbAngles(p.LL, -1)
		local h = p.head or {}
		out.T.Neck = CFrame.Angles(rad(h.pitch or 0), rad(h.yaw or 0), rad(h.roll or 0))
	end
	out.torsoCF = r.hrp.CFrame * r.j.Root.C0 * out.T.Root * r.j.Root.C1:Inverse()
	if not p.T then
		out.T.R = armT(r, "R", p.R, out.torsoCF, out, top)
		out.T.L = armT(r, "L", p.L, out.torsoCF, out, top)
	end
	return out
end

function M.torsoCF(r, rootT)
	return r.hrp.CFrame * r.j.Root.C0 * rootT * r.j.Root.C1:Inverse()
end

function M.handWorld(r, out, side)
	local m = r.j[side]
	return out.torsoCF * m.C0 * (out.T[side] or CFrame.identity) * m.C1:Inverse() * r.handLocal
end

function M.headCF(r, out)
	local m = r.j.Neck
	return out.torsoCF * m.C0 * (out.T.Neck or CFrame.identity) * m.C1:Inverse()
end

-- углы шеи (pitch, yaw), чтобы смотреть на мировую точку
function M.lookAngles(r, torsoCF, target)
	local n = r.j.Neck.C0.Position + Vector3.new(0, 0.7 * r.s, 0)
	local v = torsoCF:PointToObjectSpace(target) - n
	local yaw = math.atan2(v.X, v.Z)
	local pitch = math.atan2(-v.Y, Vector3.new(v.X, 0, v.Z).Magnitude)
	return clamp(pitch, rad(-35), rad(40)), clamp(yaw, rad(-75), rad(75))
end

-- ───────────────────────────── монета ─────────────────────────────

local cache = {}

local function handAt(r, clip, t, ctx, top, side)
	local key = clip.name .. ":h:" .. t .. side
	local v = cache[key]
	if not v then
		v = M.handWorld(r, M.build(r, clip.eval(t, ctx), top), side)
		cache[key] = v
	end
	return v
end

local function plantAt(r, clip, t, ctx, top, tag)
	local key = clip.name .. ":p:" .. t .. tag
	local v = cache[key]
	if not v then
		v = M.build(r, clip.eval(t, ctx), top).plant[tag]
		cache[key] = v
	end
	return v
end

function M.clearCache()
	table.clear(cache)
end

-- coin = { mode = "hidden" | "hand" | "air" | "spin", ... }
function M.coinCF(r, clip, t, p, out, ctx, top)
	local c = p.coin
	if not c or c.mode == "hidden" then
		return nil
	end
	local s = r.s
	local rot = r.hrp.CFrame.Rotation
	local side = c.side or "R"
	if c.mode == "hand" then
		-- монета стоит ребром перед костяшками, лицом к покупателям
		-- (плашмя или внутри кулака её спереди не видно — проверено в Play)
		-- spin — поворот вокруг вертикали (торговец вертит монету)
		return CFrame.new(M.handWorld(r, out, side) + (forward(r) * 0.55 + UP * 0.35) * s)
			* rot
			* CFrame.Angles(0, c.spin or 0, 0)
	elseif c.mode == "air" then
		local a = handAt(r, clip, c.tl, ctx, top, side)
		local b = handAt(r, clip, c.tc, ctx, top, side)
		local u = clamp((t - c.tl) / (c.tc - c.tl), 0, 1)
		local pos = a:Lerp(b, u) + forward(r) * 0.55 * s + UP * (0.35 * s + c.h * s * 4 * u * (1 - u))
		-- кувыркается вокруг поперечной оси; целое число оборотов — ловится так же, ребром
		return CFrame.new(pos) * rot * CFrame.Angles(u * c.turns * 2 * pi, 0, 0)
	elseif c.mode == "spin" then
		local spot = plantAt(r, clip, c.spotT, ctx, top, c.tag or "spot")
		if not spot then
			return nil
		end
		spot -= UP * 0.04 * s
		local rr, th = M.COIN_RADIUS * s, M.COIN_HALF_THICK * s
		local h = rr * cos(c.tilt) + th * sin(c.tilt)
		-- tilt = 0 — стоит на ребре, tilt = 90° — лежит
		return CFrame.new(spot + UP * h) * rot * CFrame.Angles(0, c.ang, 0) * CFrame.Angles(c.tilt, 0, 0)
	end
	return nil
end

-- ───────────────────────────── позы ─────────────────────────────

-- руки за спиной (цельная R6-рука «на пояс» выглядит растопыренной, проверено расчётом)
local HIP = { pitch = -26, out = -16, twist = 15 }
local REST = { pitch = 6, out = 4 }

-- кисть с монетой: над прилавком на 0.55 стада, ближе к середине; d — щелчок кистью (°)
local function coinHand(c, d)
	if c.counter then
		return { plant = "auto", inward = 0.6, hover = 0.3, tag = "coin", lift = d }
	end
	return { pitch = 55 + (d or 0), out = -12, twist = -10 }
end

-- базовая поза «облокотился на прилавок»; amt 0..1 — насколько наклонился
local function lean(t, c, amt)
	amt = amt or 1
	local b = breath(t)
	if c.counter then
		return { lean = 17 * amt + 1.2 * b, side = 3 * amt, twist = -6 * amt, bob = 0.015 * b }
	end
	return { lean = 4 * amt + 0.8 * b, side = 2 * amt, twist = -4 * amt, bob = 0.015 * b }
end

local function leftRest(c)
	return c.counter and { plant = "auto", inward = 0.12 } or HIP
end

-- ───────────────────────────── клипы ─────────────────────────────

M.clips = {}

local function clip(name, def)
	def.name = name
	M.clips[name] = def
	return def
end

-- 1. Облокотился, подбрасывает монету и ловит (главная анимация ожидания)
local FLIPS = {
	-- запуск, полёт, высота, обороты, куда смотрит
	{ 0.9, 0.6, 1.3, 3, "coin" },
	{ 2.9, 0.6, 1.2, 3, "player" }, -- второй бросок — не глядя, на игрока
	{ 4.8, 0.85, 2.2, 5, "coin" }, -- третий выше, провожает взглядом
}
clip("CoinFlip", {
	kind = "idle",
	weight = 3,
	duration = 7.0,
	eval = function(t, c)
		local d, coin = 0, { mode = "hand" }
		local look, lookCoin = 0.35, 0
		for _, f in FLIPS do
			local L, T, h, turns, watch = f[1], f[2], f[3], f[4], f[5]
			local C = L + T
			-- присел кистью → щелчок вверх → амортизация при ловле
			d += bump(t, L - 0.16, 0.12, -10) + bump(t, L - 0.03, 0.08, 16) + bump(t, C + 0.07, 0.12, -9)
			if t >= L and t < C then
				coin = { mode = "air", tl = L, tc = C, h = h, turns = turns }
			end
			if watch == "coin" then
				lookCoin = max(lookCoin, window(t, L - 0.1, C, 0.15, 0.3))
			else
				look = max(look, window(t, L - 0.4, C + 0.6, 0.3, 0.4))
			end
		end
		local face = "Neutral"
		if between(t, 4.85, 5.65) then
			face = "Curious"
		elseif between(t, 5.85, 6.6) then
			face = "Delighted"
		end
		return {
			root = lean(t, c),
			R = coinHand(c, d),
			L = leftRest(c),
			head = { pitch = 8 + bump(t, 6.1, 0.3, -6), yaw = -4, roll = 3 },
			look = look,
			lookCoin = lookCoin,
			coin = coin,
			face = face,
		}
	end,
})

-- 2. Крутит монету волчком на прилавке, смотрит, прихлопывает
clip("CoinSpin", {
	kind = "idle",
	weight = 2,
	needsCounter = true,
	duration = 6.4,
	eval = function(t, c)
		local spot = { plant = "auto", inward = 0.55, tag = "spot", twist = bump(t, 0.65, 0.12, 70) }
		local beside = { plant = "auto", inward = 0.05, tag = "beside" }
		local R
		if t < 0.55 then
			R = { blend = { coinHand(c), spot, sm(t / 0.55) } }
		elseif t < 4.1 then
			R = { blend = { spot, beside, sm((t - 0.75) / 0.35) } }
		elseif t < 4.9 then
			R = { blend = { beside, spot, sm((t - 4.1) / 0.3) }, lift = bump(t, 4.25, 0.15, 28) }
		else
			R = { blend = { spot, coinHand(c), sm((t - 4.9) / 0.6) } }
		end

		local coin
		local T0 = 0.72
		if t < T0 then
			coin = { mode = "hand" }
		elseif t < 4.42 then
			local tilt, ang
			local A1 = 22 * (3.0 - T0)
			if t < 3.0 then
				tilt, ang = rad(4 + 18 * sm((t - T0) / 2.28)), 22 * (t - T0)
			elseif t < 3.75 then
				local v = t - 3.0
				local q = v / 0.75
				tilt, ang = rad(22 + 67 * q * q), A1 + 22 * v + 20 * v * v -- заваливается и ускоряет прецессию
			else
				local v = t - 3.75
				tilt = rad(90 - 4 * exp(-v * 8) * abs(cos(v * 40))) -- дребезг и замирает
				ang = A1 + 27.75 + 9 * (1 - exp(-5 * v))
			end
			coin = { mode = "spin", spotT = 0.5, tag = "spot", tilt = tilt, ang = ang }
		elseif t < 4.95 then
			coin = { mode = "hidden" } -- под ладонью
		else
			coin = { mode = "hand" }
		end

		local face = "Neutral"
		if between(t, 1.0, 4.3) then
			face = "Curious"
		elseif between(t, 4.38, 4.6) then
			face = "TalkO"
		elseif between(t, 4.6, 5.9) then
			face = "Delighted"
		end
		return {
			root = lean(t, c, 1 + 0.2 * window(t, 1.0, 4.3, 0.5, 0.3)),
			R = R,
			L = leftRest(c),
			head = { pitch = 10, roll = 4 },
			look = 0.25 + 0.75 * window(t, 4.6, 5.7, 0.3, 0.4),
			lookCoin = window(t, 0.6, 4.45, 0.2, 0.2),
			coin = coin,
			face = face,
		}
	end,
})

-- 3. Выпрямляется, разглядывает монету на вытянутой руке, вертит её,
--    подкидывает щелчком и прислушивается к звону, довольно кивает.
-- Ко рту монету НЕ подносим: цельная R6-рука длиной 1.8 от плеча в любой позе у рта
-- пробивает лицо кулаком (расчёт: кулак уходил в голову на 0.2–0.5 стада).
-- Держит на вытянутой руке сбоку, на уровне глаз: кулак в 0.5 стада от головы,
-- монета справа от лица и не закрывает его покупателям (прямо перед лицом закрывала).
local INSPECT = Vector3.new(-1.9, 1.3, 1.2)
clip("CoinInspect", {
	kind = "idle",
	weight = 1.5,
	duration = 5.4,
	eval = function(t, c)
		local up = window(t, 0.1, 4.7, 0.5, 0.6) -- 1 = выпрямился
		local root = lean(t, c, 1 - 0.75 * up)
		root.lean += 5 * window(t, 0.9, 2.2, 0.3, 0.3) -- подался к монете
		-- щелчок монетой вверх и ловля
		local d = bump(t, 2.33, 0.08, 10) + bump(t, 2.95, 0.1, -7)
		local inspect = { aim = INSPECT, lift = d }
		local R
		if t < 2.0 then
			R = { blend = { coinHand(c), inspect, sm((t - 0.3) / 0.55) } }
		else
			R = { blend = { inspect, coinHand(c), sm((t - 4.0) / 0.6) } }
		end
		local coin = { mode = "hand" }
		if between(t, 0.9, 2.1) then
			-- вертит монету вокруг вертикали: туда-обратно, к 2.1 снова лицом к зрителям
			coin = { mode = "hand", spin = sin((t - 0.9) / 1.2 * pi * 2) * 1.2 }
		elseif between(t, 2.35, 2.9) then
			coin = { mode = "air", tl = 2.35, tc = 2.9, h = 0.9, turns = 2 }
		end
		local face = "Neutral"
		if between(t, 0.8, 2.3) then
			face = "Curious"
		elseif between(t, 2.9, 3.05) then
			face = "TalkO" -- «дзынь»
		elseif between(t, 3.05, 4.1) then
			face = "Delighted"
		end
		return {
			root = root,
			R = R,
			L = { blend = { leftRest(c), HIP, up } },
			head = {
				pitch = 4 + bump(t, 3.4, 0.18, 9) + bump(t, 3.7, 0.18, 9),
				roll = 10 * window(t, 0.9, 2.0, 0.2, 0.3) - 14 * window(t, 2.4, 3.0, 0.15, 0.3), -- ухом к звону
			},
			look = 0.3 + 0.7 * window(t, 3.3, 4.1, 0.2, 0.3),
			lookCoin = window(t, 0.6, 3.1, 0.2, 0.25),
			coin = coin,
			face = face,
		}
	end,
})

-- 4. Выпрямился, руки на пояс, осматривается и замечает игрока
clip("LookAround", {
	kind = "idle",
	weight = 1.5,
	duration = 6.0,
	eval = function(t, c)
		local up = window(t, 0.05, 5.35, 0.55, 0.6)
		local yaw = keys(t, { 0.8, 0, 1.3, 42, 2.1, 42, 2.6, -38, 3.3, -38, 3.7, 0 })
		local root = lean(t, c, 1 - up)
		root.twist += yaw * 0.25
		local face = "Neutral"
		if between(t, 3.8, 4.4) then
			face = "Curious"
		elseif between(t, 4.4, 5.3) then
			face = "Delighted"
		end
		return {
			root = root,
			R = { blend = { coinHand(c), HIP, up } },
			L = { blend = { leftRest(c), HIP, up } },
			RL = { out = 3 * up },
			LL = { out = 3 * up },
			head = { pitch = 2 + bump(t, 4.6, 0.2, 10), yaw = yaw * 0.75 },
			look = window(t, 3.7, 5.2, 0.3, 0.4),
			coin = { mode = up > 0.6 and "hidden" or "hand" },
			face = face,
		}
	end,
})

-- ── меню ──

-- Слушает покупателя: обе руки на прилавке, кивает
clip("Listen", {
	kind = "attend",
	duration = 4.5,
	eval = function(t, c)
		local arm = c.counter and { plant = "auto", inward = 0.15 } or HIP
		return {
			root = lean(t, c, 0.8),
			R = arm,
			L = arm,
			head = {
				pitch = bump(t, 1.5, 0.18, 10) + bump(t, 1.85, 0.18, 8) + bump(t, 3.3, 0.2, 9),
				roll = 4 * sin(t * 0.8),
			},
			look = 1,
			coin = { mode = "hidden" },
			face = between(t, 3.25, 3.4) and "TalkA" or "Neutral",
		}
	end,
})

-- Покупка: «да!» — руки вверх, подпрыгнул, высоко подбросил монету и поймал
local V_UP = { pitch = 160, out = 30 }
local ARMS_IN = { pitch = 15, out = -5 }
clip("Celebrate", {
	kind = "react",
	duration = 3.0,
	-- эффекты клиента: { время, эмиттер, сколько частиц }
	-- "cash" — купюры взрывом вокруг торговца, когда он вскидывает руки;
	-- "sparkle" — золотые искры (и ещё горсть, когда ловит монету)
	fx = {
		{ 0.32, "cash", 26 },
		{ 0.32, "sparkle", 30 },
		{ 2.55, "sparkle", 18 },
	},
	eval = function(t, c)
		local shake = between(t, 0.6, 1.2) and 8 * sin(t * 40) or 0
		local v = { pitch = V_UP.pitch + shake, out = V_UP.out }
		local d = bump(t, 1.45, 0.12, -10) + bump(t, 1.57, 0.08, 16) + bump(t, 2.62, 0.12, -9)
		local R, L
		if t < 1.2 then
			R = { blend = { ARMS_IN, v, sm((t - 0.2) / 0.2) } }
			L = R
		else
			R = { blend = { v, coinHand(c, d), sm((t - 1.2) / 0.3) } }
			L = { blend = { v, HIP, sm((t - 1.2) / 0.35) } }
		end
		local coin = { mode = "hidden" }
		if t >= 1.35 then
			coin = (t >= 1.6 and t < 2.55) and { mode = "air", tl = 1.6, tc = 2.55, h = 3.0, turns = 7 }
				or { mode = "hand" }
		end
		return {
			root = {
				lean = keys(t, { 0, 4, 0.2, 8, 0.4, -8, 1.2, -4, 1.5, 4 }),
				bob = keys(t, { 0, 0, 0.2, -0.12, 0.32, 0 }) + bump(t, 0.4, 0.18, 0.18),
			},
			R = R,
			L = L,
			head = { pitch = -15 * window(t, 0.3, 1.1, 0.15, 0.2) + bump(t, 2.8, 0.15, 10) },
			look = max(1 - window(t, 0.25, 2.65, 0.1, 0.1), 0),
			lookCoin = window(t, 1.55, 2.6, 0.1, 0.15),
			coin = coin,
			face = between(t, 0.25, 0.6) and "TalkO" or "Delighted",
		}
	end,
})

-- Не хватает денег: качает головой и разводит руками
local SHRUG = { pitch = 28, out = 24, twist = -60 }
clip("Decline", {
	kind = "react",
	duration = 2.4,
	eval = function(t, c)
		local env = window(t, 0.15, 1.6, 0.25, 0.4)
		return {
			root = { lean = 4, bob = 0.06 * env },
			R = { blend = { REST, SHRUG, env } },
			L = { blend = { REST, SHRUG, env } },
			head = { yaw = 20 * sin((t - 0.2) * 2 * pi * 2.2) * env, pitch = -4 * env, roll = 8 * env },
			look = 0.45,
			coin = { mode = "hidden" },
			face = between(t, 0.3, 0.45) and "TalkA" or (env > 0.3 and "Curious" or "Neutral"),
		}
	end,
})

-- Закрыли меню: козырнул двумя пальцами
local SALUTE = { aim = Vector3.new(-0.55, 2.15, 0.8) }
local SALUTE_OUT = { pitch = 95, out = 35 }
clip("Farewell", {
	kind = "react",
	duration = 2.0,
	eval = function(t, c)
		local R
		if t < 0.95 then
			R = { blend = { REST, SALUTE, sm(t / 0.3) } }
		elseif t < 1.3 then
			R = { blend = { SALUTE, SALUTE_OUT, sm((t - 0.95) / 0.2) } }
		else
			R = { blend = { SALUTE_OUT, REST, sm((t - 1.3) / 0.5) } }
		end
		return {
			root = { lean = 2 + breath(t) },
			R = R,
			L = HIP,
			head = { pitch = bump(t, 0.75, 0.2, 10) },
			look = 1,
			coin = { mode = "hidden" },
			face = "Delighted",
		}
	end,
})

-- Запасные версии для клипов из MerchantClips (если модуля в плейсе нет)
clip("Greet", {
	kind = "greet",
	duration = 2.6,
	eval = function(t, c)
		local env = window(t, 0.1, 2.0, 0.3, 0.4)
		return {
			root = { lean = 2 },
			R = { blend = { REST, { pitch = 150, out = 28 + 14 * sin(t * 9) }, env } },
			L = HIP,
			look = 1,
			coin = { mode = "hidden" },
			face = "Delighted",
		}
	end,
})
clip("Pitch", {
	kind = "attend",
	duration = 3.0,
	eval = function(t, c)
		return {
			root = { lean = 5 + 2 * sin(t * 2) },
			R = { pitch = 40 + 15 * sin(t * 3.1), out = 10 },
			L = { pitch = 30 + 12 * sin(t * 2.3 + 1), out = 10 },
			look = 1,
			coin = { mode = "hidden" },
			face = ({ "TalkA", "Neutral", "TalkO", "TalkA", "Neutral" })[math.floor(t * 9) % 5 + 1],
		}
	end,
})
clip("Show", {
	kind = "attend",
	duration = 2.4,
	eval = function(t, c)
		return {
			root = { lean = 3, twist = 15 * window(t, 0.3, 1.9, 0.3, 0.4) },
			R = { blend = { REST, { pitch = 85, out = 40 }, window(t, 0.3, 1.9, 0.3, 0.4) } },
			L = HIP,
			look = 0.6,
			coin = { mode = "hidden" },
			face = "Curious",
		}
	end,
})

-- ───────────────────── клипы из ReplicatedStorage.MerchantClips ─────────────────────
-- Там лежат мировые CFrame деталей (дельты от позы покоя, модель в начале координат).
-- Переводим в Transform суставов: T = C0⁻¹ · (D0·R0)⁻¹ · (D1·R1) · C1.

M.LEGACY = {
	Greet = { src = "Welcome", look = 0.7 },
	Pitch = { src = "SalesPitch", look = 0.85 },
	Show = { src = "ShowItem", look = 0.6 },
}
local PART_ORDER = { "Torso", "Head", "Right Arm", "Left Arm", "Right Leg", "Left Leg" }
local JOINT_OF = { Torso = "Root", Head = "Neck", ["Right Arm"] = "R", ["Left Arm"] = "L", ["Right Leg"] = "RL", ["Left Leg"] = "LL" }
local HRP_REST = CFrame.new(0, 3.25, 0) -- где стоял корень, когда клипы записывались

local legacyRows
local function legacySource()
	if legacyRows == nil then
		legacyRows = false
		local m = game:GetService("ReplicatedStorage"):FindFirstChild("MerchantClips")
		if m and m:IsA("ModuleScript") then
			local ok, res = pcall(require, m)
			if ok and type(res) == "table" then
				legacyRows = res
			end
		end
	end
	return legacyRows or nil
end

-- длительности (нужны и серверу)
function M.prepareDurations()
	local rows = legacySource()
	if not rows then
		return false
	end
	for name, info in M.LEGACY do
		local src = rows[info.src]
		if src and #src > 1 then
			M.clips[name].duration = (#src - 1) / 30
		end
	end
	return true
end

-- кадры (только клиенту — нужен риг)
function M.loadLegacy(r)
	local rows = legacySource()
	if not rows then
		return false
	end
	M.prepareDurations()
	local s = r.s
	local function un(cf)
		return cf - cf.Position + cf.Position / s
	end
	local function rescale(cf)
		return cf - cf.Position + cf.Position * s
	end
	local C0, C1 = {}, {}
	for part, k in JOINT_OF do
		C0[part], C1[part] = un(r.j[k].C0), un(r.j[k].C1)
	end
	local torsoRest = HRP_REST * C0.Torso * C1.Torso:Inverse()
	local rest = { Torso = torsoRest }
	for _, part in PART_ORDER do
		if part ~= "Torso" then
			rest[part] = torsoRest * C0[part] * C1[part]:Inverse()
		end
	end
	for name, info in M.LEGACY do
		local src = rows[info.src]
		if src and #src > 1 then
			local frames = table.create(#src)
			for i, row in src do
				local D = {}
				for k, part in PART_ORDER do
					D[part] = CFrame.new(table.unpack(row[1][k]))
				end
				local torsoPosed = D.Torso * rest.Torso
				local T = { Root = rescale(C0.Torso:Inverse() * HRP_REST:Inverse() * torsoPosed * C1.Torso) }
				for _, part in PART_ORDER do
					if part ~= "Torso" then
						T[JOINT_OF[part]] =
							rescale(C0[part]:Inverse() * torsoPosed:Inverse() * (D[part] * rest[part]) * C1[part])
					end
				end
				frames[i] = { T = T, face = row[2] }
			end
			local def = M.clips[name]
			def.eval = function(t, c)
				local p = clamp(t * 30, 0, #frames - 1)
				local i = math.floor(p)
				local a, b = frames[i + 1], frames[math.min(i + 2, #frames)]
				local u = p - i
				local T = {}
				for k, v in a.T do
					T[k] = v:Lerp(b.T[k], u)
				end
				return { T = T, face = a.face, look = info.look, coin = { mode = "hidden" } }
			end
		end
	end
	M.clearCache()
	return true
end

-- ───────────────────────────── расписание ─────────────────────────────

M.ATTEND = { "Listen", "Pitch", "Listen", "Show" }

function M.idleNames(hasCounter)
	local list = {}
	for name, def in M.clips do
		if def.kind == "idle" and (hasCounter or not def.needsCounter) then
			table.insert(list, name)
		end
	end
	table.sort(list)
	return list
end

function M.pickIdle(hasCounter, last, rng)
	local list, total = {}, 0
	for _, name in M.idleNames(hasCounter) do
		if name ~= last then
			table.insert(list, name)
			total += M.clips[name].weight or 1
		end
	end
	local roll = (rng and rng:NextNumber() or math.random()) * total
	for _, name in list do
		roll -= M.clips[name].weight or 1
		if roll <= 0 then
			return name
		end
	end
	return list[#list] or "CoinFlip"
end

return M
