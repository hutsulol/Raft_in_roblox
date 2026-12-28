--[[
	СЕТЬ ЗАДАНИЙ: какие квесты стоят на карте главы, где и что из чего следует.
	Решение владельца: игрок сразу видит, что сделать, что ждёт дальше и зачем.

	Связи повторяют НАСТОЯЩИЙ порядок выдачи (CHAIN и QuestPlan на сервере).
	Дни, для которых в игре ещё ничего нет, сюда не ставим: обещать нечего.
	Открытые дела, которых нет в сети («дело плота»), журнал кладёт полоской снизу.

	node = { x, y — доля поля карты; from — после чего; src — от кого:
	         radio (Незнакомец), idea (мысль игрока), urgent (срочное);
	         gives — что навсегда появится; when — когда откроется; say — реплика }
	art — имя картинки из ART; пока её id пустой, берём иконку каталога.
]]
local Graph = {}

Graph.ART = {
	stranger = "", radio = "", catch = "", cage = "", fishing = "", raft = "", garden = "", water = "",
	harpoon = "", farm = "", tavern = "", tower = "", camp = "", boat = "",
}

Graph.CHAPTERS = {
	{ title = "Глава 1. Первые огни", nodes = {
		{ id = "onboarding_logs", x = 0.08, y = 0.50, src = "idea",
			say = "Приём… Кто на плоту? Держись. Начни с брёвен, без них утонешь." },
		{ id = "early_first_building", x = 0.26, y = 0.23, from = { "onboarding_logs" }, src = "radio", art = "catch",
			gives = "сеть", when = "после первых брёвен", say = "Пресс платит монеты за хлам. Купи сеть, пусть море работает на тебя." },
		{ id = "poisoncove_pirate", x = 0.45, y = 0.23, from = { "early_first_building" }, src = "urgent", art = "cage",
			gives = "житель", when = "когда покажется остров", say = "На острове держат человека. Подойди тихо, пират не должен тебя заметить." },
		{ id = "story_assign_fisher", x = 0.64, y = 0.23, from = { "poisoncove_pirate" }, src = "radio", art = "fishing",
			gives = "рыбак", when = "когда спасёшь пленного", say = "Он рыбак. Дай ему место у воды, и голодать не будешь." },
		{ id = "plan_hook_press", x = 0.45, y = 0.50, from = { "onboarding_logs" }, src = "radio",
			when = "после первых брёвен", say = "Всё, что плывёт мимо, чего-то стоит. Лови и неси в пресс." },
		{ id = "storage_box", x = 0.64, y = 0.50, from = { "plan_hook_press" }, src = "idea",
			when = "когда рюкзак заполнится", say = "Лишнее не выбрасывай. Поставь ящик, ещё пригодится." },
		{ id = "onboarding_raft", x = 0.26, y = 0.77, from = { "onboarding_logs" }, src = "idea", art = "raft",
			when = "после первых брёвен", say = "На этих досках долго не проживёшь. Сделай молоток и строй." },
		{ id = "onboarding_beet", x = 0.45, y = 0.77, from = { "onboarding_raft" }, src = "idea", art = "garden",
			when = "когда расширишь плот", say = "Нашёл свёклу? Не ешь всё сразу, посади." },
		{ id = "onboarding_purifier", x = 0.64, y = 0.77, from = { "onboarding_beet" }, src = "idea", art = "water",
			when = "когда захочется пить", say = "Морскую воду не пей. Очиститель спасёт и тебя, и грядку." },
		{ id = "onboarding_bed", x = 0.83, y = 0.77, from = { "onboarding_purifier" }, src = "idea",
			when = "к первой ночи", say = "Ночи тут долгие. Сделай лежанку до темноты." },
	} },
	{ title = "Глава 2. Чужие берега", nodes = {
		{ id = "plan_station", x = 0.08, y = 0.23, src = "radio", art = "radio",
			when = "со второго дня", say = "Слышу станцию. Это она травит воду. Найди клапан и закрой." },
		{ id = "plan_harpoon", x = 0.26, y = 0.23, from = { "plan_station" }, src = "radio", art = "harpoon",
			when = "с третьего дня", say = "Пираты уже видят твой плот. Сделай острогу, пока они не приплыли." },
		{ id = "outpost_clear", x = 0.45, y = 0.23, from = { "plan_harpoon" }, src = "radio", art = "tower",
			when = "с девятого дня", say = "Впереди их застава. Сначала сними часовых на вышках." },
		{ id = "outpost_burn", x = 0.64, y = 0.23, from = { "outpost_clear" }, src = "urgent",
			when = "когда очистишь заставу", say = "Красные кусты расползаются. Жги всё, пока не поздно." },
		{ id = "outpost_islands", x = 0.86, y = 0.23, from = { "outpost_burn" }, src = "radio", art = "camp", boss = true,
			gives = "острова", when = "после разговора с повстанцем", say = "Прогони их с трёх островов. Люди вернутся домой." },
		{ id = "plan_convoy", x = 0.45, y = 0.50, from = { "outpost_burn" }, src = "radio", art = "boat",
			when = "с одиннадцатого дня", say = "Идёт грузовой катер. Охрана устала, самое время проверить ящики." },
		{ id = "plan_iron", x = 0.64, y = 0.50, from = { "plan_convoy" }, src = "idea",
			when = "после грузового рейса", say = "У них теперь пулемёты. Дерево их не остановит, нужно железо." },
		{ id = "plan_plantation", x = 0.86, y = 0.50, from = { "plan_iron" }, src = "urgent",
			when = "когда обошьёшь палубу", say = "Нашёл, откуда берётся зараза. Сожги поле целиком." },
		{ id = "story_farm_build", x = 0.08, y = 0.77, src = "idea", art = "farm",
			gives = "ферма", when = "когда купишь ферму у пресса", say = "Одной рыбой команду не прокормишь. Нужна ферма." },
		{ id = "story_tavern_build", x = 0.26, y = 0.77, from = { "story_farm_build" }, src = "idea", art = "tavern",
			gives = "жители", when = "когда купишь таверну у пресса", say = "Построй таверну. Про твой плот уже говорят, люди придут." },
	} },
}
Graph.DEFAULT_SAY = "Дело на сегодня. Сделаешь, и плот станет крепче."

Graph.byId = {}
for number, chapter in ipairs(Graph.CHAPTERS) do
	for _, node in ipairs(chapter.nodes) do
		node.chapter = number
		Graph.byId[node.id] = node
	end
end

-- done | now | open | locked. Незабранная награда — ещё не «сделано».
function Graph.state(id, done, open)
	local q = open[id]
	if q then return q.tracked and "now" or "open" end
	return done[id] and "done" or "locked"
end

-- Глава, которую показать: где отслеживаемое дело, иначе первая незаконченная.
function Graph.chapterFor(done, open)
	local first
	for number, chapter in ipairs(Graph.CHAPTERS) do
		for _, node in ipairs(chapter.nodes) do
			local state = Graph.state(node.id, done, open)
			if state == "now" then return number end
			if state == "open" and not first then first = number end
		end
	end
	if first then return first end
	for number, chapter in ipairs(Graph.CHAPTERS) do
		for _, node in ipairs(chapter.nodes) do
			if not done[node.id] then return number end
		end
	end
	return #Graph.CHAPTERS
end

return Graph
