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
local function mix(a, b, k)
	local v = {}
	for name, x in pairs(a) do v[name] = x + (b[name] - x) * k end
	return v
end
local STAND = pose({ rx = 4, lx = 4 })
-- на одно колено: таз ниже, одна нога впереди, другая назад
local KNEEL = pose({ py = -0.85, bx = -14, kl = 95, kr = -62, rx = 52, lx = 52, rz = -8, lz = 8, hr = -16 })
local BEND = pose({ py = -0.3, bx = -34, kl = 44, kr = 40, rx = 40, lx = 18, hr = -10 })
local SHOW = pose({ py = -0.85, bx = 2, kl = 74, kr = -76, rx = 62, lx = 62, rz = 34, lz = -34, hr = 8 })

-- подход: поза и на сколько он ещё не дошёл
function M.walk(t)
	local left = math.max(0, M.WALK - 0.35 - t) * M.SPEED
	local go = 1 - smooth((t - (M.WALK - 0.6)) / 0.35)
	local s = math.sin(t * M.SPEED * 1.18) * 30 * go
	return mix(STAND, pose({ kr = s, kl = -s, rx = 6, lx = s * 0.8, by = s * 0.1, bx = -3 }), math.max(go, 0.001)), left, go
end

-- разговор: дышит, кивает и благодарно прижимает руку к груди на первой реплике
function M.talk(t)
	local v = mix(STAND, pose({ rx = 74, rz = -46, ry = 0, lx = 6, bx = -7, hr = -7 }), smooth((t - .3) / .5) * (1 - smooth((t - 3.2) / .6)))
	v.hr += math.sin(t * 1.7) * 2.5
	v.hy += math.sin(t * .8) * 4
	v.lx += math.sin(t * 1.3) * 2
	return v
end

-- распаковка: поза, где чемодан (0 — в руке, 1 — на палубе), крышка, снасти
function M.unpack(t)
	local down, kneel = smooth(t / .7), smooth((t - .8) / .6)
	local open, out = smooth((t - 1.6) / .7), smooth((t - 2.5) / 1.1)
	local v = mix(mix(STAND, BEND, down), KNEEL, kneel)
	-- таз опускается позже, чем разойдутся ноги: иначе ступня проходит сквозь палубу
	v.py = BEND.py * down * .4 + (KNEEL.py - BEND.py * .4) * kneel ^ 2.6
	v = mix(v, SHOW, smooth((t - 2.6) / .8))
	v.rx += math.sin(math.clamp((t - 1.6) / .7, 0, 1) * math.pi) * 34
	return v, down, open, out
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
