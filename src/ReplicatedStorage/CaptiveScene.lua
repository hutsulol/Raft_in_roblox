--------------------------------------------------------------------
-- CaptiveScene: позы и камеры сцены «освобождённый пришёл с чемоданом».
-- Чистый расчёт по времени: клиент кладёт позу в FishingRig, превью и тест
-- берут те же числа. Система координат сцены: начало — палуба под его ногами,
-- вперёд (−Z) — к игроку.
--------------------------------------------------------------------
local M = {}
local V = Vector3.new

M.WALK = 2.6      -- подходит с чемоданом
M.UNPACK = 5.2    -- ставит, садится, открывает, снасти наружу
M.SPEED = 5.2     -- студов в секунду

local function smooth(a) a = math.clamp(a, 0, 1) return a * a * (3 - 2 * a) end
M.smooth = smooth

local ZERO = { px = 0, py = 0, pz = 0, bx = 0, by = 0, bz = 0, hr = 0, hy = 0, hz = 0, rx = 0, ry = 0, rz = 0,
	lx = 0, ly = 0, lz = 0, kr = 0, kl = 0, sr = 0, sl = 0, lock = 0 }
local function pose(p)
	local v = table.clone(ZERO)
	for k, x in pairs(p) do v[k] = x end
	return v
end
local sin, cos, rad, deg = math.sin, math.cos, math.rad, math.deg
local STAND = pose({ rx = 4, rz = 8, lx = 6, lz = -3 })
-- Клиент может закрыть диалог посреди жеста. На вход распаковки
-- оставляем последнюю позу этой сцены, с нового подхода сбрасываем.
local lastTalk
local function beat(t, a, b, c, d)
	return smooth((t - a) / (b - a)) * (1 - smooth((t - c) / (d - c)))
end

-- Центр таза и наклон корпуса. Углы ног заданы относительно палубы.
local function hips(v, y, z, lean, right, left)
	v.py, v.pz = y + cos(rad(lean)) - 3, z + sin(rad(lean))
	v.bx, v.kr, v.kl = lean, right - lean, left - lean
	return v
end

-- Жёсткая стопа R6 перекатывается с пятки на носок. Держим на месте
-- внешнее ребро опорной ноги, таз и свободная нога идут вокруг него.
local distance = (M.WALK - .35) * M.SPEED
-- Начальный запас компенсирует разгон сглаживания FishingRig при 30 кадрах/с.
local halfStep = (distance + .35) / 14
-- Обратная функция stride для шести шагов и двух полушагов.
local STEP = math.asin((halfStep - .5) / math.sqrt(4.25)) + math.atan(.25)
local function stride(a)
	return 2 * sin(a) + math.sign(a) * .5 * (1 - cos(a))
end
function M.walk(t)
	lastTalk = nil
	t = math.clamp(t, 0, M.WALK)
	local pair = math.min(3, math.floor(t / .58))
	local u = t - pair * .58
	local right = u < .27
	local last = pair == 3 and not right
	u = math.min(1, right and u / .27 or (u - .27) / (last and .34 or .31))
	local side = right and 1 or -1
	local step = pair * 2 + (right and 0 or 1)
	local first = step == 0
	local phase = (step + u) * math.pi
	local go = 1 - smooth((t - 1.94) / .41)
	local a = STEP * (first and -u^2 or last and (1 - u)^2 or 1 - 2 * u)
	local pass = smooth((u - .105) / .62)
	local swing = a + STEP * ((first or last) and 2 or 4) * pass
	if not first then swing -= 2 * STEP end
	local left = (14 - 2 * step) * halfStep + stride(a)
	local roll = rad(right and -4.6 or 3.8) * sin(math.pi * u)
	local lean = rad((-5 + .9 * cos(phase * 2)) * go - 2 * beat(t, 2.08, 2.29, 2.3, M.WALK))
	local h = cos(lean) + 2 * cos(a) + .5 * math.abs(sin(a))
	local v = table.clone(STAND)
	v.px, v.py, v.pz = side * (1 - cos(roll)) - h * sin(roll), h * cos(roll) - side * sin(roll) - 3, sin(lean)
	local x, y, z = (CFrame.Angles(0, 0, roll) * CFrame.Angles(lean, 0, 0)):ToEulerAnglesXYZ()
	v.bx, v.by, v.bz = deg(x), deg(y), deg(z)
	v.kr, v.kl = deg((right and a or swing) - lean), deg((right and swing or a) - lean)
	v.lx += go * (5 + 24 * cos(phase - .23))
	v.rx += go * (4 - 7 * cos(phase - .82)) + 6 * beat(t, 2.08, 2.32, 2.33, M.WALK)
	v.rz += go * (3 - deg(roll) * .6)
	v.hr, v.hz = -v.bx - 5 * go + go * cos(phase + .3), -v.bz * .9
	v.hy = 4 * go * sin(t * 2)
	-- Корень движется равномерно до последней опоры. Остаток шага
	-- гасим в тазу: FishingRig сглаживает суставы, но не корень.
	local root = distance * math.max(0, 1 - t / 2.01)
	v.pz += left - root
	return v, root, go
end

-- Без номера реплики идём по общей шкале. С номером t отсчитывается от её начала.
function M.talk(t, line)
	local time = line and math.clamp(t, 0, 4) + (line - 1) * 4 or t
	local thanks = beat(time, .18, .95, 1.86, 2.85)
	local sea = beat(time, 4.35, 5.17, 5.95, 7.24)
	local offer = beat(time, 8.53, 9.4, 10.36, 11.48)
	local breath = sin(t * math.pi / 2) * smooth(t / .6)
	local v = table.clone(STAND)
	local bow = beat(time, .55, 1.12, 1.22, 1.92)
	v.lx += 77 * thanks + 74 * sea + 54 * offer + 2 * breath
	v.ly = 14 * offer
	v.lz += 33 * beat(time, .53, 1.03, 1.86, 2.32) - 27 * sea - 19 * offer
	v.rx += 6 * offer + breath
	v.rz += 14 * offer
	v.hr = -7 * bow + 3 * offer + 1.6 * breath - 9 * beat(time, 8, 8.45, 8.63, 9.32)
	v.hy = 5 * thanks + 23 * beat(time, 4.08, 4.94, 5.51, 6.7) - 14 * beat(time, 8, 8.52, 8.7, 9.45)
	v.hz = -4 * thanks + 3 * sea + 4 * offer
	hips(v, 2, 0, -6 * bow + 1.3 * breath + 2 * offer, 0, 0)
	lastTalk = table.clone(v)
	return v
end

-- Угол крышки, наклон спины и угол рук к вертикали. Сначала берёмся
-- за ближние углы, затем ладони следуют за плоскостью крышки.
local LID = {
	{ 0, -16, 55 }, { 24, -10.4, 52.5 }, { 46, -7, 48 },
	{ 60, -4.6, 60 }, { 75, 2.7, 75 }, { 90, 14.5, 90 },
	{ 98, 22.7, 98 }, { 105, 30, 98 },
}
local function lidPose(angle)
	for i = 2, #LID do
		local a, b = LID[i - 1], LID[i]
		if angle <= b[1] then
			local k = (angle - a[1]) / (b[1] - a[1])
			return a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k
		end
	end
end

-- Разворот с грузом. Ноги зафиксированы, правая рука обносит угол
-- и отпускает ручку перед тем, как чемодан перевалится на дно.
local function putDown(t, down)
	local v = table.clone(STAND)
	local wind = beat(t, 0, .17, .18, .4)
	local turn = smooth((t - .12) / .55)
	local arc = sin(math.pi * turn)
	local lift = math.clamp((down - .11) / .26, 0, .74)
	local back = smooth((t - 1.075) / .365)
	local x = 4 - 37 * turn + arc + 15 * lift - 11 * wind
	local y = 54 * turn - 10 * lift
	local z = 8 + 50 * turn + 6 * arc + 39 * lift
	v.bx = -22 * turn - arc + 5 * lift
	v.by = 45 * turn - 13 * lift
	v.bz = 19 * turn - 3 * arc + 16 * lift
	local body = CFrame.Angles(rad(v.bx), rad(v.by), rad(v.bz))
	local rx, ry, rz = (body:Inverse() * CFrame.Angles(rad(x), rad(y), rad(z))):ToEulerAnglesXYZ()
	v.rx, v.ry, v.rz = deg(rx), deg(ry), deg(rz)
	v.px = body.UpVector.X - .32 * turn + .15 * arc - .09 * lift
	v.py = body.UpVector.Y - 1
	v.pz = body.UpVector.Z - .66 * turn - .15 * arc + .31 * lift
	v.hr, v.hy, v.hz = -12 * wind - 33 * turn, -15 * wind - 38 * turn, -15 * turn
	v.lx += 12 * wind + 20 * turn
	v.lz -= 13 * turn
	for name, value in v do v[name] += (STAND[name] - value) * back end
	v.rx += 51 * back
	v.lx += 36 * back
	v.hr -= 18 * back
	v.lock = beat(t, 0, .1, 1.44, 1.52)
	return v
end

function M.unpack(t)
	local down = smooth((t - .66) / .62)
	if t <= 1.52 then
		local v = putDown(t, down)
		if lastTalk and t < .4 then
			local k = smooth(t / .4)
			for name, x in lastTalk do v[name] += (x - STAND[name]) * (1 - k) end
		end
		return v, down, 0, 0
	end
	local v = pose({ rx = 55, lx = 42, rz = 8, lz = -3 })
	local knee = smooth((t - 1.52) / .74)
	local reach = smooth((t - 1.52) / .74)
	local open = smooth((t - 2.38) / .98)
	local look = beat(t, 3.3, 3.85, 3.97, 4.58)
	local out = smooth((t - 3.95) / .81)
	local release = smooth((t - 3.39) / .37)
	local show = smooth((t - 3.91) / .74)
	local lean, arm = lidPose(open * 105)
	local bend = lean * reach + (-4 - lean) * smooth((t - 3.49) / .44) + 10 * show
	v.rx += (arm - bend - v.rx) * reach
	v.lx += (arm - bend - v.lx) * reach
	local close = smooth((t - 1.84) / .4)
	v.rz += (-5 - v.rz) * close
	v.lz += (5 - v.lz) * close
	local spread = 34 * release - 14 * show
	v.rz += spread
	v.lz -= spread
	v.rx += (53 - v.rx) * release + 39 * show
	v.lx += (51 - v.lx) * release + 46 * show
	v.hr = -18 + 5 * reach - 27 * open + 8 * look + 49 * show - 5 * beat(t, 4.55, 4.81, 4.86, 5.2)
	v.hy = 6 * look
	v.hz = -4 * show
	-- Сначала перекат на носки. Ступни отрываются, вес переходит на колени.
	local a = math.pi * .5 * knee
	local y = 2 * cos(a) + .5 * sin(a) + .19 * beat(knee, .23, .53, .58, 1) + .02 * knee
	local z = -math.min(.86, stride(a))
	v.px = .1 * smooth((knee - .26) / .63)
	return hips(v, y, z, bend, -90 * knee, -90 * knee), down, open, out
end

M.CASE = CFrame.new(0.1, 0, -3.35)   -- чемодан на палубе перед ним

-- Камеры: место и точка взгляда в координатах сцены, угол обзора.
-- Подход: чуть сбоку, лицо видно с первого шага.
function M.walkCam(t)
	local k = smooth(t / M.WALK)
	return V(-3.4 + k * .8, 4.2 + k * .5, -8.4 + k * 1.6), V(0, 3.1, 1.6 - 1.6 * k), 48
end
-- Крупный план: глаза в глаза, окно реплики снизу лица не закрывает.
function M.talkCam(t)
	local k = smooth(t / 14)
	return V(-1.15 + k * .25, 4.75, -4.3 + k * .5), V(.05, 4.15, 0), 40
end
function M.unpackCam(t)
	local k = smooth(t / M.UNPACK)
	return V(-4.4 + k * 1.2, 5 - k * .4, -9.6 + k * .9), V(.1, 2.15 + k * .1, -1.5), 46
end

-- Вид сверху на весь плот и клетки: half — половина большей стороны, студы.
-- Небольшой наклон, чтобы постройки читались, а не превращались в крыши.
function M.topCam(half, aspect)
	local fov = 50
	local fit = math.max(half, half / math.max(aspect or 1.6, .4) * 1.05) * 1.16 + 5
	local h = fit / math.tan(math.rad(fov / 2))
	-- сдвиг: сверху экрана заголовок, под ним клеток быть не должно
	local s = fit * .12
	return V(0, h, h * .24 - s), V(0, 0, h * .015 - s), fov
end

return M
