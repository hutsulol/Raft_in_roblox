-- Все размеры в пикселях. Меню живёт в свободной части верхней панели
-- Roblox, остальные элементы — внутри CoreUISafeInsets.
local Layout = {}

Layout.order = {
	QuestEntryGui = 1, ShopButtonGui = 2, MapButtonGui = 3,
	SettingsButton = 4, SurvivorsButtonGui = 5, BackpackButton = 6,
}

function Layout.menu(width, count)
	local size = if width >= 1100 then 60 else 46
	local pitch = math.clamp(math.floor((width - 12) / count), size + 10, math.floor(size * 1.32))
	local columns = math.clamp(math.floor((width - 12) / pitch), 1, count)
	local result = {}
	for i = 1, count do
		local row = (i - 1) // columns
		local n = math.min(columns, count - row * columns)
		result[i] = {
			x = math.round((width - n * pitch) / 2 + ((i - 1) % columns + .5) * pitch - size / 2),
			y = 9 + row * (size + 16), w = size, h = size,
		}
	end
	return result
end

function Layout.content(width, phone, island)
	local small = width < 960
	local top = if small then 18 else 30
	local clockWidth = if small then 96 else 120
	local dayWidth = if small then 126 else 170
	local raftWidth = if small then 222 else 322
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
		raft = {x = center - raftWidth / 2, y = top + 50, w = raftWidth, h = 34},
		notice = {x = noticeX, y = top + 88,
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
     центра, снизу только занятые слоты. ]]
-- Верхняя полоса, область TopbarSafeInsets: слева две капсулы
-- (деньги; день и часы), справа круглые кнопки вплотную. Не хватает ширины —
-- прячутся часы, потом день. pill — тёмная подложка, цифры лежат внутри неё.
function Layout.phoneTop(width, count, height)
	local k = Layout.phoneScale(height)
	local size = 44
	local pitch = 44
	local menu = {}
	for i = 1, count do
		menu[i] = { x = width - (count - i + 1) * pitch, y = 7, w = size, h = size }
	end
	local free = width - count * pitch
	k = math.clamp(math.min(k, free / 228), 1, 1.3)
	local function box(x, w) return { x = math.round(x * k), y = 7, w = math.round(w * k), h = 44 } end
	local hours, day = free >= 228, free >= 178
	local function pill(x, w)
		local r = box(x, w)
		r.h = math.round(30 * k)
		r.y = 29 - math.round(r.h / 2)
		return r
	end
	return {
		menu = menu, k = k, money = pill(6, 78),
		pill = day and pill(90, if hours then 134 else 84) or nil,
		day = day and box(98, 72) or nil,
		time = hours and box(172, 44) or nil,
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

-- Остальное — внутри CoreUISafeInsets.
function Layout.phone(width, height)
	local k = Layout.phoneScale(height + 58)   -- 58 — верхняя полоса Roblox
	local function box(x, y, w, h) return { x = x, y = y, w = w, h = h } end
	local slots = 44 / 86 * k
	local noticeScale = .6 * k
	local noticeX = math.round(208 * k)
	local itemsX = math.max(math.round(width * .55), math.ceil(noticeX + 340 * noticeScale + 8))
	return {
		k = k,
		vitals = box(8, 0, math.round(132 * k), math.round(46 * k)),
		quest = { x = 8, y = math.round(52 * k), scale = .8 * k },
		raft = box(math.round(width / 2 - 90 * k), 0, math.round(180 * k), math.round(15 * k)),
		notice = { x = noticeX, y = math.round(22 * k), w = 340 * noticeScale, h = 70 * noticeScale, scale = noticeScale },
		items = box(itemsX, math.round(22 * k), math.round(170 * k), math.round(34 * k)),
		air = box(math.round(width / 2 - 85 * k), math.round(height - 74 * k), math.round(170 * k), math.round(16 * k)),
		slots = { scale = slots, bottom = 1, barH = math.ceil(98 * slots), status = math.ceil(22 * k) },
	}
end

return Layout
