-- Один забег на весь плот. Атрибуты выставляет сервер, меню только читает их.
local Tabs = {}
Tabs.BUILDINGS = "HammerBuildingsUnlocked"
Tabs.ISLAND = "HammerIslandUnlocked"

-- Имя тула совпадает с шаблоном. Установку и расход ведёт его обычный скрипт.
Tabs.buildings = {
	{ id = "Raft_fishing_spot", name = "Рыбацкое место", hint = "На краю плота, впереди нужна вода." },
	{ id = "Raft_farm_block", name = "Участок фермы", hint = "Нужны 2×2 свободные клетки пола." },
	{ id = "Raft_farmer_hut", name = "Домик фермера", hint = "На 2×2 клетках вплотную к ферме." },
	{ id = "IslandHall", name = "Таверна", hint = "На 2×2 клетках. Здесь собирают жителей." },
}

function Tabs.isOpen(world, key)
	return world:GetAttribute(key) == true
end

function Tabs.snapshot(world)
	return {
		buildings = Tabs.isOpen(world, Tabs.BUILDINGS),
		island = Tabs.isOpen(world, Tabs.ISLAND),
	}
end

local afterGift = {
	fishing = true, fisher_wait = true, fisher = true, farm = true,
	tavern = true, tavern_build = true, done = true,
}

local function records(value)
	return type(value) == "table" and value or {}
end

-- Читаем записи до спавна моделей. В старом сейве подарок мог быть уже
-- получен, а место ещё не поставлено. Сам по себе номер дня ничего не открывает.
function Tabs.restore(world, save)
	local raft, extra = records(save.raft), records(save.extra)
	local flags = records(raft.hammerTabs)
	local buildings = flags.buildings == true or afterGift[records(extra.merchantStory).stage]
	local island = flags.island == true or records(extra.wsFlags).PlanOutpostCleared == true
	for _, rec in ipairs(records(raft.placed or raft.objects)) do
		if type(rec) == "table" and rec.name == "Raft_fishing_spot" then buildings = true break end
	end
	for _, rec in ipairs(records(records(save.world).islands)) do
		if type(rec) == "table" and rec.cleared == true then island = true break end
	end
	if buildings then world:SetAttribute(Tabs.BUILDINGS, true) end
	if island then world:SetAttribute(Tabs.ISLAND, true) end
end

return Tabs
