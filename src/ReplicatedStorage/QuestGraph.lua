--[[
	СЕТЬ ЗАДАНИЙ: какие квесты стоят на карте главы, где и что из чего следует.
	Решение владельца: игрок сразу видит, что сделать, что ждёт дальше и зачем.

	Связи повторяют НАСТОЯЩИЙ порядок выдачи (CHAIN и QuestPlan на сервере).
	Дни, для которых в игре ещё ничего нет, сюда не ставим: обещать нечего.
	Открытые дела, которых нет в сети («дело плота»), журнал кладёт полоской снизу.

	node = { x, y — место на карте 774 × 352 (как в макете); from — после чего; src — от кого:
	         radio (Незнакомец), idea (мысль игрока), urgent (срочное);
	         gives — что навсегда появится; when — когда откроется; say — реплика }
	art — имя картинки из ART; пока её id пустой, берём иконку каталога.
]]
local Graph = {}

Graph.ART = {
	-- люди и оформление
	who = "rbxassetid://74620757173268",
	stranger = "rbxassetid://106817337428286",
	glow = "rbxassetid://119320694453280",
	rays = "rbxassetid://125662373219602",
	person = "rbxassetid://128775430399017",
	-- дела
	wood = "rbxassetid://82168996279597",
	catch = "rbxassetid://99319668897945",
	cage = "rbxassetid://80066857313907",
	fishing = "rbxassetid://115425703074186",
	raft = "rbxassetid://102870181708156",
	garden = "rbxassetid://92522608407435",
	water = "rbxassetid://97022397997345",
	hook = "rbxassetid://96694375221064",
	storage = "rbxassetid://126637680866261",
	bed = "rbxassetid://99001097463061",
	radio = "rbxassetid://94180637377143",
	harpoon = "rbxassetid://71758008762464",
	tower = "rbxassetid://117847438462159",
	torch = "rbxassetid://110039926493826",
	camp = "rbxassetid://106056198964932",
	boat = "rbxassetid://134957391228986",
	iron = "rbxassetid://78479537692517",
	bush = "rbxassetid://80012021700170",
	farm = "rbxassetid://70571325127691",
	tavern = "rbxassetid://76760903931760",
	fang = "rbxassetid://98607507457672",
	-- находки
	rope = "rbxassetid://138774585641253",
	coin = "rbxassetid://98805590616819",
	plastic = "rbxassetid://125457278822777",
	crate = "rbxassetid://100413767103915",
	chest = "rbxassetid://85611601409159",
}

Graph.CHAPTERS = {
	{ title = "Глава 1. Первые огни",
		-- большой узел в конце: сюда сходятся ветки, по нажатию — следующая глава
		gate = { x = 700, y = 172, to = 2, title = "Чужие берега", art = "fang", from = { "story_assign_fisher", "storage_box", "onboarding_bed" } },
		nodes = {
		{ id = "onboarding_logs", x = 62, y = 152, src = "idea", art = "wood",
			say = "Приём… Кто на плоту? Держись. Начни с брёвен, без них утонешь." },
		{ id = "early_first_building", x = 276, y = 82, from = { "onboarding_logs" }, src = "radio", art = "catch",
			gives = "сеть", givesArt = "catch", when = "после первых брёвен", say = "Пресс платит монеты за хлам. Поставь сеть, пусть море работает на тебя." },
		{ id = "poisoncove_pirate", x = 442, y = 80, from = { "early_first_building" }, src = "urgent", art = "cage",
			gives = "житель", givesArt = "person", when = "когда покажется остров", say = "На острове держат человека. Подойди тихо, пират не должен тебя заметить." },
		{ id = "story_assign_fisher", x = 572, y = 80, from = { "poisoncove_pirate" }, src = "radio", art = "fishing",
			gives = "рыбак", givesArt = "person", when = "когда спасёшь пленного", say = "Он рыбак. Дай ему место у воды, и голодать не будешь." },
		{ id = "plan_hook_press", x = 180, y = 172, from = { "onboarding_logs" }, src = "radio", art = "hook",
			when = "после первых брёвен", say = "Всё, что плывёт мимо, чего-то стоит. Лови и неси в пресс." },
		{ id = "storage_box", x = 372, y = 172, from = { "plan_hook_press" }, src = "idea", art = "storage",
			when = "когда рюкзак заполнится", say = "Лишнее не выбрасывай. Поставь ящик, ещё пригодится." },
		{ id = "onboarding_raft", x = 126, y = 267, from = { "onboarding_logs" }, src = "idea", art = "raft",
			when = "после первых брёвен", say = "На этих досках долго не проживёшь. Сделай молоток и строй." },
		{ id = "onboarding_beet", x = 276, y = 267, from = { "onboarding_raft" }, src = "idea", art = "garden",
			when = "когда расширишь плот", say = "Нашёл свёклу? Не ешь всё сразу, посади." },
		{ id = "onboarding_purifier", x = 424, y = 267, from = { "onboarding_beet" }, src = "idea", art = "water",
			when = "когда захочется пить", say = "Морскую воду не пей. Очиститель спасёт и тебя, и грядку." },
		{ id = "onboarding_bed", x = 566, y = 267, from = { "onboarding_purifier" }, src = "idea", art = "bed",
			when = "к первой ночи", say = "Ночи тут долгие. Сделай лежанку до темноты." },
	} },
	{ title = "Глава 2. Чужие берега", nodes = {
		{ id = "plan_station", x = 62, y = 100, src = "radio", art = "radio",
			when = "со второго дня", say = "Слышу станцию. Это она травит воду. Найди клапан и закрой." },
		{ id = "plan_harpoon", x = 204, y = 142, from = { "plan_station" }, src = "radio", art = "harpoon", tilt = -32,
			when = "с третьего дня", say = "Пираты уже видят твой плот. Сделай острогу, пока они не приплыли." },
		{ id = "outpost_clear", x = 350, y = 98, from = { "plan_harpoon" }, src = "radio", art = "tower",
			when = "с девятого дня", say = "Впереди их застава. Сначала сними часовых на вышках." },
		{ id = "outpost_burn", x = 500, y = 138, from = { "outpost_clear" }, src = "urgent", art = "torch",
			when = "когда очистишь заставу", say = "Красные кусты расползаются. Жги всё, пока не поздно." },
		{ id = "outpost_islands", x = 690, y = 104, from = { "outpost_burn" }, src = "radio", art = "camp", boss = true,
			gives = "острова", givesArt = "camp", when = "после разговора с повстанцем", say = "Прогони их с трёх островов. Люди вернутся домой." },
		{ id = "plan_convoy", x = 450, y = 266, from = { "outpost_burn" }, src = "radio", art = "boat",
			when = "с одиннадцатого дня", say = "Идёт грузовой катер. Охрана устала, самое время проверить ящики." },
		{ id = "plan_iron", x = 594, y = 266, from = { "plan_convoy" }, src = "idea", art = "iron",
			when = "после грузового рейса", say = "У них теперь пулемёты. Дерево их не остановит, нужно железо." },
		{ id = "plan_plantation", x = 716, y = 266, from = { "plan_iron" }, src = "urgent", art = "bush",
			when = "когда обошьёшь палубу", say = "Нашёл, откуда берётся зараза. Сожги поле целиком." },
		{ id = "story_farm_build", x = 66, y = 266, src = "idea", art = "farm",
			gives = "ферма", givesArt = "farm", when = "когда купишь ферму у пресса", say = "Одной рыбой команду не прокормишь. Нужна ферма." },
		{ id = "story_tavern_build", x = 204, y = 266, from = { "story_farm_build" }, src = "idea", art = "tavern",
			gives = "жители", givesArt = "person", when = "когда купишь таверну у пресса", say = "Построй таверну. Про твой плот уже говорят, люди придут." },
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
