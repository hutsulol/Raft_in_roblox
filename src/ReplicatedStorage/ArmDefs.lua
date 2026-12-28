-- Ручное оружие. Включение не добавляет стволы в магазин и не выдаёт их игрокам.
local Arms = { ARMS_ENABLED = false, byId = {}, order = {} }
-- Флаг сборки не меняем. Атрибут стенда читаем только внутри Studio.
Arms.studio = game and game:GetService("RunService"):IsStudio() and script:GetAttribute("StudioPreview")==true

-- Темп в выстрелах/с, разброс в градусах, время в секундах.
-- Метки перезарядки — доли клипа: отделение, пояс, посадка, досылание.
local function add(id, title, damage, rate, spread, size, reload, range, kick, timings, extra)
	local d = extra or {}
	d.id, d.title, d.price = id, title, 0
	d.damage, d.rate, d.spread, d.size, d.reload = damage, rate, spread, size, reload
	d.reserve, d.kick = size * 3, kick
	d.sounds = { bank=id, variants=4, range=range, far=95, mechanical=65 }
	d.timings = timings
	Arms.byId[id] = d
	table.insert(Arms.order, id)
end

add("PM", "ПМ", 23, 4, 1.1, 8, 1.85, 240, 6,
	{ drop=.21, belt=.39, seat=.65, charge=.81 }, { slide=.16 })
add("Orel", "ОРЁЛ", 49, 2.4, 1.4, 7, 2.24, 350, 12,
	{ drop=.24, belt=.43, seat=.68, charge=.85 }, { slide=.23 })
add("Piton", "КОЛЬТ ПИТОН", 52, 2.6, .85, 6, 3.15, 310, 10,
	{ open=.18, eject=.31, belt=.49, seat=.69, shut=.86 })
add("Uzi", "УЗИ", 14, 11, 2, 32, 2.18, 255, 3,
	{ drop=.22, belt=.4, seat=.62, charge=.84 }, { auto=true, bolt=.21 })
add("PPSh", "ППШ", 16, 13, 2.3, 71, 3.36, 280, 3.5,
	{ drop=.28, belt=.46, seat=.7, charge=.87 }, { auto=true, bolt=.24 })
add("AK", "АК", 31, 10, 1.6, 30, 2.75, 340, 5,
	{ drop=.25, belt=.42, seat=.64, charge=.84 }, { auto=true, bolt=.28 })
add("M4", "М4", 26, 12, 1.15, 30, 2.35, 330, 4,
	{ drop=.19, belt=.37, seat=.63, charge=.8 }, { auto=true, bolt=.25 })
-- reload — полный цикл из пустого магазина, первая гильза входит после захода.
add("Rem", "РЕМИНГТОН", 76, 1.2, 3, 6, 4.12, 355, 11,
	{ enter=.34, shell=.52, pump=.66 })
add("SVD", "СВД", 82, 2, .28, 10, 3.05, 420, 8,
	{ drop=.26, belt=.45, seat=.66, charge=.86 }, { bolt=.32 })
add("PKM", "ПКМ", 36, 10.5, 1.9, 100, 5.38, 405, 5,
	{ open=.14, drop=.29, belt=.42, seat=.56, feed=.69, shut=.79, charge=.91 }, { auto=true, bolt=.34 })
add("RPG", "РПГ", 240, .7, .65, 1, 3.45, 450, 9,
	{ back=.27, clear=.45, align=.66, seat=.84 })

return Arms
