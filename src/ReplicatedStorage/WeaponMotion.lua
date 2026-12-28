--[[
	ДВИЖЕНИЯ С ТОПОРОМ И ОСТРОГОЙ. Чистая математика: сюда приходит, что делает
	персонаж, отсюда выходят повороты суставов. Ставит их WeaponMotion.client.

	Способ из туториала YorusDevs (prompt-to-animation): сначала ключевые позы и
	их время, замах держится, сам удар занимает 4–6 кадров, после удара тело
	чуть замирает; таз начинает, за ним грудь, плечо и кисть. R6 выводится из
	той же позы: брусок руки съезжает к локтю на 50 %, ноги к колену на 60 %.

	⚠️ ОРУЖИЕ ВЕДЁТ РУКУ, А НЕ НАОБОРОТ. Поза задаёт, где кулак и куда смотрит
	древко, а руки достраиваются к нему. Поэтому обе кисти держат топор, а лезвие
	всегда идёт вперёд удара.

	Числа поз — студы стандартного персонажа (корень на высоте 3 над полом),
	углы — градусы. Вперёд = -Z, вправо = +X, поворот влево — плюс.
	Древко: wp вверх, wy влево, wr — куда смотрит лезвие (0 вверх, 180 вниз,
	90 влево, -90 вправо).
]]
local M = {}
local rad, sin, cos, clamp = math.rad, math.sin, math.cos, math.clamp
local V, C = Vector3.new, CFrame.new
local TAU = math.pi * 2
local function yxz(x, y, z) return CFrame.fromEulerAnglesYXZ(rad(x), rad(y), rad(z)) end

-- момент касания у всех ударов топором один: по нему сервер засчитывает урон
M.AXE_HIT = 0.36
M.RELEASE = 0.12   -- бросок: кисть отпускает древко
M.STAB_HIT = 0.24

local REST = {
	px = 0, py = 0, pz = 0, hy = 0, hx = 0, hz = 0, cy = 0, cx = 0, cz = 0, ly = 0, lp = 0,
	gx = 1.35, gy = -.7, gz = -.7, wp = 20, wy = 0, wr = 0,
	ox = -1.6, oy = -1, oz = -.1, og = 0, os = .8,
	rx = .55, ry = 0, rz = .1, lx = -.55, lly = 0, lz = -.1, rt = 0, lt = 0,
}
local function pose(base, change)
	local o = table.clone(base)
	for k, v in change do o[k] = v end
	return o
end
M.REST = REST

-- ── стойки ──────────────────────────────────────────────
-- топор: в правой руке у бедра, обух назад, лезвие вперёд-вниз
local AXE = pose(REST, {
	hy = -10, cy = -6, cx = -4, ly = 0, gx = 1.42, gy = -.72, gz = -.62, wp = 38, wy = 14, wr = 150,
	ox = -1.62, oy = -.92, oz = -.28, rx = .72, rz = .42, lx = -.62, lz = -.38,
})
-- острога: древко почти стоймя, жало вверх-вперёд
local SPEAR = pose(REST, {
	hy = -8, cy = -6, cx = -2, gx = 1.42, gy = -.4, gz = -.75, wp = 58, wy = 4, wr = 0,
	ox = -1.6, oy = -.95, oz = -.2, rx = .68, rz = .36, lx = -.6, lz = -.34,
})
-- прицел: кулак за плечом, грудь отвёрнута, левая рука показывает на цель
local AIM = pose(REST, {
	py = -.16, pz = .16, hy = -34, hx = 3, cy = -30, cx = 7, cz = -4, ly = 4,
	gx = .98, gy = 1.22, gz = 1.02, wp = 0, wy = 0, wr = 0,
	ox = -.62, oy = .92, oz = -1.62, rx = .72, rz = .95, lx = -.5, lz = -.85, rt = -16, lt = 0,
})
M.stances = { axe = AXE, spear = SPEAR, aim = AIM }

-- ── удары ───────────────────────────────────────────────
local clips = {}
M.clips = clips
local function clip(name, length, rows) clips[name] = { length = length, rows = rows } end
local H = M.AXE_HIT

-- 1. Сверху вниз двумя руками: дерево, доски, голова
local up = pose(AXE, { py = .1, pz = .22, hy = -12, hx = 7, cy = -10, cx = 17, gx = .7, gy = 2.3, gz = .02,
	wp = 138, wy = -4, wr = 180, og = 1, os = .8, rx = .75, rz = .75, lx = -.5, lz = -.7, rt = -14, lp = 4 })
local down = pose(AXE, { py = -.42, pz = -.26, hy = 6, hx = -10, cy = 5, cx = -11, gx = .14, gy = -.27, gz = -2.28,
	wp = -14, wy = -11, wr = 180, og = 1, os = .84, rx = .8, rz = .8, lx = -.45, lz = -.95, rt = -26, lp = -4 })
clip("AxeChop", .86, {
	{ 0, AXE },
	{ .13, pose(up, { gx = .85, gy = .9, gz = -.62, wp = 82, wr = 172, py = -.14, cx = 3, hx = 0, os = .6 }) },
	{ .25, up },
	{ .30, pose(up, { py = 0, hx = -2, cx = 9, gy = 2.25, gz = -.45, wp = 118 }) },
	{ H, down },
	{ .40, pose(down, { gy = -.61, gz = -2.2, wp = -30, cx = -14, py = -.48 }) },
	{ .52, pose(down, { gy = -.57, gz = -2.18, wp = -27, cx = -13, py = -.45 }) },
	{ .70, pose(AXE, { py = -.16, cx = -7, gx = 1.3, gy = -.5, gz = -1.35, wp = 6, wy = 4, wr = 166, og = .3 }) },
	{ .86, AXE },
})

-- 2. Справа налево наискось
local right = pose(AXE, { px = .14, py = -.12, pz = .1, hy = -34, cy = -40, cx = 4, cz = -6, ly = 2, gx = 1.5, gy = .95, gz = .85,
	wp = 40, wy = -118, wr = 78, og = 0, ox = -.7, oy = .35, oz = -1.35, rx = .8, rz = .85, lx = -.5, lz = -.6, rt = -10 })
local mid = pose(AXE, { px = -.1, py = -.28, pz = -.12, hy = 12, cy = 16, cx = -10, cz = 5, gx = .72, gy = .12, gz = -1.62,
	wp = -4, wy = 12, wr = 96, og = 0, ox = -1.55, oy = -.1, oz = -.35, rx = .75, rz = .7, lx = -.65, lz = -.85, rt = -24 })
clip("AxeSlash", .8, {
	{ 0, AXE },
	{ .12, pose(right, { gx = 1.75, gy = .1, gz = -.1, wp = 62, wy = -60, wr = 120, hy = -20, cy = -22 }) },
	{ .25, right },
	{ .30, pose(right, { hy = -10, cy = -26, gx = 1.62, gy = .75, gz = -.35, wp = 24, wy = -70 }) },
	{ H, mid },
	{ .42, pose(mid, { hy = 28, cy = 34, gx = -.42, gy = -.35, gz = -1.35, wp = -16, wy = 78, ox = -1.7, oz = .3 }) },
	{ .54, pose(mid, { hy = 30, cy = 36, gx = -.5, gy = -.4, gz = -1.28, wp = -18, wy = 84, ox = -1.7, oz = .35 }) },
	{ .69, pose(AXE, { hy = 6, cy = 6, gx = .75, gy = -.55, gz = -1.05, wp = 14, wy = 34, wr = 128 }) },
	{ .8, AXE },
})

-- 3. Обратным ходом слева направо
local left = pose(AXE, { px = -.14, py = -.18, hy = 30, cy = 38, cx = -4, cz = 5, ly = 4, gx = -.5, gy = .62, gz = -1.12,
	wp = 24, wy = 112, wr = -84, og = 1, os = .7, rx = .7, rz = .25, lx = -.7, lz = -.6, rt = -10 })
local cross = pose(AXE, { px = .1, py = -.24, pz = -.14, hy = -8, cy = -12, cx = -8, cz = -4, gx = 1.2, gy = .3, gz = -1.5,
	wp = 0, wy = -8, wr = -92, og = 0, os = .7, ox = -.5, oy = -.86, oz = -1.49, rx = .75, rz = -.35, lx = -.6, lz = .65, lt = -20 })
clip("AxeBack", .82, {
	{ 0, AXE },
	{ .13, pose(left, { hy = 14, cy = 18, gx = .35, gy = -.05, gz = -1.25, wp = 22, wy = 48, wr = -30, og = .5 }) },
	{ .25, left },
	{ .30, pose(left, { hy = 10, cy = 26, gx = .1, gy = .58, gz = -1.42, wp = 14, wy = 72, og = .26, ox = -1.03, oy = -.85, oz = -.68 }) },
	{ H, cross },
	{ .42, pose(cross, { hy = -26, cy = -32, gx = 1.75, gy = .5, gz = -.35, wp = 12, wy = -82, ox = -.53, oy = -.87, oz = -1.58 }) },
	{ .54, pose(cross, { hy = -28, cy = -34, gx = 1.78, gy = .46, gz = -.25, wp = 14, wy = -88, ox = -.8, oy = -.89, oz = -.56 }) },
	{ .70, pose(AXE, { hy = -16, cy = -14, gx = 1.6, gy = -.4, gz = -.5, wp = 32, wy = -28, wr = -200 + 40 }) },
	{ .82, pose(AXE, { wr = 150 - 360 }) },
})
M.AXE_COMBO = { "AxeSlash", "AxeBack", "AxeChop" }

-- Укол двумя руками
local back = pose(SPEAR, { py = -.24, pz = .24, hy = -30, cy = -26, cx = 0, gx = 1.48, gy = -.12, gz = .38, wp = 3, wy = 40, wr = 0,
	og = 1, os = -1.48, rx = .72, rz = .9, lx = -.5, lz = -.6, rt = -12 })
local thrust = pose(SPEAR, { py = -.36, pz = -.85, hy = -26, cy = -29, cx = -12, gx = 1.38, gy = .1, gz = -1.52, wp = -4, wy = 29, wr = 0,
	og = 1, os = -1.16, rx = .7, rz = .85, lx = -.45, lz = -1.15, rt = -30 })
clip("SpearStab", .66, {
	{ 0, SPEAR }, { .09, pose(back, { gz = -.1, wp = 26, og = .6, os = -.9 }) }, { .175, back },
	{ M.STAB_HIT, thrust }, { .29, pose(thrust, { gz = -1.62, pz = -.88 }) }, { .37, pose(thrust, { gz = -1.52 }) },
	{ .52, pose(SPEAR, { cx = -5, gx = 1.5, gy = -.2, gz = -.75, wp = 28, wy = 22, og = .4, os = -.8 }) }, { .66, SPEAR },
})
clip("SpearDraw", .30, {
	{ 0, SPEAR }, { .13, pose(AIM, { hy = -20, cy = -14, gx = 1.5, gy = .62, gz = .05, wp = 34, oy = -.1, oz = -1.1 }) }, { .30, AIM },
})
-- Бросок: таз, грудь, плечо, кисть; отпускает на RELEASE
local let = pose(AIM, { py = -.2, pz = -.36, hy = 6, cy = 12, cx = -12, cz = 5, gx = .78, gy = 1.42, gz = -1.18,
	ox = -1.45, oy = -.25, oz = -.35, rx = .7, rz = .9, lx = -.45, lz = -1.05, rt = -30 })
clip("SpearThrow", .62, {
	{ 0, AIM },
	{ .05, pose(AIM, { pz = -.02, hy = -14, cy = -34, cx = 8, gx = 1.52, gy = 1.5, gz = .72, ox = -.9, oy = .6, oz = -1.4 }) },
	{ .09, pose(AIM, { pz = -.22, hy = -2, cy = -8, cx = 0, gx = 1.7, gy = 1.52, gz = -.42, ox = -1.2, oy = .15, oz = -.95 }) },
	{ M.RELEASE, let },
	{ .19, pose(let, { hy = 18, cy = 28, cx = -26, gx = -.05, gy = -.15, gz = -1.52 }) },
	{ .33, pose(let, { hy = 20, cy = 26, cx = -24, gx = -.35, gy = -.62, gz = -1.18, py = -.26 }) },
	{ .62, pose(SPEAR, { gx = .7, gy = -.35, gz = -1.35, ox = -.35, oy = -.55, oz = -1.2, cx = -8 }) },
})
-- Тянет верёвку обратно: руки перехватывают по очереди (повторяется)
clip("SpearHaul", .5, {
	{ 0, pose(SPEAR, { cx = -8, cy = 10, gx = 1.42, gy = -.1, gz = -1.55, wp = 20, ox = -.55, oy = -.6, oz = -.6 }) },
	{ .25, pose(SPEAR, { cx = 2, cy = -16, gx = 1.52, gy = -.4, gz = -.5, wp = 24, ox = -.45, oy = -.1, oz = -1.5 }) },
	{ .5, pose(SPEAR, { cx = -8, cy = 10, gx = 1.42, gy = -.1, gz = -1.55, wp = 20, ox = -.55, oy = -.6, oz = -.6 }) },
})
clips.SpearHaul.loop = true
local grab = pose(SPEAR, { cx = 6, cy = -20, hy = -16, gx = 1.45, gy = .55, gz = -.6, wp = 34 })
clip("SpearCatch", .34, { { 0, pose(grab, { cx = -4, cy = 0, gx = 1.45, gy = .35, gz = -1.45, wp = 16 }) }, { .12, grab }, { .34, SPEAR } })

-- плавная кривая через ключи, без перелёта за них
function M.sample(name, t)
	local c = clips[name]
	local r = c.rows
	t = c.loop and t % c.length or clamp(t, 0, c.length)
	local i = 1
	while i < #r - 1 and r[i + 1][1] <= t do i += 1 end
	local a, b = r[i], r[i + 1]
	local p, n = r[i - 1], r[i + 2]
	if c.loop then p, n = p or { r[#r - 1][1] - c.length, r[#r - 1][2] }, n or { r[2][1] + c.length, r[2][2] } end
	local span = b[1] - a[1]
	local u = clamp((t - a[1]) / span, 0, 1)
	local o = {}
	for k in REST do
		local va, vb = a[2][k], b[2][k]
		local d = (vb - va) / span
		local ma, mb = 0, 0
		if p then
			local q = (va - p[2][k]) / (a[1] - p[1])
			if q * d > 0 then ma = 2 * q * d / (q + d) end
		end
		if n then
			local q = (n[2][k] - vb) / (n[1] - b[1])
			if q * d > 0 then mb = 2 * q * d / (q + d) end
		end
		o[k] = (2 * u ^ 3 - 3 * u ^ 2 + 1) * va + (u ^ 3 - 2 * u ^ 2 + u) * span * ma
			+ (3 * u ^ 2 - 2 * u ^ 3) * vb + (u ^ 3 - u ^ 2) * span * mb
	end
	return o
end

function M.mix(a, b, k, keys)
	if k <= 0 then return a end
	local o = table.clone(a)
	for key in keys or REST do o[key] = a[key] + (b[key] - a[key]) * k end
	-- лезвие доворачивается короткой стороной, а не через полный круг
	if not keys then o.wr = a.wr + ((b.wr - a.wr + 180) % 360 - 180) * k end
	return o
end
local LEGS = { rx = 1, ry = 1, rz = 1, lx = 1, lly = 1, lz = 1, rt = 1, lt = 1 }
M.LEGS = LEGS
local UPPER = {}
for k in REST do if not LEGS[k] then UPPER[k] = 1 end end
M.UPPER = UPPER

-- ── шаг и бег ───────────────────────────────────────────
-- Стопа на опоре едет назад ровно со скоростью земли, поэтому не скользит.
function M.cadence(speed)
	return clamp(.62 + speed * .078, .8, 1.95)   -- циклов в секунду
end
local function foot(phase, duty, travel, lift)
	phase %= 1
	if phase < duty then return .5 - phase / duty, 0, 0 end
	local s = (phase - duty) / (1 - duty)
	local e = s * s * (3 - 2 * s)
	return -.5 + e, lift * sin(math.pi * s) ^ .8, sin(math.pi * s) * (1 - s)
end
-- vx, vz — скорость относительно пола в системе тела (вперёд = -Z)
function M.locomotion(kind, phase, vx, vz, clock)
	local base = M.stances[kind]
	local speed = math.sqrt(vx * vx + vz * vz)
	local go = clamp(speed / 3, 0, 1)
	local breath = sin(clock * 1.7)
	local idle = pose(base, { py = base.py + .018 * breath, cx = base.cx + .8 * breath, gy = base.gy + .025 * breath,
		cy = base.cy + 1.4 * sin(clock * .6), wp = base.wp + 1.2 * sin(clock * 1.7 - .6), oy = base.oy + .02 * breath })
	if go <= 0 then return idle end
	local run = clamp((speed - 7) / 7, 0, 1)
	run = run * run * (3 - 2 * run)
	local duty = .62 - .28 * run
	local travel = speed / M.cadence(speed) * duty
	local dx, dz = vx / speed, vz / speed
	local fr, lr, kr = foot(phase, duty, travel, .32 + .5 * run)
	local fl, ll, kl = foot(phase + .5, duty, travel, .32 + .5 * run)
	local a = phase * TAU
	local forward = -dz
	local swing = cos(a) * forward       -- +1: правая нога впереди
	local bob = cos(a * 2 + (run > .5 and .9 or .3))
	local p = pose(base, {
		px = .05 * sin(a) * (1 - run), py = -.07 - .13 * run - (.045 + .075 * run) * bob, pz = -.12 * run * forward,
		hy = (6 + 6 * run) * swing, hz = -(2 + 2 * run) * sin(a) - 3 * dx * run, hx = -(2 + 7 * run) * forward,
		cy = -(9 + 13 * run) * swing, cx = -(2 + 9 * run) * forward + 1.5 * bob * run, cz = (1.5 + 1.5 * run) * sin(a),
		rx = .5 + dx * fr * travel, rz = dz * fr * travel + .02, ry = lr, rt = -38 * kr - 16 * run * lr,
		lx = -.5 + dx * fl * travel, lz = dz * fl * travel + .02, lly = ll, lt = -38 * kl - 16 * run * ll,
	})
	if kind == "axe" then
		-- рука с топором ходит короче свободной: он тяжёлый и отстаёт от плеча
		local lag = cos(a - .35) * forward
		p.gx, p.gy, p.gz = 1.45 - .1 * run, -.72 + .28 * run + .06 * bob, -.5 - .1 * run + (.22 + .36 * run) * lag
		p.wp, p.wy, p.wr = 30 + 12 * run + (5 + 10 * run) * cos(a - .8), 12 + 8 * run, 150
		p.ox, p.oy, p.oz = -1.55 + .22 * run, -.95 + .5 * run - .12 * run * swing, -.25 - .1 * run - (.4 + .68 * run) * swing
	elseif kind == "spear" then
		local lag = cos(a - .3) * forward
		p.gx, p.gy, p.gz = 1.50, -.43 + .12 * run + .05 * bob, -.55 + (.14 + .2 * run) * lag
		p.wp, p.wy = 54 - 30 * run + 3 * cos(a - .8), 4
		p.ox, p.oy, p.oz = -1.55 + .2 * run, -.95 + .45 * run - .1 * run * swing, -.25 - (.4 + .6 * run) * swing
	else   -- прицел на ходу: верх спокоен, ноги шагают
		for k in UPPER do p[k] = base[k] end
		p.py = base.py - .05 - .035 * bob
		p.hy = base.hy + 4 * swing
	end
	return M.mix(idle, p, go)
end

-- Наклонить верх к точке прицела (градусы вверх)
function M.pitch(p, deg)
	local o = table.clone(p)
	local k = clamp(deg, -50, 50)
	local turn = CFrame.Angles(rad(k * .8), 0, 0)
	local g = V(0, .9, 0) + turn * V(p.gx, p.gy - .9, p.gz)
	local f = V(0, .9, 0) + turn * V(p.ox, p.oy - .9, p.oz)
	o.gx, o.gy, o.gz, o.ox, o.oy, o.oz = g.X, g.Y, g.Z, f.X, f.Y, f.Z
	o.cx += k * .3
	o.wp += deg
	o.lp += k * .8
	return o
end

-- ── скелет ──────────────────────────────────────────────
local function about(p0, c0, c1, turn)
	local at = C(c0.Position)
	return p0 * at * turn * at:Inverse() * c0 * c1:Inverse()
end
-- Поворот «рука вниз → вперёд → в сторону dir»: без перекрута в любой стороне, кроме спины
local function along(dir, frame)
	local d = frame:VectorToObjectSpace(dir)
	local f = V(0, 0, -1)
	local axis = f:Cross(d)
	local q = 1 + f:Dot(d)
	local fwd
	if q < 1e-3 then fwd = CFrame.Angles(math.pi, 0, 0)
	else
		local n = math.sqrt(axis:Dot(axis) + q * q)
		fwd = C(0, 0, 0, axis.X / n, axis.Y / n, axis.Z / n, q / n)
	end
	return frame.Rotation * fwd * CFrame.Angles(math.pi / 2, 0, 0)   -- локальный -Y смотрит в dir
end
-- то же для кости, которая в покое смотрит не вниз (плечо у R15 идёт наискось)
local function bone(dir, frame, axis)
	return along(dir, frame) * along(axis.Unit, CFrame.identity):Inverse()
end
-- нога: кратчайший поворот от «вниз», вверх стопами никто не ходит
local function down(dir, frame, axis)
	local d = frame:VectorToObjectSpace(dir)
	local f = axis.Unit
	local n = f:Cross(d)
	local q = 1 + f:Dot(d)
	local l = math.sqrt(n:Dot(n) + q * q)
	if l < 1e-3 then return frame.Rotation end
	return frame.Rotation * C(0, 0, 0, n.X / l, n.Y / l, n.Z / l, q / l)
end
local function bend(s, g, a, b, pole)
	local to = g - s
	local len = clamp(to.Magnitude, math.abs(a - b) + .02, a + b - .01)
	local dir = to.Magnitude > .001 and to.Unit or -Vector3.yAxis
	local side = pole - dir * pole:Dot(dir)
	side = side.Magnitude > .001 and side.Unit or dir:Cross(Vector3.xAxis).Unit
	local x = (len * len + a * a - b * b) / (2 * len)
	return s + dir * x + side * math.sqrt(math.max(0, a * a - x * x)), s + dir * len
end

--[[ rig = { r6, k (рост / стандарт), floor (корень над полом), j = { имя = {c0, c1} }, fist, sole }
     Возвращает: parts — CFrame деталей в системе корня, turn — Transform суставов, weapon. ]]
function M.solve(rig, p, pinHands)
	local k, j = rig.k, rig.j
	local parts, turn = {}, {}
	local function put(name, joint, p0, cf)
		local q = j[joint]
		parts[name] = cf
		turn[joint] = q[1]:Inverse() * p0:Inverse() * cf * q[2]
	end
	local root = CFrame.identity
	local hips = yxz(p.hx, p.hy, p.hz)
	local chest = yxz(p.cx, p.cy, p.cz)
	local move = V(p.px, p.py, p.pz) * k
	local upper, lower
	if rig.r6 then
		local rest = j.Root[1] * j.Root[2]:Inverse()
		local waist = C(0, -1 * k, 0)
		upper = C(move) * waist * hips * chest * waist:Inverse() * rest
		lower = upper
		put("Torso", "Root", root, upper)
	else
		local rest = j.Root[1] * j.Root[2]:Inverse()
		lower = C(rest.Position + move) * hips * rest.Rotation
		put("LowerTorso", "Root", root, lower)
		upper = about(lower, j.Waist[1], j.Waist[2], chest)
		put("UpperTorso", "Waist", lower, upper)
	end
	local look = yxz(p.lp, p.ly, 0)
	local rel = upper.Rotation:Inverse() * look
	local hx, hy = rel:ToEulerAnglesYXZ()
	put("Head", "Neck", upper, about(upper, j.Neck[1], j.Neck[2],
		CFrame.fromEulerAnglesYXZ(clamp(hx, -.7, .7), clamp(hy, -1.2, 1.2), 0)))

	-- кулаки
	local function arm(side, goal, pole)
		local x = side == "Right" and 1 or -1
		if rig.r6 then
			local s = upper * V(1.5 * x * k, .72 * k, 0)
			local elbow, g = bend(s, goal, .92 * k, .92 * k, pole)
			-- У ручного оружия контакт задают метки модели, в том числе у съёмной детали.
			if pinHands then g = goal end
			local top = s:Lerp(elbow, .5) + (s - elbow).Unit * .28 * k
			local cf = C(g) * along((g - top).Unit, upper)
			cf = cf * C(0, 1 * k, 0)
			local contact = side == "Right" and p.rightContact or p.leftContact
			if pinHands and contact then
				-- Верхняя грань под цевьём. Наклон задаём от плеча, а не от
				-- центра торца, иначе половина руки накрывает ствольную коробку.
				local up = p.handUp
				local delta = g - top
				local flat = delta - up * delta:Dot(up)
				if flat.Magnitude > .01*k then
					local rise = clamp(delta:Dot(up)/flat.Magnitude, -.045, .28)
					local dir = (flat.Unit + up * rise).Unit
					local right = dir:Cross(up).Unit
					local basis = CFrame.fromMatrix(Vector3.zero, right, -dir)
					local reach = side=="Right" and p.pull or p.tap
					if reach and reach>0 then basis = basis:Lerp(p.receiver,reach) end
					cf = C(g) * basis * C(-contact*k)
				else
					cf = C(g) * cf.Rotation * C(-contact*k)
				end
			end
			put(side .. " Arm", side .. "Shoulder", upper, cf)
			return g
		end
		local s0, e0, w0 = j[side .. "Shoulder"], j[side .. "Elbow"], j[side .. "Wrist"]
		local s = upper * s0[1].Position
		local a = (e0[1].Position - s0[2].Position).Magnitude
		local b = (w0[1].Position - e0[2].Position).Magnitude + rig.fist
		local elbow, g = bend(s, goal, a, b, pole)
		local ua = bone((elbow - s).Unit, upper, e0[1].Position - s0[2].Position)
		local la = bone((g - elbow).Unit, upper, w0[1].Position - e0[2].Position)
		local uc = C(s) * ua * C(-s0[2].Position)
		local lc = C(elbow) * la * C(-e0[2].Position)
		put(side .. "UpperArm", side .. "Shoulder", upper, uc)
		put(side .. "LowerArm", side .. "Elbow", uc, lc)
		put(side .. "Hand", side .. "Wrist", lc, C(lc * w0[1].Position) * la * C(-w0[2].Position))
		return g
	end
	local ru, uu, bk = upper.RightVector, upper.UpVector, -upper.LookVector
	-- локоть вниз-назад; рука над плечом — локоть уходит в сторону и вперёд
	local function pole(x, goal)
		local high = clamp((upper:PointToObjectSpace(goal).Y / k - .5) / 1.1, 0, 1)
		return (ru * x * .6 - uu + bk * .55):Lerp(ru * x * 1.1 - uu * .35 - bk * .8, high)
	end
	local fist = V(p.gx, p.gy, p.gz) * k
	local grip = arm("Right", fist, pole(1, fist))
	local weapon = C(grip) * yxz(p.wp, p.wy, p.wr)
	local free = V(p.ox, p.oy, p.oz) * k
	local onShaft = grip - weapon.LookVector * p.os * k
	local hold = free:Lerp(onShaft, clamp(p.og, 0, 1))
	local other = arm("Left", hold, pole(-1, hold))

	-- стопы
	local function leg(side, x, y, z, toe)
		local pole = lower.LookVector + V(side == "Right" and .12 or -.12, 0, 0)
		if rig.r6 then
			local s = lower * V((side == "Right" and .5 or -.5) * k, -1 * k, 0)
			local goal = V(x * k, -rig.floor + y * k, z * k)
			local knee = bend(s, goal, 1.02 * k, 1.02 * k, pole)
			local top = s:Lerp(knee, .6)
			local dir = (goal - top).Unit
			local cf = C(goal) * down(dir, lower, -Vector3.yAxis) * C(0, 1 * k, 0)
			put(side .. " Leg", side .. "Hip", lower, cf)
			return
		end
		local h, n, w = j[side .. "Hip"], j[side .. "Knee"], j[side .. "Ankle"]
		local s = lower * h[1].Position
		local a = (n[1].Position - h[2].Position).Magnitude
		local b = (w[1].Position - n[2].Position).Magnitude
		local pitch = yxz(toe, 0, 0)
		-- носок опущен — пятка поднята: щиколотка выше на плечо стопы
		local goal = V(x * k, -rig.floor + rig.sole + y * k + .45 * k * sin(rad(math.abs(toe))), z * k)
		local knee, g = bend(s, goal, a, b, pole)
		local ua = down((knee - s).Unit, lower, n[1].Position - h[2].Position)
		local la = down((g - knee).Unit, lower, w[1].Position - n[2].Position)
		local uc, lc = C(s) * ua * C(-h[2].Position), C(knee) * la * C(-n[2].Position)
		put(side .. "UpperLeg", side .. "Hip", lower, uc)
		put(side .. "LowerLeg", side .. "Knee", uc, lc)
		local yaw = CFrame.Angles(0, rad(p.hy * .4), 0)
		put(side .. "Foot", side .. "Ankle", lc, C(g) * yaw * pitch * C(-w[2].Position))
	end
	leg("Right", p.rx, p.ry, p.rz, p.rt)
	leg("Left", p.lx, p.lly, p.lz, p.lt)
	return { parts = parts, turn = turn, weapon = weapon, grip = grip, other = other, onShaft = onShaft }
end

return M
