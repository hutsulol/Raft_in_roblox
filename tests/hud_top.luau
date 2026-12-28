-- Геометрия в физических пикселях. Вырезы по краям, системная полоса
-- и нижний индикатор телефона не входят в область CoreUISafeInsets.
local layout = require("../src/ReplicatedStorage/HudTopLayout")
local cases = {
	{812, 375, 44, 21, true}, {844, 390, 47, 21, true},
	{1024, 768, 0, 0, true}, {1920, 1080, 0, 0, false},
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
	for i, r in ipairs(layout.menu(w - system, count)) do
		assert(r.w >= 44 and r.h >= 44)
		-- Вместе с подписью, наведением и пульсирующим знаком задания.
		add("menu" .. i, system + r.x - 5, r.y - 58 - 8, r.w + 12, r.h + 17)
	end
	local c = layout.content(w, touch, island)
	for _, key in ipairs({"day", "time", "raft", "notice"}) do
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
	if touch then
		local b = layout.bottom(w, h)
		add("stick", 0, h - 128, 138, 128)
		add("jump", w - 136, h - 108, 136, 108)
		if busy then
			add("ammo", w - 216, 6, 200, 84)
			local bottom = h - 108 - 14
			local size = layout.actionSize(bottom, 96)
			add("reload", w - 136, bottom - size, size, size, true)
		end
		add("status", (w - b.strip) / 2, h - b.clearance, b.strip, 49)
		if busy and not island then add("air", b.airCenter - 105, h - b.clearance - 45, 210, 41) end
		local x = (w - 742 * b.scale) / 2
		for i = 0, 7 do
			add("slot" .. i, x + (6 + i * 92) * b.scale, h - b.bottom - 92 * b.scale, 86 * b.scale, 86 * b.scale, true)
		end
		assert(b.statusBottom >= b.bottom + 98 * b.scale + 7)
	else
		add("status", 16, h - 184, 360, 168)
		add("hotbar", (w - 742) / 2, h - 126, 742, 98)
		if busy then add("ammo", w - 322, h - 140, 300, 120) end
	end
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
print("OK hud_top: 48 layouts")
