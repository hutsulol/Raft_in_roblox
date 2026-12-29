-- QuestCatalog.server.lua
-- Static, read-only catalog of every quest in the game. Read by
-- QuestState.server.lua. Published on _G.QuestCatalog so the rest of the
-- server can iterate it without re-requiring a module.
--
-- Quest entry shape (every entry must conform):
--   {
--     id        = "string",                     -- unique key (DataStore-stable)
--     kind      = "story" | "daily" | "challenge",
--     title     = "string",                     -- shown on the quest card
--     body      = "string",                     -- one-line description
--     icon      = "rbxassetid://...",           -- card icon
--     objectives = {                            -- 1+ entries; multi only for story
--         { eventType = "resource:Log", goal = 10, label = "Chop logs" },
--         ...
--     },
--     reward    = { kind = "resource"|"item", name = "Log", count = 10 },
--     durationSec = 30,                          -- challenges only; nil otherwise
--     permanent = true,                          -- when true, completion sticks
--                                                -- across rerolls (story + craft
--                                                -- gates use this); see C4 for
--                                                -- the workbench dedup case.
--   }

local catalog = {}

-- ═══ НАГРАДЫ ═══
-- Сколько и чего заплатить, решает QuestRewards в момент выдачи: смотрит, чего
-- игроку не хватает на следующий шаг. В записи квеста лишь поправки к расчёту:
--   skip  = {Garden = true}  — шаг, который этот же квест и просит сделать;
--   share = 0.5              — задание крупнее обычного;
--   extra = {{"Beet", 2}}    — без чего следующий квест невыполним.
-- ⚠️ reward ОСТАЁТСЯ ТОЛЬКО ДЛЯ СТАРЫХ СЕЙВОВ: им платим то, что обещали тогда.

-- C2 onward writes into `catalog` via the helpers below. Doing it
-- through helpers (instead of inline table construction) gives us a
-- single place to validate shape if/when a quest is mistyped.

--[[ ⚠️ ШАГ С ПОМЕТКОЙ shared ЗАСЧИТЫВАЕТСЯ ВСЕЙ КОМПАНИИ, А НЕ ОДНОМУ.
     Ставится там и только там, где цель существует в ЕДИНСТВЕННОМ экземпляре на
     весь плот: гарнизон аванпоста, корова стартового острова, монолит,
     очиститель, поле заразы, сам плот. Без этого выходил тупик: пиратов двое,
     одного убил хозяин, второго друг — у каждого 1 из 2, а убивать больше
     некого, гарнизон кончился.
     НЕ ставится на крафт и на сбор ресурсов: они личные и лежат в рюкзаке. Друг
     скрафтил кружку — квест закрылся бы у обоих, а пить второму не из чего.
     Раздачу делает QuestState.onQuestEvent, там же и оговорки. ]]
local function addQuest(entry)
	assert(type(entry.id) == "string" and entry.id ~= "", "quest id required")
	assert(catalog[entry.id] == nil, "duplicate quest id: " .. entry.id)
	assert(type(entry.objectives) == "table" and #entry.objectives > 0,
		"quest " .. entry.id .. " needs at least one objective")
	catalog[entry.id] = entry
end

-- ─── ОНБОРДИНГ-квест #0 — First Timber (самый первый) ───────────────
-- Обучающий квест: выловить 3 бревна из океана. Пока он не закрыт,
-- QuestState показывает в списке ТОЛЬКО его и принудительно держит его
-- отслеживаемым (см. buildSnapshot). Кнопка «?» на HUD-трекере включает
-- подсветку брёвен в океане (TrackerCard.client).
addQuest({
	id    = "onboarding_logs",
	kind  = "story",
	title = "Первое дерево",
	body  = "Плот держится на честном слове. Вылови крюком три бревна.",
	share = 1,
	icon  = "rbxassetid://121862782555497",
	objectives = {
		{ eventType = "resource:Log", goal = 3, label = "Собери брёвна" },
	},
	-- награда 3 камня; иконка уходит и в меню квестов, и в RewardReveal при выдаче
	reward = { kind = "resource", name = "Stone", count = 3, icon = "rbxassetid://96450657403376" },
	permanent = true,
})

-- ─── ОНБОРДИНГ-квест #0.5 — Расширение плота ────────────────────────
-- Приходит сразу после «Первой древесины»: игрок только что натаскал брёвен, и
-- первое, на что их тратят, — своя площадь. Мысль «что-то тут тесно» и
-- уведомление о новом квесте шлёт QuestState в момент закрытия предыдущего.
--
-- ⚠️ ДВЕ ЦЕЛИ, ПОТОМУ ЧТО ШАГА ДВА И ВТОРОЙ БЕЗ ПЕРВОГО НЕВОЗМОЖЕН.
-- Клетку пола ставят ТОЛЬКО молотком; без него игрок будет ходить по плоту и
-- искать, куда нажать. Событие built:RaftFloor шлёт BuildingSystem там же, где
-- клетка приваривается к плоту.
addQuest({
	id    = "onboarding_raft",
	kind  = "story",
	title = "Расширение плота",
	body  = "Тесно даже одному. Молоток в руки — и плот станет больше.",
	skip  = { Hammer = true, Tiles = true },
	extra = { { "Beet", 2 } },
	icon  = "rbxassetid://86264127232874",   -- иконка молотка из крафта
	objectives = {
		{ eventType = "crafted:Hammer",   goal = 1, label = "Скрафти молоток" },
		{ eventType = "built:RaftFloor",  goal = 1, label = "Поставь новую клетку плота", shared = true },
	},
	-- ⚠️ НАГРАДА — СВЁКЛА, И ЭТО НЕ УКРАШЕНИЕ.
	-- Ею открывается следующий квест: посадить её на грядку. Семян свёклы в
	-- начале игры взять негде, так что без этой награды задание было бы
	-- невыполнимым. Меняешь награду — меняй и следующий квест.
	reward = { kind = "resource", name = "Beet", count = 2, icon = "rbxassetid://80108091374305" },
	permanent = true,
	gated = true,   -- открывается по закрытию «Первой древесины»
})

-- ─── ОНБОРДИНГ-квест #0.6 — Свой огород ─────────────────────────────
-- Приходит следом за расширением плота: игрок получил свёклу в награду и теперь
-- узнаёт, что её можно не съесть, а посадить.
-- PlanterService сообщает отдельно о посадке и сборе спелого урожая.
-- Пока свёкла растёт, второй шаг удерживает квест активным.
addQuest({
	id    = "onboarding_beet",
	kind  = "story",
	title = "Свой огород",
	body  = "Свёклу можно съесть сейчас, а можно посадить и есть каждый день.",
	skip  = { Garden = true },
	waitAfter = 1,   -- посажено: пока растёт, трекер показывает другое дело
	icon  = "rbxassetid://80108091374305",
	objectives = {
		-- Метка КОРОТКАЯ: она едет на HUD-трекер, а там строка обрезается многоточием
		-- («Посади свёклу на…»). Куда сажать, объясняет подсказка по «?».
		{ eventType = "planted:Beet", goal = 1, label = "Посади свёклу", shared = true },
		{ eventType = "harvested:Beet", goal = 1, label = "Вырасти и собери свёклу", shared = true },
	},
	reward = { kind = "resource", name = "Leaves", count = 8, icon = "rbxassetid://96691360298069" },
	permanent = true,
	gated = true,   -- открывается по закрытию «Расширения плота»
})

-- ─── Квест «Место для вещей» — по первому переполнению рюкзака ───────
-- Открывает StorageQuestWatcher.server.lua: InventoryManager помечает игрока
-- атрибутом InventoryFullOnce, когда рюкзак впервые забит (или что-то в него
-- уже не влезло), сторож даёт мысль StorageThought и выдаёт этот квест.
addQuest({
	id    = "storage_box",
	kind  = "story",
	title = "Место для вещей",
	body  = "Рюкзак трещит по швам. Ящик на плоту сбережёт лишнее.",
	skip  = { Box = true },
	icon  = "rbxassetid://86632287242518",   -- иконка малого контейнера из крафта
	objectives = {
		{ eventType = "crafted:SmallContainer", goal = 1, label = "Скрафти малый контейнер" },
		-- шлёт SmallContainerSystem при постановке (placeSmallContainer)
		{ eventType = "placed:SmallContainer",  goal = 1, label = "Поставь контейнер на плот", shared = true },
		-- шлёт SmallContainerSystem при укладке предмета (put)
		{ eventType = "stored:Container",       goal = 1, label = "Положи в него предмет", shared = true },
	},
	reward = { kind = "resource", name = "Plastic", count = 4, icon = "rbxassetid://132919988751848" },
	permanent = true,
	gated = true,   -- открывается по первому переполнению рюкзака
})

-- ─── ОНБОРДИНГ-квест #1 — Fresh Water (второй) ──────────────────────
-- Обучающий квест про воду: скрафтить Кружку (Cup, Misc, 2 пластика) и
-- Очиститель воды (Destitalor, Technology, 4 пластика) в инвентарном
-- крафте, затем залить в установленный очиститель морскую воду.
-- Появляется в списке ПОСЛЕ закрытия First Timber (см. buildSnapshot в
-- QuestState.server.lua) и автоматически отслеживается, пока игрок не
-- трекает что-то другое. Кнопка «?» на HUD-трекере включает пошаговую
-- подсказку с подсветкой UI (PurifierQuestHint.client.lua): кнопка
-- инвентаря → вкладка категории → строка рецепта → установка/заливка.
-- Событие purifier:filled шлёт ThirstSystem.server.lua (fillPurifier).
addQuest({
	id    = "onboarding_purifier",
	kind  = "story",
	title = "Пресная вода",
	body  = "Вокруг океан, а пить нечего. Очиститель сделает воду чистой.",
	skip  = { Water = true },
	icon  = "rbxassetid://90221080738714",
	-- ПОСЛЕДНЯЯ ЦЕЛЬ — ГЛОТОК, а не заливка. Смысл цепочки в том, чтобы утолить
	-- жажду, а между заливкой очистителя и глотком ещё два действия: дождаться
	-- очистки и набрать воду в кружку. Раньше квест закрывался на заливке, и
	-- награда выдавалась игроку с полным очистителем и пустой шкалой жажды.
	-- Событие purifier:drank шлёт ThirstSystem.server.lua (action "drink").
	objectives = {
		{ eventType = "crafted:Cup",        goal = 1, label = "Скрафти кружку" },
		{ eventType = "crafted:Destitalor", goal = 1, label = "Скрафти очиститель воды" },
		{ eventType = "purifier:filled",    goal = 1, label = "Залей морскую воду в очиститель", shared = true },
		-- ⚠️ ПОСЛЕДНЯЯ ЦЕЛЬ ЗАКРЫВАЕТСЯ И ГЛОТКОМ, И ПОЛИВОМ.
		-- Раньше здесь стоял только глоток, и в связке с огородом выходила
		-- путаница: очиститель открывает ПОЛИВ грядки (поливать нечем), а квест
		-- при этом требовал воду ВЫПИТЬ — то есть извести ровно то, за чем игрок
		-- и пришёл. Событие purifier:used шлют оба места: ThirstSystem по глотку и
		-- PlanterService по поливу. Что игроку нужнее сейчас — решает подсказка
		-- (PurifierQuestHint), она смотрит, стоит ли на плоту сухая грядка.
		{ eventType = "purifier:used",      goal = 1, label = "Выпей воду или полей грядку", shared = true },
	},
	-- возврат потраченного пластика (2 на кружку + 4 на очиститель)
	reward = { kind = "resource", name = "Plastic", count = 6, icon = "rbxassetid://132919988751848" },
	permanent = true,
	-- ⚠️ ПОЯВЛЯЕТСЯ ПО ЖАЖДЕ, А НЕ СРАЗУ ПОСЛЕ ПЕРВОГО КВЕСТА.
	-- Открывает ThirstThought.client, когда шкала впервые падает ниже 20%: там же
	-- игрок думает «во рту пересохло». До этого совет крафтить очиститель
	-- беспричинен — пить ещё не хочется.
	gated = true,
})

-- ─── ОНБОРДИНГ-квест #2 — Ночлег ────────────────────────────────────
-- Появляется, когда игрока застала первая ночь: BedThought.client играет
-- мысль «нужна кровать» и переключает трекер сюда.
--
-- ⚠️ БЫЛО ДВЕ ЦЕЛИ, СТАЛА ОДНА.
-- Кровать крафтилась не в инвентаре, а в меню верстака, и только если верстак
-- уже стоял на плоту в 15 студах: без первого шага второй был физически
-- недоступен, поэтому верстак и был отдельной целью. Станцию убрали, кровать
-- переехала в обычный крафт (InventoryCrafting) — и первая цель превратилась бы
-- в задание собрать предмет, которого больше нет в списке. Осталась кровать.
--
-- Событие crafted:Bed шлёт теперь общий хук крафта InventoryCrafting.server.lua,
-- а не собственный обработчик кровати: своего у неё больше нет.
addQuest({
	id    = "onboarding_bed",
	kind  = "story",
	title = "Ночлег",
	body  = "На голых досках ночь не пережить. Собери лежанку.",
	skip  = { Bed = true },
	icon  = "rbxassetid://97461315404202",   -- иконка лежанки из инвентаря
	objectives = {
		{ eventType = "crafted:Bed", goal = 1, label = "Скрафти лежанку" },
	},
	-- возврат части потраченного на кровать
	reward = { kind = "resource", name = "Log", count = 5, icon = "rbxassetid://116178347748793" },
	permanent = true,
	-- ⚠️ ПОЯВЛЯЕТСЯ ПО СОБЫТИЮ, А НЕ СРАЗУ.
	-- До первой ночи игрок про ночлег и не думает; список квестов, забитый
	-- заданиями на будущее, читается как «всё уже открыто».
	gated = true,
})

-- ─── СТАРТОВЫЙ ОСТРОВ — цепочка из трёх ─────────────────────────────
-- Поднимается на второй день, на 30% дня (StartIsleStory.server.lua): катсцена,
-- мысль «земля!», и сразу первый квест. Дальше звенья открывает CHAIN.
--
-- Первая миссия ядовитого острова. Выдаётся после разговора по рации (PoisonCoveStory).
addQuest({
	id    = "poisoncove_pirate",
	kind  = "story",
	title = "Без шума",
	body  = "Голос в рации просит спасти пленного. Заметят тебя — награда вдвое меньше.",
	share = 0.5,
	icon  = "rbxassetid://96691360298069",
	objectives = {
		{ eventType = "kill:CovePirate", goal = 1, label = "Тихо убери пирата", shared = true },
		{ eventType = "freed:CoveCaptive", goal = 1, label = "Освободи пленного", shared = true },
	},
	reward = { kind = "resource", name = "Log", count = 4, icon = "rbxassetid://116178347748793" },
	permanent = true,
	gated = true,
})

addQuest({
	id    = "startisle_scout",
	kind  = "story",
	title = "Земля по курсу",
	body  = "На горизонте остров. Первая суша за всё время.",
	icon  = "rbxassetid://96691360298069",   -- листва: зелень = суша
	objectives = {
		-- шлёт StartIsleStory.server.lua, когда игрок реально стоит НА острове
		-- (луч под ноги, а не расстояние до центра: с плота рядом не считается)
		{ eventType = "reached:StartIsle", goal = 1, label = "Сойди на остров" },
	},
	reward = { kind = "resource", name = "Log", count = 4, icon = "rbxassetid://116178347748793" },
	permanent = true,
	-- открывает StartIsleStory сразу после катсцены: до появления острова квест
	-- «дойди до острова» читался бы как издевательство
	gated = true,
})

addQuest({
	id    = "startisle_cow",
	kind  = "story",
	title = "Дикая корова",
	body  = "На лугу пасётся корова. Это ужин на всю команду.",
	icon  = "rbxassetid://140237721809215",   -- сырое мясо из инвентаря
	-- ⚠️ ДВЕ ЦЕЛИ: УБИТЬ И ПОДОБРАТЬ.
	-- С одной только смертью квест закрывался в момент удара, и следом играла
	-- мысль «мясо есть» — при том что мясо в эту секунду лежало на траве, а у
	-- игрока в руках был топор. Подбор — отдельный шаг: с туши падает кусок,
	-- светится, игрок его поднимает, и вот тогда мясо действительно есть.
	objectives = {
		-- шлёт StartIsle.server.lua по смерти коровы острова
		{ eventType = "kill:Cow",      goal = 1, label = "Убей корову", shared = true },
		-- шлёт подбор дропа с туши (AnimalLife.server.lua, ProximityPrompt)
		{ eventType = "resource:Meat", goal = 1, label = "Подбери мясо", shared = true },
	},
	reward = { kind = "resource", name = "Leaves", count = 6, icon = "rbxassetid://96691360298069" },
	permanent = true,
	gated = true,
})

addQuest({
	id    = "startisle_meat",
	kind  = "story",
	title = "Мясо на углях",
	body  = "Сырое есть нельзя. Мангал, бревно в огонь — и готово.",
	icon  = "rbxassetid://110578314998395",   -- жареное мясо
	objectives = {
		-- шлёт GrillSystem.server.lua в момент, когда игрок СНИМАЕТ готовое
		-- с решётки: только там известно, кому засчитывать
		{ eventType = "cooked:Meat", goal = 1, label = "Пожарь мясо на мангале", shared = true },
	},
	reward = { kind = "resource", name = "Stone", count = 6, icon = "rbxassetid://96450657403376" },
	permanent = true,
	gated = true,
})

-- ⚠️ ЧЕТВЁРТОЕ ЗВЕНО ВЫДАЁТСЯ НЕ ВСЕГДА.
-- Если весло у игрока уже есть, задание «сделай весло» бессмысленно: событие
-- crafted:Paddle второй раз не придёт, и квест повис бы 1/1 навсегда. Поэтому
-- звено помечено в SKIP_IF_ALREADY_DONE (QuestState): при выдаче цепочка смотрит
-- на рюкзак и, если весло там, тихо пропускает квест целиком.
addQuest({
	id    = "startisle_paddle",
	kind  = "story",
	title = "Чем грести",
	body  = "Плот сам от берега не отойдёт. С веслом им можно править.",
	icon  = "rbxassetid://93358108538106",   -- иконка весла из крафта
	objectives = {
		-- общий хук крафта: crafted:<имя рецепта> шлёт InventoryCrafting
		{ eventType = "crafted:Paddle", goal = 1, label = "Скрафти весло" },
	},
	-- возврат пластика: весло стоит 1 бревно и 3 пластика
	reward = { kind = "resource", name = "Plastic", count = 4, icon = "rbxassetid://132919988751848" },
	permanent = true,
	gated = true,
})

-- Остров-аванпост
-- Поднимается через день после стартового (OutpostIsleStory.server.lua):
-- катсцена, мысль «тут кто-то есть», и сразу зачистка. Дальше звенья открывает
-- CHAIN, а последнее выдаёт сам повстанец при встрече — до разговора его не
-- существует.
--
addQuest({
	id    = "outpost_clear",
	kind  = "story",
	title = "Зачистить остров",
	body  = "На вышках двое пиратов. Без них остров снова свободен.",
	share = 0.5,
	icon  = "rbxassetid://133241956272699",   -- револьвер
	objectives = {
		-- шлёт OutpostIsleStory.server.lua по смерти каждого из гарнизона: свой
		-- счётчик, а не общий pirate:kill, иначе квест закрыли бы пираты с катера
		{ eventType = "killed:OutpostPirate", goal = 2, label = "Перебей гарнизон", shared = true },
	},
	-- Древесина для огнемёта.
	reward = { kind = "resource", name = "Log", count = 6, icon = "rbxassetid://116178347748793" },
	permanent = true,
	gated = true,
})

addQuest({
	id    = "outpost_burn",
	kind  = "story",
	title = "Выжечь заразу",
	body  = "Красная зараза душит поле. Собери огнемёт: огонь сам пойдёт по кустам.",
	share = 0.5,
	icon  = "rbxassetid://131695611244502",   -- факел
	objectives = {
		-- ⚠️ ЦЕЛЬ МЕНЬШЕ, ЧЕМ КУСТОВ НА ПОЛЕ (их двадцать), И ЭТО НАМЕРЕННО.
		-- Пожар ползёт сам, но пара кустов на отшибе может не заняться вовсе —
		-- при цели «все двадцать» квест повис бы на 18/20 навсегда. Это же число
		-- сценарий острова читает ОТСЮДА (BURN_GOAL в OutpostIsleStory), чтобы
		-- снять удержание зачистки ровно тогда же, когда закрывается квест.
		{ eventType = "burned:VirusCrop", goal = 12, label = "Сожги заражённые грядки", shared = true },
	},
	reward = { kind = "resource", name = "Plastic", count = 6, icon = "rbxassetid://132919988751848" },
	permanent = true,
	gated = true,
})

addQuest({
	id    = "outpost_islands",
	kind  = "story",
	title = "Освободить архипелаг",
	body  = "Повстанцы вернутся домой, если прогнать пиратов ещё с трёх островов.",
	share = 0.6,
	icon  = "rbxassetid://96691360298069",   -- листва: зелень = суша
	objectives = {
		-- шлёт OutpostIsleStory.server.lua, когда IslandClearSystem объявляет
		-- зачищенным ЛЮБОЙ следующий остров
		{ eventType = "cleared:Island", goal = 3, label = "Зачисти острова", shared = true },
	},
	reward = { kind = "resource", name = "Log", count = 12, icon = "rbxassetid://116178347748793" },
	permanent = true,
	-- открывает не CHAIN, а разговор с повстанцем: до встречи задания нет
	gated = true,
})

-- ═══ СЮЖЕТ ТОРГОВЦА (MerchantStory.server) ═══════════════════════════
-- Все четыре — по событию (gated): квест ставит на трекер сам сюжет, у всех
-- игроков на плоту сразу. Цели общие (shared): сделал один — засчитано всем.

-- Первая постройка (EarlyStart): открывает сервер после «Первого дерева».
-- Сеть ставят молотком, у пресса она не продаётся.
addQuest({
	id    = "early_first_building",
	kind  = "story",
	title = "Первая постройка",
	body  = "Поставь молотком ловчую сеть к краю плота. Она сама ловит хлам для пресса. Нужны две верёвки.",
	icon  = "rbxassetid://93617165412571",
	objectives = {
		{ eventType = "built:RaftNet", goal = 1, label = "Поставь ловчую сеть", shared = true },
	},
	reward = { kind = "resource", name = "Plank", count = 6, icon = "rbxassetid://118108820731466" },
	permanent = true,
	gated = true,
})

-- Подарок торговца на 3-й день: поставить рыбацкое место
addQuest({
	id    = "story_fishing_place",
	kind  = "story",
	title = "Подарок торговца",
	body  = "Торговец подарил рыбацкое место. Поставь его на край, лицом к воде.",
	icon  = "rbxassetid://79355503342560", model = "Raft_fishing_spot",
	objectives = {
		{ eventType = "placed:FishingSpot", goal = 1, label = "Поставь рыбацкое место", shared = true },
	},
	reward = { kind = "resource", name = "Log", count = 5, icon = "rbxassetid://116178347748793" },
	permanent = true,
	gated = true,
})

-- Первый житель: назначить его рыбаком (подсказки — TeamQuestHint.client)
addQuest({
	id    = "story_assign_fisher",
	kind  = "story",
	title = "Первый житель",
	body  = "На плоту новый человек, и он умеет ловить рыбу. Дай ему работу.",
	icon  = "rbxassetid://79355503342560",
	objectives = {
		{ eventType = "assigned:Fisher", goal = 1, label = "Назначь жителя рыбаком", shared = true },
	},
	reward = { kind = "resource", name = "Leaves", count = 6, icon = "rbxassetid://116178347748793" },
	permanent = true,
	gated = true,
})

-- Ферма от торговца: два участка и домик фермера
addQuest({
	id    = "story_farm_build",
	kind  = "story",
	title = "Своя ферма",
	body  = "Два участка рядом, вплотную к ним домик. И на плоту будут овцы.",
	skip  = { Farm = true },
	icon  = "rbxassetid://78760258555926", model = "Raft_farmer_hut",
	objectives = {
		{ eventType = "built:FarmBlock", goal = 2, label = "Поставь участки фермы", shared = true },
		{ eventType = "built:FarmerHut", goal = 1, label = "Поставь домик фермера", shared = true },
	},
	reward = { kind = "resource", name = "Compost", count = 6, icon = "rbxassetid://116178347748793" },
	permanent = true,
	gated = true,
})

-- Таверна: здесь собирают новых жителей
addQuest({
	id    = "story_tavern_build",
	kind  = "story",
	title = "Таверна",
	body  = "Сюда придут новые жители. Нужно место две на две клетки.",
	icon  = "rbxassetid://116178347748793", model = "IslandHall",
	objectives = {
		{ eventType = "built:IslandHall", goal = 1, label = "Поставь таверну", shared = true },
	},
	reward = { kind = "resource", name = "Log", count = 8, icon = "rbxassetid://116178347748793" },
	permanent = true,
	gated = true,
})

-- Индекс — день забега. Для будущих целей заранее договариваемся об имени
-- серверного события. Когда оно появится, достаточно убрать строку needs.
-- link использует существующую цепочку целиком, без второй карточки и выплаты.
local plan = {
	{
		id = "plan_hook_press", title = "Крюк и пресс",
		body = "Лови хлам крюком, а лишнее пресс на корме превратит в монеты.",
		icon = "rbxassetid://121862782555497", share = 1,
		objectives = {
			{ eventType = "hook:landed", goal = 10, label = "Поймай крюком" },
			{ eventType = "press:cycle", goal = 1, label = "Запусти пресс" },
		},
		reward = { kind = "resource", name = "Plank", count = 15, icon = "rbxassetid://118108820731466" },
	},
	{
		id = "plan_station", title = "Остановить отраву",
		body = "Станция травит море. Перекрой клапан — и вода очистится.", share = 0.5,
		icon = "rbxassetid://96691360298069",
		objectives = {
			{ eventType = "disabled:PoisonStation", goal = 1, label = "Перекрой клапан", shared = true },
		},
	},
	{
		id = "plan_harpoon", title = "Первый бросок",
		body = "Пора дать отпор. Зажми удар, отпусти — острога летит в пирата на острове или катере.",
		icon = "", model = "Harpoon", skip = { Harpoon = true }, share = 0.5,
		objectives = {
			{ eventType = "crafted:Harpoon", goal = 1, label = "Сделай острогу" },
			{ eventType = "kill:ThrownHarpoonPirate", goal = 1, label = "Убей пирата броском" },
		},
	},
	{
		needs = "Казарма на четыре койки и первый боец",
		id = "plan_barracks", title = "Первая казарма", body = "Построй казарму на четыре койки.",
		objectives = { { eventType = "built:Barracks", goal = 1, label = "Построй казарму", shared = true } },
	},
	{
		needs = "Назначение работника пресса и учёт сетей",
		id = "plan_nets", title = "Помощник", body = "Поставь две сети и найми работника пресса.",
		objectives = {
			{ eventType = "built:RaftNet", goal = 2, label = "Поставь сети", shared = true },
			{ eventType = "assigned:Press", goal = 1, label = "Найми работника", shared = true },
		},
	},
	{
		needs = "Верфь и катера игрока",
		id = "plan_guard", title = "Сторожевой", body = "Спусти на воду Сторожевой.",
		objectives = { { eventType = "launched:Guard", goal = 1, label = "Спусти катер", shared = true } },
	},
	{
		needs = "Подбор личного оружия убитого рейдера",
		id = "plan_raider", title = "Трофей", body = "Подбери оружие с убитого рейдера.",
		objectives = { { eventType = "picked:RaiderWeapon", goal = 1, label = "Подбери оружие" } },
	},
	{
		needs = "Ловец и его список приоритетов",
		id = "plan_collector", title = "Первый ловец", body = "Задай ловцу порядок сбора мусора.",
		objectives = { { eventType = "ordered:Collector", goal = 1, label = "Задай приоритеты", shared = true } },
	},
	{ link = { "outpost_clear", "outpost_burn" }, requireClear = true },
	{
		needs = "Босс «Клык» и повторная встреча",
		id = "plan_fang", title = "Клык", body = "Потопи катер капитана «Клыка».",
		objectives = { { eventType = "sunk:Boss10", goal = 1, label = "Потопи «Клык»", shared = true } },
	},
	{
		id = "plan_convoy", title = "Грузовой рейс",
		body = "Грузовой катер везёт ящики пиратам. Обыщи груз, пока охрана не смотрит.",
		extra = { { "Log", 30 } }, share = 0.5,
		icon = "rbxassetid://116178347748793",
		objectives = { { eventType = "looted:Convoy", goal = 1, label = "Обыщи груз на катере", shared = true } },
		reward = { kind = "resource", name = "Log", count = 60, icon = "rbxassetid://116178347748793" },
	},
	{
		needs = "Второй причал и построения флота",
		id = "plan_formation", title = "Строй катеров",
		body = "Построй второй катер и задай строй.",
		objectives = { { eventType = "ordered:Formation", goal = 1, label = "Задай строй двум катерам", shared = true } },
	},
	{
		needs = "Мины, перехватчик и приказ траления",
		id = "plan_mines", title = "Чистый фарватер",
		body = "Прикажи перехватчику снимать мины.",
		objectives = { { eventType = "ordered:Minesweeping", goal = 1, label = "Прикажи снять мины", shared = true } },
	},
	{
		id = "plan_iron", title = "Железная палуба",
		body = "Дерево держит пулю плохо. Обшей железом пять плит нижней палубы.", share = 0.5,
		icon = "rbxassetid://96450657403376",
		objectives = { { eventType = "reinforced:RaftFloor", goal = 5, label = "Обшей железом плиты", shared = true, live = true } },
	},
	{
		id = "plan_plantation", title = "Плантация",
		body = "На террасах растёт зараза. Сожги поле до последнего куста.", share = 0.5,
		icon = "rbxassetid://131695611244502",
		objectives = { { eventType = "burned:Plantation", goal = 1, label = "Выжги поле на террасах", shared = true } },
	},
	{
		needs = "Ночной конвой и учёт разных судов за одну ночь",
		id = "plan_night_convoy", title = "Ночной конвой",
		body = "Ограбь два разных грузовых судна за одну ночь.",
		objectives = { { eventType = "looted:NightConvoy", goal = 1, label = "Ограбь два судна за ночь", shared = true } },
	},
	{
		needs = "Фильтрация имени плота и установка флага",
		id = "plan_flag", title = "Свой флаг",
		body = "Дай плоту имя и подними флаг.",
		objectives = { { eventType = "raised:NamedRaftFlag", goal = 1, label = "Назови плот и подними флаг", shared = true } },
	},
	{
		needs = "Верфь и канонерка игрока",
		id = "plan_gunboat", title = "Дальний бой",
		body = "Построй канонерку за 220 брёвен.",
		objectives = { { eventType = "built:Gunboat", goal = 1, label = "Построй канонерку", shared = true } },
	},
	{
		needs = "Тушение разных очагов и учёт за ночь",
		id = "plan_fires", title = "Пожар на палубе",
		body = "Потуши три очага на палубе за одну ночь.",
		objectives = { { eventType = "extinguished:ThreeInNight", goal = 1, label = "Потуши три очага за ночь", shared = true } },
	},
	{
		needs = "Босс «Горн» и повторная встреча",
		id = "plan_horn", title = "Горн",
		body = "Потопи флагман «Горн».",
		objectives = { { eventType = "sunk:Boss20", goal = 1, label = "Потопи «Горн»", shared = true } },
	},
	{
		needs = "Охраняемый конвой и захват трёх грузов за рейс",
		id = "plan_three_cargo", title = "Под охраной",
		body = "Уведи все три груза из охраняемого конвоя.",
		objectives = { { eventType = "captured:GuardedConvoy", goal = 1, label = "Уведи три груза", shared = true } },
	},
	{
		needs = "Бронекатер, зона кормы и выстрел с канонерки",
		id = "plan_armour", title = "Слабое место",
		body = "Пробей корму бронекатера выстрелом с канонерки.",
		objectives = { { eventType = "pierced:ArmouredStern", goal = 1, label = "Пробей корму", shared = true } },
	},
	{
		needs = "Глушение карты и захват радиомачты",
		id = "plan_mast", title = "Снова в эфире",
		body = "Верни радиомачту и восстанови связь.",
		objectives = { { eventType = "recaptured:RadioMast", goal = 1, label = "Верни радиомачту", shared = true } },
	},
	{
		needs = "Атака танкера на ферму и исход обороны",
		id = "plan_tanker", title = "Чистая вода",
		body = "Не подпусти ядовитый танкер к ферме.",
		objectives = { { eventType = "defended:FarmFromTanker", goal = 1, label = "Защити ферму", shared = true } },
	},
	{
		needs = "Отдельная верфь танкеров и её зачистка",
		id = "plan_shipyard", title = "Верфь танкеров",
		body = "Освободи верфь ядовитых танкеров.",
		objectives = { { eventType = "cleared:TankerShipyard", goal = 1, label = "Освободи верфь танкеров", shared = true } },
	},
	{
		needs = "Конвой Цитадели и перехват четырёх грузов за рейс",
		id = "plan_citadel_cargo", title = "Последний рейс",
		body = "Перехвати четыре груза для Цитадели.",
		objectives = { { eventType = "captured:CitadelConvoy", goal = 1, label = "Перехвати четыре груза", shared = true } },
	},
	{
		needs = "Верфь и флагман игрока",
		id = "plan_flagship", title = "Флагман",
		body = "Построй флагман за 480 брёвен.",
		objectives = { { eventType = "built:Flagship", goal = 1, label = "Построй флагман", shared = true } },
	},
	{
		needs = "Волна гвардии и учёт потерь защитников",
		id = "plan_guardians", title = "Без потерь",
		body = "Отбей атаку гвардии, не потеряв ни одного защитника.",
		objectives = { { eventType = "defended:GuardNoLosses", goal = 1, label = "Удержи палубу без потерь", shared = true } },
	},
	{
		needs = "Приказы всем ролям и проверка состава команды",
		id = "plan_orders", title = "Перед штурмом",
		body = "Раздай приказы всем жителям плота.",
		objectives = { { eventType = "ordered:AllResidents", goal = 1, label = "Раздай приказы всем", shared = true } },
	},
	{
		needs = "Цитадель, «Левиафан» и главный насос",
		id = "plan_leviathan", title = "Главный насос",
		body = "Потопи «Левиафан» и закрой главный насос под Цитаделью.",
		objectives = {
			{ eventType = "sunk:Boss30", goal = 1, label = "Потопи «Левиафан»", shared = true },
			{ eventType = "disabled:CitadelPump", goal = 1, label = "Закрой насос", shared = true },
		},
	},
}
for day, row in ipairs(plan) do
	if row.link then
		for _, id in ipairs(row.link) do catalog[id].planDay = day end
	elseif not row.needs then
		row.kind, row.gated, row.permanent, row.planDay = "story", true, true, day
		addQuest(row)
	end
end

-- ═══ ДЕЛО ПЛОТА: одно короткое дело в день, с четвёртого дня ═══════════
-- Заполняет дни, на которые в плане нет истории. Каждое дело платит за
-- следующее улучшение; накопили на него — приходит order_up_* с просьбой это
-- улучшение сделать. Какое дело сегодня — QuestDirector, выдача — syncOrder в
-- QuestState. Они повторяются, поэтому permanent здесь нет намеренно.
-- Все цели общие: плот один, дело одно на команду.
-- ⚠️ НИ ОДНОГО ДЕЛА ПРО АБОРДАЖ: ночью приходят только катера, на палубу они
-- не лезут.
for _, row in ipairs({
	{
		id = "order_hook", title = "Улов плота", icon = "rbxassetid://121862782555497",
		body = "Волна несёт добро мимо. Не дай ему уплыть.",
		objectives = { { eventType = "hook:landed", goal = 8, label = "Поймай крюком", shared = true } },
	},
	{
		id = "order_fish", title = "Рыба на продажу", icon = "rbxassetid://79355503342560",
		body = "Рыбак обещал полный ящик. Накорми его и дай работать.",
		objectives = { { eventType = "sold:Fish", goal = 5, label = "Рыбак продаёт рыбу", shared = true } },
	},
	{
		id = "order_deck", title = "Палуба шире", icon = "rbxassetid://86264127232874",
		body = "Команде тесно. Пристрой место под новые постройки.",
		objectives = { { eventType = "built:RaftFloor", goal = 3, label = "Пристрой клетки плота", shared = true } },
	},
	{
		id = "order_boat", title = "Катер на дно", icon = "rbxassetid://133241956272699", share = 0.5,
		body = "Пиратский катер кружит рядом. Пробей ему корпус первым.",
		objectives = { { eventType = "sunk:PirateBoat", goal = 1, label = "Потопи катер пиратов", shared = true } },
	},
	{
		id = "order_press", title = "Хлам в монеты", icon = "rbxassetid://93617165412571",
		body = "Лишнее сырьё гниёт в рюкзаке. Пресс на корме берёт всё.",
		objectives = { { eventType = "press:cycle", goal = 4, label = "Запусти пресс", shared = true } },
	},
	{
		id = "order_search", title = "Чужие шкафы", icon = "rbxassetid://86632287242518",
		body = "Хозяева бежали с острова в спешке. Посмотри, что осталось.",
		objectives = { { eventType = "searched:Furniture", goal = 3, label = "Обыщи мебель на острове", shared = true } },
	},
}) do
	row.kind, row.gated, row.order, row.prefer = "story", true, true, "coins"
	addQuest(row)
end
for name, text in pairs({
	Raft_fishing_spot = { "Улов побольше", "Монет хватает. С новым местом рыба пойдёт дороже.", "Улучши рыбацкое место" },
	Raft_farmer_hut   = { "Крепкая ферма", "Монет хватает. Фермер просит дом получше.", "Улучши домик фермера" },
	IslandHall        = { "Таверна для всех", "Монет хватает. Новые жители придут быстрее.", "Улучши таверну" },
}) do
	addQuest({
		id = "order_up_" .. name, kind = "story", gated = true, upgrade = name, only = "Deck", share = 0.6,
		title = text[1], body = text[2], icon = "rbxassetid://86264127232874",
		model = name,
		objectives = { { eventType = "upgraded:" .. name, goal = 1, label = text[3], shared = true } },
	})
end

--[[ ⚠️ СНЯТЫЕ КВЕСТЫ: В ИГРЕ ИХ НЕТ, НО СТАРЫЕ СЕЙВЫ О НИХ ПОМНЯТ.
     «Наруби десять брёвен», «три пирата за 30 секунд» и две английские истории
     про верстак и стены выброшены: ни верстака, ни рубки на воде в игре больше
     нет. Отметка «пройдено» в сейве остаётся как есть, начатое молчит, а
     незабранную награду платим отсюда. Сундуков-наград тоже нет — вместо них
     материалы. ]]
local function old(name, count)
	return { reward = { kind = "resource", name = name, count = count } }
end
local retired = {
	lostInTheWoods = old("Log", 10), strandedSurvivor = old("Log", 10),
	daily_logs = old("Log", 10), daily_plastic = old("Plastic", 8), daily_leaves = old("Leaves", 6),
	daily_stones = old("Stone", 6), daily_craft_workbench = old("Log", 15), daily_plant_berries = old("Leaves", 10),
	challenge_logs_30s = old("Log", 25), challenge_pirate_kills_30s = old("Plastic", 15),
	challenge_stones_45s = old("Stone", 12), challenge_plastic_60s = old("Plastic", 20),
}
for id, row in pairs(retired) do row.id = id end

-- ─── Filtered views (helper queries used by QuestState in C6+) ───────
-- Returned tables are fresh copies so callers can mutate freely.

local function getByKind(kind)
	local out = {}
	for _, q in pairs(catalog) do
		if q.kind == kind then table.insert(out, q) end
	end
	return out
end

-- ─── Publish ────────────────────────────────────────────────────────

_G.QuestCatalog = {
	plan       = plan,
	retired    = retired,
	get        = function(id) return catalog[id] end,
	all        = function() return catalog end,
	getByKind  = getByKind,
	addQuest   = addQuest,   -- re-exported in case future flows want to register dynamically
}
