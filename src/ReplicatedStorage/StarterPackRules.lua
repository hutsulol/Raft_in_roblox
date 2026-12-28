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
-- ПП держит боец и стреляет вверх. Всё считается от времени, без состояния.
-- Доли — от ширины сцены.
Rules.SHOW = 3
local function clamp01(x) return math.clamp(x, 0, 1) end
function Rules.scene(time)
	local n, u = math.floor(time / Rules.SHOW) % 3 + 1, time % Rules.SHOW
	local inn, out = clamp01(u / .35) - 1, clamp01((Rules.SHOW - u) / .2)
	local s = {
		item = n, scale = math.max(0, (1 + 2.7 * inn^3 + 1.7 * inn^2) * out),
		x = 0, y = 0, rot = 0, flash = 0, turn = 0, bits = {},
	}
	if n ~= 2 then return s end
	local function bit(kind, x, y, size, alpha, rot)
		if alpha > 0 and out >= 1 then
			table.insert(s.bits, {kind = kind, x = x, y = y, size = size, alpha = clamp01(alpha), rot = rot})
		end
	end
	local rate, shots = 9, 15
	local t = u - .55
	if t <= 0 then return s end
	local shot = math.floor(t * rate)
	local part = t * rate - shot
	if shot < shots then
		local kick = math.exp(-5 * part)
		s.x, s.y, s.rot = .004 * kick, .014 * kick, 1.6 * kick
		s.flash, s.turn = clamp01(1 - part / .5), shot * 47
	end
	for i = 0, shots - 1 do
		local a = t - i / rate
		if a > 0 and a < .7 then
			bit("shell", .2 - (.1 + .07 * (i % 3)) * a, .23 - (.5 + .1 * (i % 2)) * a + 2 * a * a,
				.04, (.7 - a) / .2, a * 700 + i * 50)
		end
		if a > 0 and a < .13 then
			local d = .1 + a * 1.6
			bit("tracer", .162 - .17 * d, .007 - .985 * d, .12, (.13 - a) / .06, 80)
		end
	end
	return s
end

return Rules
