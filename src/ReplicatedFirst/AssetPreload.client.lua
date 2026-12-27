local print, warn = (function() local RS = game:GetService("RunService") if RS:IsServer() then return print, warn end local P, W, Pl = print, warn, game:GetService("Players") local function ok() local p = Pl.LocalPlayer return p ~= nil and p:GetAttribute("DevLogs") == true end return function(...) if ok() then P(...) end end, function(...) if ok() then W(...) end end end)() -- DevLogs: клиентские логи видят только админы (флаг ставит DevLogFlag.server)
-- AssetPreload.client.lua
-- Lives in ReplicatedFirst, which runs BEFORE every other client script — its
-- yields happen during the default Roblox loading screen rather than after the
-- player spawns.
--
-- Warm the actual deck, sky and HUD first. Templates, crops, tools and
-- other scenes must not contend with the spawn view or stall boarding.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local BG_PAUSE = 0.6 -- пауза между пакетами фоновой очереди

--===================== ЭШЕЛОН 1: загрузочный экран =====================

local MONOLITH_ICONS = {
	"rbxassetid://116178347748793", -- Дерево (Log)
	"rbxassetid://96691360298069",  -- Листва (Leaves)
	"rbxassetid://78760258555926",  -- Компост (Compost)
	"rbxassetid://96450657403376",  -- Камень (Stone)
	"rbxassetid://72890243946368",  -- Слиток (Iron_Ingot)
	"rbxassetid://132919988751848", -- Пластик (Plastic)
	"rbxassetid://82715612463476",  -- превью «Патроны»
	"rbxassetid://137747693080979", -- превью «Еда»
}
local ReplicatedFirst = game:GetService("ReplicatedFirst")

-- Warmup counters describe only requests for the first view.
local function afterLanding()
	local deadline = os.clock() + 24
	while not ReplicatedFirst:GetAttribute("CurtainLifting") and os.clock() < deadline do
		task.wait(.15)
	end
end

local gateTotal, gateDone = 0, 0

local function gateAdd(n)
	gateTotal += n
	ReplicatedFirst:SetAttribute("WarmupTotal", gateTotal)
end

local function gateStep()
	gateDone += 1
	ReplicatedFirst:SetAttribute("WarmupDone", gateDone)
end

local function gateFinish(attr, label, t0)
	ReplicatedFirst:SetAttribute(attr, true)
	print(("[AssetPreload] %s: готово за %.1fс"):format(label, os.clock() - t0))
end

ReplicatedFirst:SetAttribute("WarmupTotal", 0)
ReplicatedFirst:SetAttribute("WarmupDone", 0)
ReplicatedFirst:SetAttribute("WarmupIconsDone", false)
ReplicatedFirst:SetAttribute("WarmupRaftDone", false)
ReplicatedFirst:SetAttribute("WarmupSkyDone", false)

--[[ ⚠️ НЕБО И ТУМАН — ПОД ШТОРКОЙ, А НЕ ПОСЛЕ ВХОДА.
     Дымку горизонта рисует скайбокс океана (картинки Air*), а ставит его
     OceanSky — клиентский скрипт из StarterPlayerScripts, он стартует только
     вместе с персонажем. Картинки начинали качаться уже в мире, и игрок видел,
     как туман долго «прогружается» (владелец). Теперь качаем их здесь, сразу
     ставим в небо и рисуем под шторкой; экран загрузки ждёт WarmupSkyDone.
     OceanSky потом найдёт этот же Sky и выставит те же id — ничего не мигнёт.
     ID продублированы из StarterPlayerScripts/OceanSkyAssets.lua (клиентский
     модуль оттуда отсюда не достать) — меняешь там, поменяй и здесь. ]]
local SKY_FACES = {
	Bk = "rbxassetid://124483825724345",
	Dn = "rbxassetid://92705321766079",
	Ft = "rbxassetid://119289779667517",
	Lf = "rbxassetid://115729333875612",
	Rt = "rbxassetid://100575830008816",
	Up = "rbxassetid://99463625885697",
}
local SKY_MOON = "rbxassetid://94532002902876"
task.spawn(function()
	local t0 = os.clock()
	-- В лобби своё небо: его не трогаем, шаг сразу готов.
	local okInfo, info = pcall(function() return require(ReplicatedStorage:WaitForChild("BuildInfo", 10)) end)
	if okInfo and type(info) == "table" and type(info.isLobby) == "function" and info.isLobby() then
		gateFinish("WarmupSkyDone", "небо (лобби — пропуск)", t0)
		return
	end
	local list = { SKY_MOON }
	for _, id in pairs(SKY_FACES) do list[#list + 1] = id end
	gateAdd(#list)
	pcall(function()
		local Lighting = game:GetService("Lighting")
		local sky = Lighting:FindFirstChildOfClass("Sky") or Instance.new("Sky")
		for face, id in pairs(SKY_FACES) do sky["Skybox" .. face] = id end
		sky.MoonTextureId = SKY_MOON
		sky.Parent = Lighting
	end)
	-- Пара кадров, чтобы скайбокс успел попасть в видеопамять до снятия шторки.
	pcall(function() ContentProvider:PreloadAsync(list, function() gateStep() end) end)
	for _ = 1, 3 do game:GetService("RunService").RenderStepped:Wait() end
	gateFinish("WarmupSkyDone", "небо и туман", t0)
end)

--[[ ⚠️ ДУБЛИКАТЫ ID, И ИХ НЕ ИЗБЕЖАТЬ.
     Иконки HUD и кнопок лежат в LocalScript'ах StarterPlayerScripts, а мы — в
     ReplicatedFirst: require клиентского скрипта невозможен. Меняешь картинку
     там — поправь и здесь, иначе греться будет старая.
     Источники: UIManager (полоски и монеты), ShopButton, SettingsButton,
     MapButton, PickupHint, Quests/QuestEntryButton. ]]
local HUD_ICONS = {
	"rbxassetid://93617165412571",  -- монеты
	"rbxassetid://85208348940307",  -- сытость
	"rbxassetid://107900227969593", -- жажда
	"rbxassetid://96378076686911",  -- здоровье
	"rbxassetid://127337495800958", -- радиация
	"rbxassetid://107034803089809", -- воздух
	"rbxassetid://102918660786025", -- кнопка магазина
	"rbxassetid://79587250133011",  -- кнопка настроек
	"rbxassetid://140433394148738", -- карта: закрытая
	"rbxassetid://70444773611719",  -- карта: телефон
	"rbxassetid://116555452678480", -- карта: клавиатура
	"rbxassetid://89189791827999",  -- подсказка «E»
	"rbxassetid://119074861532109", -- кнопка квестов
	"rbxassetid://127581807351214", -- бейдж квестов
}

--[[ ⚠️ ИКОНКИ ИНВЕНТАРЯ НЕ ДУБЛИРУЕМ — ИХ ЗА СОТНЮ.
     Списки живут в InventoryUI (клиентский скрипт), скопировать их сюда значит
     обречь копию разъехаться на первой же замене арта. Поэтому берём КЛЮЧИ из
     модулей ReplicatedStorage, а id спрашиваем у самого инвентаря через
     _G.GetItemIcon. Он появляется позже нас — StarterPlayerScripts стартуют
     после ReplicatedFirst, — поэтому ждём его с коротким сроком и без него
     просто пропускаем пакет: у экрана загрузки всё равно свой потолок. ]]
local function inventoryIcons()
	local out, seen = {}, {}
	local deadline = os.clock() + 8
	while typeof(_G.GetItemIcon) ~= "function" and os.clock() < deadline do
		task.wait(0.1)
	end
	if typeof(_G.GetItemIcon) ~= "function" then
		warn("[AssetPreload] _G.GetItemIcon не появился — иконки инвентаря греть нечем")
		return out
	end

	local keys = {}
	local okRes, ResourceNames = pcall(function()
		return require(ReplicatedStorage:WaitForChild("ResourceNamesRu", 5))
	end)
	if okRes and type(ResourceNames) == "table" then
		for key in pairs(ResourceNames) do keys[#keys + 1] = key end
	end
	local okItems, ItemNames = pcall(function()
		return require(ReplicatedStorage:WaitForChild("ItemNamesRu", 5))
	end)
	if okItems and type(ItemNames) == "table" and type(ItemNames.TOOLS) == "table" then
		for key in pairs(ItemNames.TOOLS) do keys[#keys + 1] = key end
	end

	for _, key in ipairs(keys) do
		local ok, id = pcall(_G.GetItemIcon, key)
		if ok and type(id) == "string" and id ~= "" and not seen[id] then
			seen[id] = true
			out[#out + 1] = id
		end
	end
	return out
end

-- ПАКЕТ ИКОНОК: его ждёт экран загрузки. Всё мелкое, скачивается быстро, и
-- именно это игрок видит в первом же кадре после шторки.
task.spawn(function()
	local t0 = os.clock()
	gateAdd(#HUD_ICONS)
	pcall(function() ContentProvider:PreloadAsync(HUD_ICONS, function() gateStep() end) end)
	gateFinish("WarmupIconsDone", "HUD", t0)
	afterLanding()
	local list = {}
	for _, id in ipairs(MONOLITH_ICONS) do list[#list + 1] = id end

	local okTheme, UITheme = pcall(function()
		return require(ReplicatedStorage:WaitForChild("UITheme", 5))
	end)
	if okTheme and type(UITheme) == "table" and type(UITheme.Icons) == "table" then
		for _, id in pairs(UITheme.Icons) do
			if type(id) == "string" and id ~= "" then list[#list + 1] = id end
		end
	end

	for _, id in ipairs(inventoryIcons()) do list[#list + 1] = id end

	pcall(function() ContentProvider:PreloadAsync(list) end)
	--[[ ⚠️ СКАЧАТЬ МАЛО — НУЖНО ОДИН РАЗ НАРИСОВАТЬ. Иконки монолита и инвентаря
	     после PreloadAsync всё равно проявлялись на глазах: картинка попадает в
	     видеопамять, только когда её впервые рисуют. Рисуем все под шторкой
	     загрузки (ModelIcon.warmImages) — игрок их не видит, а к открытию меню
	     они уже готовы. ]]
	pcall(function()
		local mod = ReplicatedStorage:WaitForChild("ModelIcon", 5)
		if mod then
			local n = require(mod).warmImages(list)
			print(("[AssetPreload] иконки нарисованы скрыто (полка IconWarmShelf): %d"):format(n))
		end
	end)

end)

local ASSETS = {
	-- Sand Bag, sand-content stage textures.
	"rbxassetid://107012847180882",  -- 0 % (empty, shared with clay)
	"rbxassetid://87535824644391",   -- 10 % sand
	"rbxassetid://102984915310557",  -- 30 % sand
	"rbxassetid://132918131694676",  -- 50 % sand
	"rbxassetid://135545427179049",  -- 70 % sand
	"rbxassetid://76170913773356",   -- 100 % sand

	-- Sand Bag, clay-content stage textures.
	"rbxassetid://137121316772176",  -- 10 % clay
	"rbxassetid://94079996711573",   -- 30 % clay
	"rbxassetid://71260002598684",   -- 50 % clay
	"rbxassetid://85470636629483",   -- 70 % clay
	"rbxassetid://115968010442225",  -- 100 % clay

	-- Shared close-button art (used by QuestMenu + SandBagUI).
	"rbxassetid://76127527205295",
	-- (иконки монолита вынесены в отдельный параллельный спавн выше)
}

-- PreloadAsync is synchronous (yields), поэтому в фоне: иначе загрузочный экран
-- после телепорта растянулся бы на десяток скачиваний текстур.
task.spawn(function()
	afterLanding()
	pcall(function() ContentProvider:PreloadAsync(ASSETS) end)
end)

-- ждёт появления инстанса по имени (рекурсивно), не выжигая таймаут WaitForChild
local function awaitInstance(parent, name, seconds)
	local deadline = os.clock() + (seconds or 20)
	while os.clock() < deadline do
		local found = parent:FindFirstChild(name, true)
		if found then return found end
		task.wait(0.25)
	end
	return nil
end

-- Рюкзак-туториал: меш и текстуры должны быть тёплыми СО СТАРТА — иначе модель
-- «моргает» (мешпарт на миг всплывает без текстуры) и кажется, что «E» запаздывает.
task.spawn(function()
	pcall(function()
		local bp = awaitInstance(Workspace, "BackPack", 15)
		if bp then ContentProvider:PreloadAsync({ bp }) end
	end)
end)

-- The nine starter tiles use the same mesh and texture. Preload each
-- distinct floor once, without traversing unrelated sounds in the press.
task.spawn(function()
	local t0 = os.clock()
	local deck = {}
	repeat
		local raft = Workspace:FindFirstChild("Raft")
		if raft and raft.PrimaryPart and Workspace:GetAttribute("RaftReady") then
			local seen = {}
			for _, tile in ipairs(raft:GetChildren()) do
				if tile.Name ~= "Raft_part" then continue end
				local floor = tile:FindFirstChild("raft_floor", true)
				if not floor or not floor:IsA("BasePart") or floor.Transparency >= 1 then continue end
				local key = floor:IsA("MeshPart") and (floor.MeshId .. "|" .. floor.TextureID) or floor.Name
				if not seen[key] then
					seen[key] = true
					table.insert(deck, floor)
				end
			end
		end
		if #deck == 0 then task.wait(.06) end
	until #deck > 0 or ReplicatedFirst:GetAttribute("CurtainLifting") or os.clock()-t0 > 23
	if #deck == 0 then return end
	gateAdd(#deck)
	-- The renderer may finish these requests before PreloadAsync gets
	-- its turn. A cached deck need not wait for unrelated texture jobs.
	local function available()
		for _, floor in ipairs(deck) do
			if not floor:IsA("MeshPart") or floor.MeshId == "" then return false end
			if ContentProvider:GetAssetFetchStatus(floor.MeshId) ~= Enum.AssetFetchStatus.Success then return false end
			if floor.TextureID ~= "" and ContentProvider:GetAssetFetchStatus(floor.TextureID) ~= Enum.AssetFetchStatus.Success then return false end
		end
		return true
	end
	local function markDeck()
		if ReplicatedFirst:GetAttribute("WarmupRaftDone") then return end
		for _ = 1, #deck do gateStep() end
		gateFinish("WarmupRaftDone", "палуба", t0)
	end
	task.spawn(function()
		while not ReplicatedFirst:GetAttribute("WarmupRaftDone") and os.clock()-t0 < 22 do
			local ok, cached = pcall(available)
			if not ok then return end
			if cached then markDeck() return end
			task.wait(.10)
		end
	end)
	for attempt = 1, 2 do
		local failed = false
		local ok = pcall(function()
			ContentProvider:PreloadAsync(deck, function(_, status)
				if status ~= Enum.AssetFetchStatus.Success then failed = true end
			end)
		end)
		if ok and not failed then
			markDeck()
			return
		end
		task.wait(.15)
	end
	warn("[AssetPreload] ошибка загрузки настила")
end)

-- ⚠️ ГРЯДКА: ГРЕЕМ ВСЕ ЕЁ ВИДЫ ЗАРАНЕЕ, А НЕ КОГДА ОНИ ПОНАДОБЯТСЯ.
-- Грядка не «перекрашивается», а МЕНЯЕТ МЕШ: сухая → политая, росток → всходы →
-- спелое, и у каждой культуры своя тройка (PlanterService раскладывает их в
-- ReplicatedStorage/PlanterBases и /Crops). Каждый такой меш игрок видит впервые
-- ровно в момент подмены — и на секунду получает серую болванку без текстуры
-- посреди действия: полил и смотришь, как грядка «догружается».
-- Прогреваем обе папки целиком: их немного, а платить за них лучше на загрузочном
-- экране, чем в кадре, где игрок ждёт отклика.
task.spawn(function()
	afterLanding()
	pcall(function()
		for _, folderName in ipairs({ "PlanterBases", "Crops" }) do
			local folder = ReplicatedStorage:FindFirstChild(folderName)
				or awaitInstance(ReplicatedStorage, folderName, 20)
			if folder then ContentProvider:PreloadAsync({ folder }) end
		end
		-- сам шаблон грядки: его ставят из рюкзака, и первый экземпляр иначе
		-- всплывает без текстуры прямо под курсором
		-- по имени, а не по месту: модели разложены по папкам (см. AssetFind)
		local tpl = ReplicatedStorage:FindFirstChild("Raft_planter")
			or ReplicatedStorage:FindFirstChild("Raft_planter", true)
		if tpl then ContentProvider:PreloadAsync({ tpl }) end
		print("[AssetPreload] грядки прогреты: базы, культуры, шаблон")
	end)
end)

--===================== ЭШЕЛОН 2: фоновая очередь =====================

-- job = { label, get() -> список инстансов/строк, draw = рисовать ли скрыто }
local jobs = {}
-- draw (необязательный) — функция, возвращающая МОДЕЛИ, которые после скачивания
-- надо ещё и нарисовать скрыто. Отдельно от get: качаем мы не модель целиком, а
-- только её визуальные части (см. пакет работников ниже).
local function addJob(label, get, draw)
	jobs[#jobs + 1] = { label = label, get = get, draw = draw }
end

--[[ СКАЧАТЬ — ЕЩЁ НЕ ЗНАЧИТ ГОТОВО. PreloadAsync кладёт ассет в память, но в
     ВИДЕОПАМЯТЬ меш и текстура попадают только когда их впервые нарисовали.
     Для иконок это уже решено полкой IconWarmShelf (ModelIcon.warmImages/warm):
     кадр рисуется скрыто — под шторкой загрузки в полный размер, после неё
     уголком в пару пикселей под кнопкой меню Roblox. Моделям нужно ровно то же,
     поэтому гоним их через ту же полку, а не изобретаем вторую. ]]
local function drawHidden(items)
	local mod = ReplicatedStorage:FindFirstChild("ModelIcon")
	if not mod then return 0 end
	local okReq, MI = pcall(require, mod)
	if not okReq or type(MI) ~= "table" then return 0 end
	local drawn, images = 0, {}
	for _, it in ipairs(items) do
		if typeof(it) == "Instance" and it:IsA("Model") then
			if pcall(MI.warm, it, it:GetAttribute("WarmCopies")) then drawn += 1 end
		elseif type(it) == "string" and it ~= "" then
			images[#images + 1] = it
		end
	end
	if #images > 0 then
		local okImg, cnt = pcall(MI.warmImages, images)
		if okImg and type(cnt) == "number" then drawn += cnt end
	end
	return drawn
end

-- 0) Курсор-лейка над грядкой (PlanterInteract): картинка появлялась при
--    первом наведении пустым местом и прорисовывалась на глазах (владелец,
--    2026-11-24). Качаем и рисуем скрыто на полке иконок первым же пакетом.
--    ID продублирован из PlanterInteract.CURSOR_WATER_ASSET — менять вместе.
local PLANTER_CURSOR = "rbxassetid://90418580631248"
addJob("курсор-лейка грядки", function() return { PLANTER_CURSOR } end,
	function() return { PLANTER_CURSOR } end)

-- 1) Иконки UI пушек: коллекция, рулетка наград (появляется ТОЛЬКО ночью, к
--    этому моменту всё уже должно быть в кэше), рамки редкости и звёзды.
addJob("иконки пушек", function()
	local mod = ReplicatedStorage:FindFirstChild("WeaponCollectionCatalog")
	if not mod then return nil end
	local ok, Catalog = pcall(require, mod)
	if not ok or type(Catalog) ~= "table" then return nil end
	local list = {}
	local function push(v) if type(v) == "string" and v ~= "" then list[#list + 1] = v end end
	push(Catalog.STAR_FULL)
	push(Catalog.STAR_HALF)
	for _, v in pairs(Catalog.RARITY_BG or {}) do push(v) end -- фоны редкости
	for _, w in ipairs(Catalog.Weapons or {}) do
		if type(w) == "table" then push(w.icon) end
	end
	return list
end)

--[[ 2) РАБОТНИКИ ПОСТРОЕК — ТОТ ЖЕ СЛУЧАЙ, ЧТО И ИКОНКИ, ТОЛЬКО ЗАМЕТНЕЕ.
     Фермер и рыбак появляются не на старте, а В СЕКУНДУ, когда игрок поставил
     здание: до неё их меши, текстуры и костюм никто не качал. На слабом канале
     работник выходит в мир ПУСТЫМ МЕСТОМ — MeshPart с нескачанным мешем движок
     не рисует вовсе, — и дальше проявляется по частям прямо на глазах.
     Поэтому качаем их заранее фоном и тут же рисуем скрыто на полке иконок.
     Почему фоном, а не на загрузочном экране: до первой постройки проходят
     минуты, а шторка и так висит около десяти секунд — платить ею за то, что
     понадобится нескоро, незачем.
     Выжившие сюда же: SurvivorsUI их только СКАЧИВАЕТ (PreloadAsync без
     отрисовки), а назначенный в здание капитан встаёт на место работника той же
     моделью — значит, ему нужен тот же прогрев. ]]
local workerModels = nil   -- считаем один раз: список нужен и качалке, и рисовалке
local function buildingWorkers()
	if workerModels then return workerModels end
	local list, seen = {}, {}
	local function push(inst)
		if typeof(inst) == "Instance" and inst:IsA("Model") and not seen[inst] then
			seen[inst] = true
			list[#list + 1] = inst
		end
	end

	-- ФЕРМЕР: имя шаблона — в RaftFarmConfig, сам он лежит не в корне хранилища,
	-- поэтому ищем через AssetFind (как это делает сама ферма).
	local okCfg, FarmCfg = pcall(function()
		return require(ReplicatedStorage:WaitForChild("RaftFarmConfig", 5))
	end)
	local okFind, AssetFind = pcall(function()
		return require(ReplicatedStorage:WaitForChild("AssetFind", 5))
	end)
	if okFind and AssetFind then
		local name = (okCfg and type(FarmCfg) == "table" and FarmCfg.FARMER) or "Farmer"
		push(AssetFind.find(name))
	end

	-- РЫБАК: имя шаблона — в FishingConfig, шаблон лежит прямо в ReplicatedStorage
	-- (RaftFishing берёт его тем же именем).
	local okFish, FishCfg = pcall(function()
		return require(ReplicatedStorage:WaitForChild("FishingConfig", 5))
	end)
	if okFish and type(FishCfg) == "table" then
		push(ReplicatedStorage:FindFirstChild(FishCfg.TemplateName or "Fisherman_R6"))
	end

	-- ВЫЖИВШИЕ: модели стоят в Workspace (портретная сцена), оттуда же клонируется
	-- работник при назначении капитана в здание.
	local okDefs, Defs = pcall(function()
		return require(ReplicatedStorage:WaitForChild("SurvivorDefs", 5))
	end)
	if okDefs and type(Defs) == "table" and type(Defs.CATALOG) == "table" then
		for _, def in pairs(Defs.CATALOG) do
			local okM, m = pcall(Defs.find, def.model)
			if okM then push(m) end
		end
	end

	workerModels = list
	return list
end

--[[ ⚠️ КАЧАЕМ НЕ МОДЕЛЬ ЦЕЛИКОМ, А ЕЁ ВИДИМЫЕ ЧАСТИ.
     PreloadAsync на Model берёт ВСЕ ссылки внутри, включая Sound. Недоступный
     звук (в Studio их полный Output: «User is not authorized to access Asset»)
     движок ретраит долго и всё это время держит занятым канал загрузки — ровно
     та беда, из-за которой выше отказались греть острова, и ровно та, от
     которой работники и становились невидимыми. Нам нужны меш, текстура и
     костюм — их и перечисляем поимённо. ]]
-- CharacterMesh здесь не для красоты: у R6 тело задаётся именно им, и без него
-- прогрелась бы одежда, а сам работник остался бы «болванкой».
local VISUAL = { "MeshPart", "SpecialMesh", "CharacterMesh", "Decal", "Texture",
	"SurfaceAppearance", "Shirt", "Pants", "ShirtGraphic" }

--[[ 3) ПОСТРОЙКИ-ПОДАРКИ И ЗДАНИЯ ПЛОТА: рыбацкое место, ферма, дом фермера,
     таверна. Их 3D-иконка нужна внезапно — в окне торговца (карточка подарка)
     и в хотбаре, когда тул выдан, — и новая рамка ViewportFrame рисовала модель
     на глазах пару секунд. Качаем и рисуем скрыто заранее, по ДВА готовых кадра:
     после «Забрать бесплатно» модель видна сразу и в окне, и в слоте хотбара. ]]
local BUILDING_ICONS = { "Raft_fishing_spot", "Raft_farm_block", "Raft_farmer_hut", "IslandHall" }
local buildingModels = nil
local function buildingTemplates()
	if buildingModels then return buildingModels end
	local okFind, AssetFind = pcall(function()
		return require(ReplicatedStorage:WaitForChild("AssetFind", 5))
	end)
	local list = {}
	for _, name in ipairs(BUILDING_ICONS) do
		local m = okFind and AssetFind and AssetFind.find(name)
		if typeof(m) == "Instance" and m:IsA("Model") then
			m:SetAttribute("WarmCopies", 2)   -- drawHidden → ModelIcon.warm(m, 2)
			list[#list + 1] = m
		end
	end
	buildingModels = list
	return list
end

addJob("постройки плота", function()
	local out = {}
	for _, m in ipairs(buildingTemplates()) do
		for _, d in ipairs(m:GetDescendants()) do
			for _, cls in ipairs(VISUAL) do
				if d:IsA(cls) then
					out[#out + 1] = d
					break
				end
			end
		end
	end
	return out
end, buildingTemplates)

addJob("работники построек", function()
	local out = {}
	for _, m in ipairs(buildingWorkers()) do
		for _, d in ipairs(m:GetDescendants()) do
			for _, cls in ipairs(VISUAL) do
				if d:IsA(cls) then
					out[#out + 1] = d
					break
				end
			end
		end
	end
	return out
end, buildingWorkers)

-- (иконки монолита переехали в ЭШЕЛОН 1 выше — загружаются на загрузочном экране,
--  гарантированно тёплые к первому открытию меню)

-- ⚠️ МОДЕЛИ ПОСТРОЕК И ОСТРОВА В ФОНЕ НЕ ПРЕЛОАДИМ — только мелкие иконки выше.
-- PreloadAsync на модель с мешами, где часть
-- ассетов недоступна (в Studio — «doesn't have access permission», в проде — чужие
-- ассеты), ДОЛГО ретраит каждую ссылку и забивает канал загрузки контента. Пока он
-- занят островом, меши рабочих фермы и иконки, грузящиеся в этот момент, не успевают
-- прогрузиться и висят НЕВИДИМЫМИ. Острова далеко и приближаются минутами — движок
-- сам подтянет их текстуры по мере входа в render distance, прелоад тут только вредит.

--===================== ЭШЕЛОН 3: всё хранилище, по ссылкам =====================
--[[ ⚠️ ОСТРОВА, ПЕРСОНАЖИ И ВСЕ ПОСТРОЙКИ — ФОНОМ, НО НЕ МОДЕЛЯМИ, А ССЫЛКАМИ.
     Владелец (2026-11-24): первый остров вместе с актёрами катсцены грузился с
     нуля прямо в катсцене, поставленная лежанка вставала без текстуры — и так
     со всем, что появляется впервые. Модели лежат в ReplicatedStorage, клиенту
     они видны, но никто их заранее не качал.
     Острова отсюда когда-то убрали (см. выше): PreloadAsync на МОДЕЛЬ тянет и
     звуки, недоступные звуки движок ретраит долго и забивает канал. Поэтому
     здесь в очередь идут только СТРОКИ — MeshId, TextureID, текстуры декалей,
     одежды и тел, плюс сами SurfaceAppearance (их карты скрипт не читает).
     Звуков в очереди нет вообще. Одинаковые ссылки отсеиваются: у сотни
     пиратов один и тот же костюм.
     Порядок по тому, что понадобится раньше:
       1) стартовый остров с актёрами катсцены и всё, что игрок ставит и держит
          в руках (постройки плота, лежанка, инструменты);
       2) остальное: аванпост, персонажи, прочие острова.

     ⚠️ КАНАЛ ИГРОКА НЕ ВЫЖИМАЕМ (владелец: «постепенно, в среднем 10 Мбит/с»).
     Размер ассета заранее не узнать, поэтому меряем ВРЕМЯ: качаем маленькую
     пачку, засекаем, сколько она шла, и потом молчим пропорционально. Доля
     занятости канала = SWEEP_DUTY: при 0.5 пачка шла секунду — секунду ждём,
     при 0.25 — три. На 10 Мбит/с это в среднем ~5 и ~2.5 Мбит/с, игре и голосу
     остаётся запас; на быстром канале всё просто приходит раньше, на медленном —
     позже, но канал занят той же долей. Не меньше SWEEP_MIN_PAUSE между пачками:
     мгновенные пачки (всё уже в кэше) не должны крутиться без передышки. ]]
local SWEEP_BATCH = 20
local SWEEP_DUTY_FIRST, SWEEP_DUTY_REST = 0.5, 0.25
local SWEEP_MIN_PAUSE = 0.15
-- то, что игрок ставит и держит в руках, — в первую очередь, вместе со стартовым островом
local PLACEABLE_FOLDERS = { Buildings_Raft = true, RaftBuildings_Upgrades = true,
	Containers_Player = true, Equipment = true, Tools = true, Bed = true, Food = true,
	Fruits = true, Coins = true,
	-- грядка: политая земля — это подмена меша на PlanterBases/Watered, ростки
	-- и урожай — Crops; без них полив показывал серую землю, пока не скачается
	-- (владелец, 2026-11-24)
	PlanterBases = true, Crops = true, Garden = true, Garden_watered = true }
local PLACEABLE_MODELS = { WorkBench = true, FireCamp = true, Furnace = true, Sawmill = true,
	House_home = true, raft_wall = true, Cannon = true, MagmaCannon = true,
	Big_Magma_Cannon = true, Pulemet_lvl_1 = true, Pulemet_lvl_2 = true, Net_Part = true,
	Item_WaterBottle = true, Cup_full = true, Cup_full_salty = true, Cup_old = true,
	IslandHall = true, canister = true, plastic_canister = true }
local function isPlaceable(inst)
	return inst:IsA("Tool") or PLACEABLE_FOLDERS[inst.Name] or PLACEABLE_MODELS[inst.Name]
		or inst.Name:find("^Raft_") ~= nil
end
-- тестовое и старьё не качаем: в игре оно не появляется
local SWEEP_SKIP = { Tests = true, Tests2 = true, ["Tests3!"] = true, Later = true,
	Optimized = true, Animations = true, ["R15 Roblox Animations"] = true }
local START_ISLAND = { StartIsle_SCENE = true, StartIsle = true, StartCoveCharacterAssets = true }
local NEXT_STORY = { OutpostIsle_SCENE = true, OutpostIsle = true }

local function isIsland(inst)
	local n = inst.Name
	if n:find("^IslandHall") then return false end   -- здание плота, а не остров
	return n:find("_SCENE$") ~= nil or n:find("^Island_%d") ~= nil or n:find("Island") ~= nil
		or n:find("_Transfer$") ~= nil or n:find("Isle") ~= nil
end

local function sweepSkip(inst)
	return SWEEP_SKIP[inst.Name] or inst.Name:find("_old$") ~= nil
end

local sweepSeen = {}
local function collectRefs(root, out)
	local function add(id)
		if type(id) == "string" and id ~= "" and not id:find("^rbxasset://") and not sweepSeen[id] then
			sweepSeen[id] = true
			out[#out + 1] = id
		end
	end
	local function addNum(n)
		if type(n) == "number" and n > 0 then add("rbxassetid://" .. n) end
	end
	local list = root:GetDescendants()
	list[#list + 1] = root
	for _, d in ipairs(list) do
		if d:IsA("MeshPart") then add(d.MeshId); add(d.TextureID)
		elseif d:IsA("SpecialMesh") then add(d.MeshId); add(d.TextureId)
		elseif d:IsA("Decal") then add(d.Texture)   -- Texture наследует Decal
		elseif d:IsA("Shirt") then add(d.ShirtTemplate)
		elseif d:IsA("Pants") then add(d.PantsTemplate)
		elseif d:IsA("ShirtGraphic") then add(d.Graphic)
		elseif d:IsA("CharacterMesh") then addNum(d.MeshId); addNum(d.BaseTextureId); addNum(d.OverlayTextureId)
		elseif d:IsA("SurfaceAppearance") and not sweepSeen[d] then
			sweepSeen[d] = true
			out[#out + 1] = d
		end
	end
end

local function sweepReplicatedStorage()
	-- скрипт из ReplicatedFirst: хранилище может быть ещё не долетевшим
	if not game:IsLoaded() then game.Loaded:Wait() end
	local start, placeables, nextStory, rest, islands = {}, {}, {}, {}, {}
	for _, child in ipairs(ReplicatedStorage:GetChildren()) do
		if not sweepSkip(child) then
			if START_ISLAND[child.Name] then
				start[#start + 1] = child
			elseif NEXT_STORY[child.Name] then
				nextStory[#nextStory + 1] = child
			elseif isPlaceable(child) then
				placeables[#placeables + 1] = child
			elseif isIsland(child) then
				islands[#islands + 1] = child
			else
				rest[#rest + 1] = child
			end
		end
	end
	local function run(label, roots, duty)
		local refs = {}
		for _, r in ipairs(roots) do pcall(collectRefs, r, refs) end
		local t0, busy = os.clock(), 0
		for i = 1, #refs, SWEEP_BATCH do
			local batch = table.move(refs, i, math.min(i + SWEEP_BATCH - 1, #refs), 1, {})
			local b0 = os.clock()
			pcall(function() ContentProvider:PreloadAsync(batch) end)
			local took = os.clock() - b0
			busy += took
			-- канал занят долей duty: шла пачка took секунд — молчим took*(1/duty − 1)
			task.wait(math.max(SWEEP_MIN_PAUSE, took * (1 / duty - 1)))
		end
		print(("[AssetPreload] %s: %d ссылок за %.1f с (качалось %.1f с, доля канала %d%%)")
			:format(label, #refs, os.clock() - t0, busy, math.floor(duty * 100)))
	end
	run("стартовый остров и актёры", start, SWEEP_DUTY_FIRST)
	run("постройки и инструменты", placeables, SWEEP_DUTY_FIRST)
	run("аванпост", nextStory, SWEEP_DUTY_REST)
	run("персонажи и прочее", rest, SWEEP_DUTY_REST)
	run("остальные острова", islands, SWEEP_DUTY_REST)
	ReplicatedFirst:SetAttribute("SweepDone", true)
end

task.spawn(function()
	-- ждём, пока игрок реально войдёт в мир: во время загрузки канал занят
	-- первым эшелоном, и лезть туда с тяжёлыми островами нельзя
	local player = Players.LocalPlayer
	local deadline = os.clock() + 30
	while not (player and player.Character) and os.clock() < deadline do
		task.wait(0.5)
	end
	afterLanding()
	task.wait(1)
	-- Warm the remainder of restored builds and later construction options
	-- without keeping the first frame hostage to optional assets.
	local raft = Workspace:FindFirstChild("Raft")
	if raft then pcall(function() ContentProvider:PreloadAsync({raft}) end) end
	pcall(function()
		local find = require(ReplicatedStorage:WaitForChild("AssetFind", 5))
		local templates = {}
		for _, name in ipairs({"Raft_part","Wood_wall","beam","raft_wall","raft_wall_arch","raft_door"}) do
			local item = find.find(name)
			if item then table.insert(templates, item) end
		end
		local reinforce = require(ReplicatedStorage:WaitForChild("RaftReinforce", 5))
		for _, name in ipairs({"MESH","TEXTURE"}) do
			local id = reinforce[name]
			if type(id) == "string" and id ~= "" then table.insert(templates, id) end
		end
		ContentProvider:PreloadAsync(templates)
	end)

	local warmed = 0
	for _, job in ipairs(jobs) do
		local ok, items = pcall(job.get)
		if ok and type(items) == "table" and #items > 0 then
			pcall(function() ContentProvider:PreloadAsync(items) end)
			warmed += #items
			if job.draw then
				local okD, models = pcall(job.draw)
				local drawn = (okD and type(models) == "table") and drawHidden(models) or 0
				print(("[AssetPreload] %s: скачано частей %d, нарисовано скрыто %d")
					:format(job.label, #items, drawn))
			end
		end
		task.wait(BG_PAUSE) -- пауза между пакетами — против просадок кадров
	end
	print(("[AssetPreload] фоновая прогрузка завершена, пакетов: %d, элементов: %d")
		:format(#jobs, warmed))

	sweepReplicatedStorage()
end)
