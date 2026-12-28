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

function Layout.bottom(width, height)
	-- 8 ячеек по 86, по 6 между ними и по краям. Оставляем место
	-- для стика и прыжка даже на планшете с большой высотой.
	local scale = math.clamp(math.min((width - 300) / 742, height / 620), 45 / 86, 1)
	local barH = math.ceil(98 * scale)
	local bottom = math.round(16 * scale)
	local strip = math.clamp(width - 286, 400, 556)
	return {
		scale = scale, bottom = bottom, barH = barH, strip = strip,
		airCenter = if width < 960 then width - 144 - 105 else math.round(width / 2),
		statusBottom = bottom + barH + 8, clearance = bottom + barH + 8 + 49,
	}
end

return Layout
