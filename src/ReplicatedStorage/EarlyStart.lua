--------------------------------------------------------------------
-- EarlyStart: НОВОЕ НАЧАЛО ИГРЫ (решение владельца 28.12.2026).
--   • ко второй минуте игрок покупает первую постройку на монеты с пресса;
--   • торговец больше не приплывает;
--   • освобождённый с острова приходит на плот с чемоданом, благодарит,
--     и игрок сверху выбирает клетку, где встанет его рыбацкое место;
--   • тогда же открываются «Команда» и карта островов.
-- Здесь только данные и правила; сервер — EarlyStart.server, сцена и выбор
-- клетки — EarlyStart.client. Цены черновые, меняются в GOALS.
--------------------------------------------------------------------
local M = {}

M.ENABLED = true
M.CAPTIVE = "captive"            -- SurvivorDefs.CATALOG
M.MAP_ATTR = "IslandMapUnlocked" -- атрибут Workspace
M.GOAL_ATTR = "EarlyGoal"        -- атрибут Workspace: id ближайшей цели
M.FALLBACK_DAY = 4               -- пленного так и не освободили — выбрался сам
M.SCENE_LIMIT = 240              -- сек: хозяин сцены пропал — сцену получает другой

-- Покупки у пресса по порядку: подсказка «Купить» появляется, когда хватает монет.
-- stage — на каком этапе сюжета (MerchantStory) продаётся; nil — всегда.
M.GOALS = {
	{ id = "net1",    kind = "net",    name = "Ловчая сеть",        price = 24,  hint = "Сама ловит хлам для пресса" },
	{ id = "net2",    kind = "net",    name = "Вторая сеть",        price = 45,  hint = "Хлама вдвое больше" },
	{ id = "fishing", kind = "gift",   name = "Рыбацкое место",     hint = "Освободи пленного на острове" },
	{ id = "farm",    kind = "farm",   name = "Ферма",              price = 150, hint = "Овцы, два участка и домик" },
	{ id = "tavern",  kind = "tavern", name = "Таверна",            price = 400, hint = "Сюда приходят новые жители" },
}
M.byId = {}
for i, g in ipairs(M.GOALS) do g.index = i M.byId[g.id] = g end

-- done = { [id] = true }, stage — этап сюжета. Первая несделанная цель или nil.
-- Сети необязательны: сюжет ушёл дальше — вторую сеть больше не предлагаем первой.
function M.next(done, stage)
	for _, g in ipairs(M.GOALS) do
		local passed = done[g.id]
			or (g.id == "fishing" and stage ~= "intro")
			or (g.id == "farm" and (stage == "tavern" or stage == "tavern_build" or stage == "done"))
			or (g.id == "tavern" and (stage == "tavern_build" or stage == "done"))
		if not passed then return g end
	end
	return nil
end

-- Записи ещё нет, а сюжет уже идёт — это сохранение до нового начала: этап сюжета дальше начала — первые шаги позади.
function M.restore(early, stage)
	local old = type(early) ~= "table" or type(early.done) ~= "table"
	early = type(early) == "table" and early or {}
	early.done = old and {} or early.done
	if old and stage ~= "intro" then
		early.done.net1, early.done.net2, early.map = true, true, true
	end
	return early
end

-- Клетки, где может встать станция: рядом должна остаться вода для заброса.
function M.stationCells(free, floor)
	local taken = {}
	for _, o in ipairs(floor) do taken[o.x .. ":" .. o.z] = true end
	local out = {}
	for _, c in ipairs(free) do
		for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			if not taken[(c.gx + d[1]) .. ":" .. (c.gz + d[2])] then
				table.insert(out, c)
				break
			end
		end
	end
	return out
end

function M.has(cells, gx, gz)
	for _, c in ipairs(cells) do
		if c.gx == gx and c.gz == gz then return true end
	end
	return false
end

return M
