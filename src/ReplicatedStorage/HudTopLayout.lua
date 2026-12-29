-- Все размеры в пикселях. Меню живёт в свободной части верхней панели
-- Roblox, остальные элементы — внутри CoreUISafeInsets.
local Layout = {}

Layout.order = {
	QuestEntryGui = 1, ShopButtonGui = 2, MapButtonGui = 3,
	SettingsButton = 4, SurvivorsButtonGui = 5,
}

-- Компьютер: 0 — кнопка меню сразу за кнопками Roblox, дальше места значков.
function Layout.deskMenu(i)
	return { x = if i == 0 then 8 else 66 + (i - 1) * 68, y = 7, w = 44, h = 44 }
end

-- Компьютер: слоты и полоски мельче прежнего, экран свободнее.
Layout.deskMax = .85
function Layout.deskHotbar(width, height)
	return math.clamp(math.min(width / 1700, height / 900), .1, Layout.deskMax)
end

-- Прочность плота встаёт над полосками игрока; top — их верх, k — их масштаб.
function Layout.deskRaft(left, top, k)
	local h = math.max(18, math.round(26 * k))
	return { x = left, y = top - h - 8, w = math.round(230 * k), h = h }
end

function Layout.content(width, phone, island)
	local small = width < 960
	local top = if small then 18 else 30
	local clockWidth = if small then 96 else 120
	local dayWidth = if small then 126 else 170
	local center = math.round(width / 2)
	local start = center - math.round((dayWidth + clockWidth + 8) / 2)
	local noticeScale = if small then .8 elseif phone then .95 else 1
	local noticeX = if not small then width - 16 - 340 * noticeScale
		elseif island then width - 144 - 340 * noticeScale else 14
	return {
		top = top,
		tracker = {x = 14, y = top, scale = if phone or small then .9 else 1},
		day = {x = start, y = top, w = dayWidth, h = 44},
		time = {x = start + dayWidth + 8, y = top, w = clockWidth, h = 44},
		notice = {x = noticeX, y = top + 50,
			w = 340 * noticeScale, h = 70 * noticeScale, scale = noticeScale},
	}
end

-- Под боезапас оставляем 90 px от верха безопасной области и ещё
-- 6 px зазора. Нижний край действия по-прежнему привязан к прыжку.
function Layout.actionSize(bottom, desired)
	return math.clamp(math.floor(bottom - 96), 44, desired)
end

--[[ ТЕЛЕФОН И ПЛАНШЕТ (владелец, 2026-12-28): интерфейс занимал слишком много
     места. Вода, еда и здоровье — три тонкие полоски слева сверху под кнопками
     Roblox, под ними задание одной строкой, новые предметы — вверху правее
     центра, снизу все слоты и рюкзак. ]]
-- Верхняя полоса, область TopbarSafeInsets: одна прямоугольная панель у правого
-- края (образец владельца) — значки через тонкие линии, деньги справа, последними.
-- Ширина денег считается по самому числу: значки сдвигаются только когда меняется
-- его длина, а не от каждой монеты и не от «попа» цифр.
function Layout.cash(text)
	local w = 0
	for c in string.gmatch(text, ".") do
		w += if c == " " then 6 elseif c == "." then 6.5 elseif c == "M" then 19 else 13.5
	end
	return math.ceil((w + 53) / 4) * 4   -- монета 25, зазор 6, поля 11 + 11
end

function Layout.phoneTop(width, count, cash)
	cash = cash or Layout.cash("0")
	local pitch = 44
	local start = width - cash - count * pitch
	local menu = {}
	for i = 1, count do
		menu[i] = { x = start + (i - 1) * pitch, y = 7, w = 44, h = 44 }
	end
	return {
		menu = menu,
		bar = { x = start, y = 9, w = count * pitch + cash, h = 40 },
		money = { x = width - cash, y = 9, w = cash, h = 40 },
	}
end

function Layout.phoneScale(height)
	return if height and height >= 500 then 1.3 else 1
end

-- Кнопки оружия под большим пальцем: огонь — на месте кнопки действия, слева
-- столбиком прицел и перезарядка. center — центр огня, size — его сторона.
function Layout.arm(center, size)
	local side = math.max(44, math.round(size * .6))
	local x = -(size / 2 + 10 + side / 2)
	return {
		aim = { x = center.X + x, y = center.Y - side / 2 - 4, size = side },
		reload = { x = center.X + x, y = center.Y + side / 2 + 4, size = side },
	}
end

-- Нижний ряд, как на образце владельца: панель со ВСЕМИ восемью слотами по центру
-- экрана, рюкзак вплотную к ней слева. На небольшом телефоне ряд сдвигается
-- вправо ровно настолько, чтобы рюкзак не лёг под стик (140).
-- shift — на сколько середина панели правее середины экрана.
function Layout.hotbar(width, scale, bag)
	local w, h, side = 742 * scale, 98 * scale, math.max(44, 86 * scale)
	local shift = if bag then math.max(0, math.ceil(140 + side - (width - w) / 2)) else 0
	local left = (width - w) / 2 + shift
	return { shift = shift, left = left, w = w, h = h, side = side, bag = left - side }
end

-- Остальное — внутри CoreUISafeInsets.
-- hurt — плот повреждён: четвёртая полоска под здоровьем, задание ниже неё.
function Layout.phone(width, height, hurt)
	local k = Layout.phoneScale(height + 58)   -- 58 — верхняя полоса Roblox
	local function box(x, y, w, h) return { x = x, y = y, w = w, h = h } end
	local slots = 44 / 86 * k
	local noticeScale = .6 * k
	local noticeX = math.round(208 * k)
	local itemsX = math.max(math.round(width * .55), math.ceil(noticeX + 340 * noticeScale + 8), math.ceil(width / 2 + 90 * k + 6))
	return {
		k = k,
		vitals = box(8, 0, math.round(132 * k), math.round(46 * k)),
		quest = { x = 8, y = math.round((if hurt then 60 else 52) * k), scale = .8 * k },
		-- день и часы — ровно по центру экрана
		day = box(math.round(width / 2 - 65), 0, 130, 18),
		raft = box(8, math.round(46 * k), math.round(132 * k), math.round(12 * k)),
		notice = { x = noticeX, y = 22, w = 340 * noticeScale, h = 70 * noticeScale, scale = noticeScale },
		items = box(itemsX, math.round(22 * k), math.round(170 * k), math.round(34 * k)),
		air = box(math.round(width / 2 - 85 * k), math.round(height - 74 * k), math.round(170 * k), math.round(16 * k)),
		slots = { scale = slots, bottom = 1, barH = math.ceil(98 * slots), status = math.ceil(22 * k) },
	}
end

return Layout
