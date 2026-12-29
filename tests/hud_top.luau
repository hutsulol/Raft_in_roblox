-- Геометрия в физических пикселях. Вырезы по краям, системная полоса
-- и нижний индикатор телефона не входят в область CoreUISafeInsets.
local layout = require("../src/ReplicatedStorage/HudTopLayout")
local cases = {
	{1920, 1080, 0, 0, false}, {1366, 768, 0, 0, false}, {1280, 720, 0, 0, false}, {2560, 1440, 0, 0, false},
}
local function check(case, count, busy, system, island)
	local width, height, notch, home, touch = unpack(case)
	local w, h = width - 2 * notch, height - 58 - home
	local rects = {}
	local function add(name, x, y, rw, rh, tap)
		assert(x >= 0 and y >= -58 and x + rw <= w and y + rh <= h, name .. " outside")
		if tap then assert(rw >= 44 and rh >= 44, name .. " target") end
		for other, r in pairs(rects) do
			assert(x + rw <= r.x or x >= r.x + r.w or y + rh <= r.y or y >= r.y + r.h,
				("%dx%d %s / %s"):format(width, height, name, other))
		end
		rects[name] = {x = x, y = y, w = rw, h = rh}
	end
	add("Roblox", 0, -58, system, 58)
	-- Меню раскрыто целиком: ряд за кнопками Roblox, с подписями.
	for i = 0, 5 do
		local r = layout.deskMenu(i)
		add("menu" .. i, system + r.x - 5, r.y - 58, r.w + 10, r.h + 7, true)
	end
	local c = layout.content(w, touch, island)
	for _, key in ipairs({"day", "time", "notice"}) do
		local r = c[key]
		if busy or key == "day" or key == "time" then add(key, r.x, r.y, r.w, r.h, key == "time") end
	end
	local t = c.tracker
	add("quest", t.x, t.y, (busy and 248 or 128) * t.scale, (busy and 80 or 50) * t.scale, true)
	assert(t.scale * 50 >= 44)
	if island then
		local factor = if touch and w < 960 then .648 elseif touch then .9 else 1
		add("island", t.x, t.y + 80 * t.scale + 8, 300 * factor, 53 * factor)
	end
	-- нижний ряд: полоски игрока, над ними плот, рюкзак и слоты
	local s = layout.deskHotbar(w, height)
	local bar = 742 * s
	local left = (w - bar) / 2 - 98 * s
	local k = math.min(w / 1400, height / 720, layout.deskMax, (left - 28) / 360)
	assert(k >= .6, "полоски игрока стали нечитаемыми")
	add("status", 16, h - 16 - 168 * k, 360 * k, 168 * k)
	local raft = layout.deskRaft(16, h - 16 - 168 * k, k)
	add("raft", raft.x, raft.y, raft.w + 110 * k, raft.h)
	add("bag", left, h - 28 * s - 98 * s, 98 * s, 98 * s, true)
	add("hotbar", (w - bar) / 2, h - 28 * s - 98 * s, bar, 98 * s)
	if busy then add("ammo", w - 322, h - 140, 300, 120) end
end

for _, case in ipairs(cases) do
	for _, system in ipairs({164, 232}) do
		for count = 5, 6 do
			check(case, count, false, system)
			check(case, count, true, system)
			check(case, count, true, system, true)
		end
	end
end

-- ── телефон и планшет: тонкая раскладка ──
local function phone(case, count, system, busy, bag, area)
	local width, height, notch, home = unpack(case)
	local w, h = width - 2 * notch, height - 58 - home
	local rects, covered = {}, 0
	local function add(name, r, tap, ours)
		assert(r.x >= 0 and r.y >= -58 and r.x + r.w <= w and r.y + r.h <= h, name .. " outside")
		if tap then assert(r.w >= 44 and r.h >= 44, name .. " target") end
		for other, o in pairs(rects) do
			assert(r.x + r.w <= o.x or r.x >= o.x + o.w or r.y + r.h <= o.y or r.y >= o.y + o.h,
				("%dx%d %s / %s"):format(width, height, name, other))
		end
		rects[name] = r
		if ours then covered += r.w * r.h end
	end
	local function box(x, y, rw, rh) return { x = x, y = y, w = rw, h = rh } end
	add("Roblox", box(0, -58, system, 58))
	local top = layout.phoneTop(w - system, count, layout.cash("999 999"))
	for i, r in ipairs(top.menu) do add("menu" .. i, box(system + r.x, r.y - 58, r.w, r.h), true, true) end
	local m, bar = top.money, top.bar
	add("money", box(system + m.x, m.y - 58, m.w, m.h), false, true)
	assert(m.x + m.w == w - system and m.x == top.menu[count].x + 44, "деньги не справа")
	assert(m.y == bar.y and m.h == bar.h and bar.x == top.menu[1].x and bar.x + bar.w == m.x + m.w, "панель не сплошная")
	assert(layout.cash("3.1M") == layout.cash("9.8M") and layout.cash("3.1M") < layout.cash("999 999"))
	local p = layout.phone(w, h, busy)
	add("vitals", p.vitals, false, true)
	add("day", p.day, false, true)
	assert(math.abs(p.day.x + p.day.w / 2 - w / 2) <= 1, "день не по центру")
	local q = p.quest
	-- Видимая строка 34, касание 56 (с запасом 11 сверху и снизу).
	assert(56 * q.scale >= 44)
	local open = area == "open"
	add("quest", box(q.x, q.y, (open and 248 or 228) * q.scale, (open and 80 or 34) * q.scale), false, true)
	add("island", box(q.x, q.y + (open and 80 or 34) * q.scale + 8, 195, 35))
	add("jump", if height < 500 then box(w - 95, h - 90, 70, 70) else box(w - 170, h - 210, 120, 120))
	add("stick", box(0, h - 128, 138, 128))
	local b = p.slots
	local pitch = 92 * b.scale
	assert(86 * b.scale >= 43.9)
	-- Все восемь слотов всегда на панели, рюкзак вплотную слева.
	local row = layout.hotbar(w, b.scale, bag)
	add("hotbar", box(row.left, h - b.bottom - row.h, row.w, row.h), false, true)
	assert(row.w >= 8 * pitch and (bag or row.shift == 0))
	if bag then
		add("bag", box(row.bag, h - b.bottom - row.h / 2 - row.side / 2, row.side, row.side), true, true)
		assert(math.abs(row.bag + row.side - row.left) < .01, "рюкзак оторван от панели")
	end
	if busy then
		add("raft", p.raft, false, true)
		add("raftText", box(p.raft.x + p.raft.w + 6, p.raft.y, 34 * p.k, p.raft.h), false, true)
		add("notice", p.notice, false, true)
		add("item", p.items, false, true)
		add("item2", box(p.items.x, p.items.y + 42 * p.k, p.items.w, p.items.h), false, true)
		add("air", p.air, false, true)
		local jump = rects.jump
		local bottom = jump.y - 14
		local size = layout.actionSize(bottom, math.clamp(jump.w * 1.1, 64, 120))
		add("action", box(jump.x + jump.w / 2 - size / 2, bottom - size, size, size), true, true)
		local arm = layout.arm({ x = jump.x + jump.w / 2, y = bottom - size / 2, X = jump.x + jump.w / 2, Y = bottom - size / 2 }, size)
		for _, key in ipairs({ "aim", "reload" }) do
			local r = arm[key]
			add(key, box(r.x - r.size / 2, r.y - r.size / 2, r.size, r.size), true, true)
		end
		add("ammo", box(jump.x + jump.w / 2 - 35, bottom - size - 30, 70, 26), false, true)
	end
	return covered / (width * height)
end
local checked = 0
local calm, fight
for _, case in ipairs({ {812, 375, 44, 21}, {844, 390, 47, 21}, {667, 375, 0, 0}, {740, 360, 0, 0}, {932, 430, 59, 21}, {1024, 768, 0, 0}, {1180, 820, 0, 20} }) do
	for _, system in ipairs({ 164, 232 }) do
		for count = 4, 5 do
			for _, bag in ipairs({ true, false }) do
				for _, busy in ipairs({ false, true }) do
					local share = phone(case, count, system, busy, bag)
					phone(case, count, system, busy, bag, "open")
					checked += 2
					if case[1] == 812 and bag and count == 5 then
						if busy then fight = share else calm = share end
					end
				end
			end
		end
	end
end
print(("телефон 812x375: занято %.1f%% спокойно, %.1f%% в бою"):format(calm * 100, fight * 100))
print("OK hud_top: 48 настольных, " .. checked .. " телефонных")
