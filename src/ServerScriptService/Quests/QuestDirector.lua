--[[
	КАКОЙ КВЕСТ ПОКАЗАТЬ СЕЙЧАС, КАКОЙ СЛЕДУЮЩИМ И КАКОЕ СЕГОДНЯ «ДЕЛО ПЛОТА».
	Чистый модуль: решение зависит только от аргументов (tests/quest_director).
	Выбор игрока в журнале сильнее всего, что здесь решено, — за этим следит
	QuestState, сюда попадают лишь случаи «трекер свободен».
]]
local Director = {}

Director.ORDERS_FROM = 4   -- первые три дня расписаны вручную (первый день + план)

--[[ Порядок показа. Первый день — рукой: брёвна → молоток и клетка → крюк и
     пресс → грядка. Дальше сцена, которая идёт прямо сейчас, важнее нужды, нужда
     важнее плана, а «дело плота» — когда ничего срочного нет. ]]
local RANK = {
	onboarding_logs = 1,
	poisoncove_pirate = 2, startisle_scout = 2, startisle_cow = 2, startisle_meat = 2, startisle_paddle = 3,
	outpost_clear = 2, outpost_burn = 2,
	early_first_building = 3, onboarding_raft = 4, onboarding_purifier = 5, plan_hook_press = 6, onboarding_beet = 7,
	story_fishing_place = 8, story_assign_fisher = 8, story_farm_build = 9, story_tavern_build = 9,
	plan_station = 10, plan_harpoon = 10,
	onboarding_bed = 11, storage_box = 12,
	plan_convoy = 15, plan_iron = 14, plan_plantation = 15, outpost_islands = 17,
}
local WAITING = 20   -- «ждём, пока вырастет»: делать нечего, уступает любому

function Director.rank(q)
	local r = RANK[q.id] or (q.upgrade and 13) or (q.order and 16) or 12
	return q.waiting and r + WAITING or r
end

-- open = { {id, waiting, order, upgrade}, … }. Возвращает ids по порядку показа.
function Director.sort(open)
	local list = table.clone(open)
	table.sort(list, function(a, b)
		local ra, rb = Director.rank(a), Director.rank(b)
		if ra ~= rb then return ra < rb end
		return a.id < b.id
	end)
	return list
end

function Director.pick(open)
	local list = Director.sort(open)
	return list[1] and list[1].id, list[2] and list[2].id
end

--[[ «Дело плота» на сегодня. Одинаково у всей команды: день один, мир один.
     world = { fisher, boats, loot }. Дела, которым нужен мир, стоят в списке, только
     когда он готов; крюк, пресс и стройка доступны всегда. ]]
Director.ORDERS = {
	{ id = "order_hook" },
	{ id = "order_fish",   needs = "fisher" },
	{ id = "order_deck" },
	{ id = "order_boat",   needs = "boats", from = 6 },
	{ id = "order_press" },
	{ id = "order_search", needs = "loot" },
}
-- busy = {id = true}: о том же самом сейчас просит другой квест. Два «поймай
-- крюком» рядом выглядят ошибкой, поэтому такое дело сегодня не выпадает.
function Director.order(day, world, last, always, busy)
	if day < Director.ORDERS_FROM then return nil end
	local list = {}
	for _, o in ipairs(Director.ORDERS) do
		if o.id ~= last and not (busy and busy[o.id]) and day >= (o.from or 0) and (not o.needs or (world[o.needs] and not always)) then
			table.insert(list, o.id)
		end
	end
	return list[1] and list[day % #list + 1]
end

return Director
