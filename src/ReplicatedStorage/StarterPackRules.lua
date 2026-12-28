local Rules = {}

function Rules.state(s, event)
	if event == "buy" then s.owned = true end
	if event == "fold" then s.folded = true end
	if event == "expand" then s.folded = false end
	if event == "close" or s.blocked or s.owned then s.open = false
	elseif event == "open" and not s.folded then s.open = true end
	if s.owned or s.blocked then return "hidden" end
	if s.open then return "window" end
	return s.folded and "icon" or "banner"
end

function Rules.price(config, studio, info, ready)
	if config.ProductId <= 0 then
		return studio and (config.DraftPrice .. " Robux • черновик") or "СКОРО", false
	end
	if not info or type(info.PriceInRobux) ~= "number" or info.PriceInRobux <= 0
		or info.IsForSale == false then return "СКОРО", false end
	return info.PriceInRobux .. " Robux", ready == true
end

-- Координаты внутри DeviceSafeInsets. Нижняя полоса отведена под прыжок и стик.
function Rules.layout(w, h, navTop, pad, left)
	local portrait = w < h
	local top = pad + 54
	local bottom = math.min(navTop - 12, h - pad - (h < 500 and 154 or 206))
	local bw = math.clamp(math.min(w * .34, h * .36), 116, 232)
	local bh = math.min(math.floor(bw * 1.22), bottom - top)
	local right = left and (pad + 14 + bw) or (w - pad - 14)
	local y = math.clamp(h * (portrait and .52 or .42) - bh / 2, top, math.max(top, bottom - bh))
	local room = navTop - 10 - top
	local compact = room < 350
	local mw = math.min(w - pad * 2 - 30, compact and 604 or 488)
	local mh = math.min(room, compact and 280 or 434)
	return {
		fits = bh >= 100 and mh >= 210 and mw >= 290,
		banner = {x = left and pad + 14 or right - bw, y = y, w = bw, h = bh},
		fold = {x = left and right or right - bw - 44, y = y, w = 44, h = 44},
		icon = {x = left and pad + 14 or right - 50, y = y, w = 50, h = 50},
		window = {x = (w - mw) / 2, y = top + (room - mh) / 2, w = mw, h = mh},
		compact = compact,
	}
end

-- Витрина баннера: предметы сменяют друг друга. Рюкзак и пушка просто стоят,
-- ПП держит боец: вскидывает двумя руками и бьёт очередью вверх. Всё считается от времени, без состояния.
-- Доли — от ширины сцены.
Rules.SHOW = 3
-- Кадры бойца на листе 4×4: 1–6 вскидывает, 7 целится, дальше три выстрела по три кадра.
-- Для каждого кадра — дуло и затвор в долях кадра (сняты с модели при рендере).
local HERO = {
	{0.942, 0.568, 0.588, 0.521},
	{0.937, 0.487, 0.581, 0.489},
	{0.878, 0.28, 0.551, 0.413},
	{0.738, 0.088, 0.498, 0.346},
	{0.628, 0.015, 0.46, 0.321},
	{0.66, 0.032, 0.471, 0.327},
	{0.673, 0.04, 0.476, 0.33},
	{0.591, 0.065, 0.433, 0.366},
	{0.621, 0.053, 0.448, 0.351},
	{0.656, 0.043, 0.466, 0.336},
	{0.577, 0.051, 0.423, 0.36},
	{0.613, 0.045, 0.442, 0.348},
	{0.653, 0.041, 0.464, 0.335},
	{0.572, 0.065, 0.422, 0.371},
	{0.609, 0.053, 0.441, 0.354},
	{0.652, 0.043, 0.464, 0.337},
}
Rules.HERO_SIZE = .92
Rules.HERO_X = .57   -- ствол вынесен вправо, поэтому кадр сдвинут: боец стоит по центру
local function onStage(x, y) return Rules.HERO_X + (x - .5) * Rules.HERO_SIZE, .42 + (y - .5) * Rules.HERO_SIZE end
local function clamp01(x) return math.clamp(x, 0, 1) end
function Rules.scene(time)
	local n, u = math.floor(time / Rules.SHOW) % 3 + 1, time % Rules.SHOW
	local inn, out = clamp01(u / .35) - 1, clamp01((Rules.SHOW - u) / .2)
	local s = {
		item = n, scale = math.max(0, (1 + 2.7 * inn^3 + 1.7 * inn^2) * out),
		frame = 1, mx = 0, my = 0, flash = 0, turn = 0, bits = {},
	}
	if n ~= 2 then return s end
	local function bit(kind, x, y, size, alpha, rot)
		if alpha > 0 and out >= 1 then
			table.insert(s.bits, {kind = kind, x = x, y = y, size = size, alpha = clamp01(alpha), rot = rot})
		end
	end
	local rate, shots = 8, 14   -- кадр выстрела держится 1/24 с
	local t = u - .7
	local shot = math.floor(t * rate)
	local part = t * rate - shot
	if t < 0 then
		s.frame = math.clamp(math.floor((u - .32) / .055) + 1, 1, 7)
	elseif shot < shots then
		s.frame = 8 + shot % 3 * 3 + math.min(2, math.floor(part * 3 + 1e-6))
		s.flash, s.turn = clamp01(1 - part / .6), shot * 47
	else
		s.frame = 7
	end
	s.mx, s.my = HERO[s.frame][1], HERO[s.frame][2]
	local mx, my = onStage(HERO[7][1], HERO[7][2])
	local ex, ey = onStage(HERO[7][3], HERO[7][4])
	local dx, dy = mx - ex, my - ey
	local len = math.sqrt(dx * dx + dy * dy)
	dx, dy = dx / len, dy / len
	for i = 0, shots - 1 do
		local a = t - i / rate
		if a >= 0 and a < .6 then
			bit("shell", ex + (.34 + .08 * (i % 3)) * a, ey - (.45 + .1 * (i % 2)) * a + 2 * a * a,
				.04, (.6 - a) / .2, a * 700 + i * 50)
		end
		if a >= 0 and a < .13 then
			local d = .1 + a * 1.6
			bit("tracer", mx + dx * d, my + dy * d, .12, (.13 - a) / .06, math.deg(math.atan2(dy, dx)))
		end
	end
	return s
end

return Rules
