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

-- Витрина баннера: предметы сменяют друг друга, у каждого своя сценка.
-- Всё считается от времени, без состояния. Доли — от ширины сцены.
Rules.SHOW = 3
local function clamp01(x) return math.clamp(x, 0, 1) end
function Rules.scene(time)
	local n, u = math.floor(time / Rules.SHOW) % 3 + 1, time % Rules.SHOW
	local inn, out = clamp01(u / .35) - 1, clamp01((Rules.SHOW - u) / .2)
	local s = {
		item = n, scale = math.max(0, (1 + 2.7 * inn^3 + 1.7 * inn^2) * out),
		x = 0, y = .012 * math.sin(time * 2.4), rot = 0, wide = 1, tall = 1,
		flash = 0, turn = 0, bits = {},
	}
	local function bit(kind, x, y, size, alpha, rot)
		if alpha > 0 and out >= 1 then
			table.insert(s.bits, {kind = kind, x = x, y = y, size = size, alpha = clamp01(alpha), rot = rot or 0})
		end
	end
	if n == 1 then
		-- рюкзак: два прыжка, из него вылетает добыча
		s.rot = -5
		for hop = 0, 1 do
			local t = u - .6 - hop * .95
			if t > 0 and t < .5 then
				s.y -= .11 * math.sin(math.pi * t / .5)
				s.rot = -5 + 9 * math.sin(math.pi * t / .25) * (hop == 0 and 1 or -1)
			elseif t >= .5 and t < .72 then
				local p = math.sin(math.pi * (t - .5) / .22)
				s.wide, s.tall = 1 + .1 * p, 1 - .12 * p
			end
			for i = 1, 7 do
				local a = t - .1
				if a > 0 and a < .8 then
					bit("loot", .5 + (i - 4) * .13 * a / .8 * 1.5, .3 - (.95 + .1 * (i % 3)) * a + 1.5 * a * a,
						.05, (.8 - a) / .25, a * 400 + i * 40)
				end
			end
		end
	elseif n == 2 then
		-- ППШ: очередь, отдача, гильзы и трассеры
		s.rot = -8
		local rate, shots = 9, 15
		local t = u - .6
		if t > 0 then
			local shot = math.floor(t * rate)
			local part = t * rate - shot
			if shot < shots then
				local kick = math.exp(-5 * part)
				s.x, s.y = -.035 * kick, s.y + .008 * kick
				s.rot = -8 - 3 * kick
				s.flash, s.turn = clamp01(1 - part / .5), shot * 47
			end
			for i = 0, shots - 1 do
				local a = t - i / rate
				if a > 0 and a < .7 then
					bit("shell", .52 - (.32 + .1 * (i % 3)) * a, .4 - (.95 + .12 * (i % 2)) * a + 2.3 * a * a,
						.045, (.7 - a) / .2, a * 700 + i * 50)
				end
				if a > 0 and a < .13 then
					bit("tracer", .93 + a * 1.6, .385 - a * .22, .12, (.13 - a) / .06, -8)
				end
			end
		end
	else
		-- пушка: два залпа с откатом, ядром, искрами и дымом
		for shot = 0, 1 do
			local a = u - .75 - shot * 1.05
			if a > 0 then
				if shot == 1 or a < 1.05 then
					local kick = math.exp(-5.5 * a)
					s.x, s.y = -.07 * kick, s.y + .02 * kick
					s.rot = -7 * kick
					s.wide, s.tall = 1 + .1 * kick, 1 - .08 * kick
					s.flash, s.turn = clamp01(1 - a / .22), shot * 60
				end
				if a < .9 then
					for i = 1, 4 do
						bit("smoke", .72 + .05 * i + .16 * a, .4 - .03 * i - .3 * a, .1 + .16 * a, .55 * (1 - a / .9))
					end
				end
				if a < .4 then bit("ball", .72 + a * 1.1, .4 + a * .2, .1 + a * .45, (.4 - a) / .15) end
				if a < .6 then
					for i = 1, 9 do
						local d = math.rad(-85 + i * 17)
						bit("ember", .72 + math.cos(d) * a * .75, .4 + math.sin(d) * a * .75 + .7 * a * a, .035, (.6 - a) / .3, i * 30)
					end
				end
			end
		end
	end
	return s
end

return Rules
