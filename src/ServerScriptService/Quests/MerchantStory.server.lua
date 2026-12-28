--[[
	СЮЖЕТ ТОРГОВЦА — как игра постепенно открывает жителей и постройки.

	  День 3, ~70% дня: приплывает торговец. Речь «вижу тебя впервые» → лавка с
	    одним товаром — ПОДАРОК, рыбацкое место (одно на плот).
	    → квест «Подарок торговца»: поставь рыбацкое место.
	  Место встало → каждому игроку на плоту случайный житель (пока только Роза),
	    попап «Новый персонаж!», мысль «мой первый житель», у всех открывается
	    «Команда» → квест «Первый житель»: назначь его рыбаком (подсказки —
	    TeamQuestHint.client).
	  Рыбак назначен → торговец уплывает, мысль «наш первый житель рыбачит».
	  Следующий день, ~70%: торговец с ФЕРМОЙ (2 участка + домик, только ресурсы).
	    Не купили — приплывает с фермой каждый день, пока не купят.
	    Купили → квест «Своя ферма»; места мало — мысль «расширь плот».
	    Домик встал → мысль «работать некому… где взять рабочего?».
	  День после покупки фермы, ~70%: торговец с ТАВЕРНОЙ. Не купили — каждый день.
	    Купили → квест «Таверна». Встала → мысль про жителей; сюжет закончен.

	Визитами правит этот файл (MerchantShop: _G.MerchantStoryActive отключает
	старое расписание, _G.MerchantStoryOffers даёт ассортимент визита,
	_G.MerchantStoryOnBuy сообщает о покупке). События построек приходят через
	_G.MerchantStoryEvent(name, player) из FishingSpotPlace / FarmBlockPlace /
	SurvivorService. Речь торговца перед лавкой — Workspace.MerchantTalk
	(MerchantYachtClient). Этап хранится в СЕЙВЕ ПЛОТА (RaftSaveSystem: extras.
	merchantStory), как номер дня: новая игра — сюжет с начала, продолжение
	забега — с того же этапа.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local D = require(ReplicatedStorage:WaitForChild("SurvivorDefs"))
local HammerTabs = require(ReplicatedStorage:WaitForChild("HammerTabs"))
local Plan = require(script.Parent:WaitForChild("QuestPlan"))
--[[ НОВОЕ НАЧАЛО (EarlyStart): торговец не приплывает. Рыбацкое место приносит
     освобождённый с острова, а ферма и таверна продаются на табличке у пресса. ]]
local Early = require(ReplicatedStorage:WaitForChild("EarlyStart"))
local LOG = "[Сюжет торговца]"

local FIRST_DAY = 3          -- первый визит
local VISIT_AT = 0.70        -- доля светлого дня (6:00…18:00) — вечер
local STAY_GIFT = 900        -- подарок: торговец ждёт, пока рыбак не начнёт работать
local STAY_SALE = 300        -- ферма / таверна

_G.MerchantStoryActive = true


-- этапы: intro → fishing → fisher → farm → tavern → done (+ флаги построек)
local st = { stage = "intro", nextDay = FIRST_DAY, blocksBuilt = 0, farmBuilt = false, tavernBuilt = false }
local loaded = false

-- сохраняет сейв плота (RaftSaveSystem берёт _G.MerchantStoryExport при автосейве)
local function save() end

local function day()
	local v = ReplicatedStorage:FindFirstChild("DayCount")
	return v and v.Value or 1
end

local function everyone(fn)
	for _, p in ipairs(Players:GetPlayers()) do task.spawn(fn, p) end
end
local function thought(key)
	everyone(function(p) if typeof(_G.StartDialogue) == "function" then _G.StartDialogue(p, key) end end)
end
local function quest(id, title)
	everyone(function(p)
		if typeof(_G.TrackQuest) == "function" then
			local ok, res = pcall(_G.TrackQuest, p, id)
			if not (ok and res) then warn(("%s квест %s не встал на трекер у %s: %s"):format(LOG, id, p.Name, tostring(res))) end
		end
		if typeof(_G.NotifyPlayer) == "function" then
			_G.NotifyPlayer(p, { type = "info", icon = "📜", title = "Новый квест: " .. title, body = "Открой список заданий" })
		end
	end)
end

local function beginAssignment()
	if st.stage ~= "fisher_wait" then return end
	st.stage = "fisher"; save()
	quest("story_assign_fisher", "Первый житель")
end

local function received(player, def)
	-- daily сохраняется в личной команде даже после увольнения.
	local crew = _G.SurvivorCrewExport and _G.SurvivorCrewExport(player)
	return (crew and crew.daily and crew.daily[def]) or (_G.SurvivorOwned and _G.SurvivorOwned(player, def))
end

-- пустой тул «поставь на плот» (как выдача из настроек)
local function giveTool(player, name)
	local tool = Instance.new("Tool")
	tool.Name = name
	tool.CanBeDropped = false
	tool:SetAttribute("MerchantPurchase", true)
	tool:SetAttribute("PreviewModel", name)
	local handle = Instance.new("Part")
	handle.Name = "Handle"; handle.Size = Vector3.one; handle.Transparency = 1
	handle.CanCollide = false; handle.Massless = true; handle.Parent = tool
	if typeof(_G.GiveToolOrDrop) == "function" then _G.GiveToolOrDrop(player, tool)
	else tool.Parent = player:FindFirstChildOfClass("Backpack") end
	return true
end

-- ═══ товар визита (MerchantShop.pickOffers) ═══
local visitNo = 0
local OFFERS = {
	fishing = {
		key = "MerchantFishingGift",
		offer = { id = "story_fishing", name = "Рыбацкое место", desc = "Подарок торговца. Рыбак ловит рыбу и продаёт улов",
			rarity = "rare", category = "rare", price = 0, stock = 1, model = "Raft_fishing_spot", showcase = true,
			slots = 1,   -- нет места — подарок остаётся у торговца (MerchantShop.lacksSlots)
			isGift = true,   -- окно торговца: большая карточка «Подарок торговца» (GiftCard)
			give = function(p) return giveTool(p, "Raft_fishing_spot") end,
			canBuy = function() return st.stage == "intro", "Подарок уже забрали" end },
	},
	farm = {
		key = "MerchantFarmOffer",
		offer = { id = "story_farm", name = "Ферма", desc = "Два участка земли и домик фермера",
			rarity = "epic", category = "rare", price = 0, stock = 1, model = "Raft_farmer_hut", showcase = true,
			slots = 3,   -- два участка и домик
			costs = { { "Compost", 24 }, { "Log", 48 }, { "Leaves", 12 } },
			give = function(p)
				return giveTool(p, "Raft_farm_block") and giveTool(p, "Raft_farm_block") and giveTool(p, "Raft_farmer_hut")
			end,
			canBuy = function() return st.stage == "farm", "Ферму уже купили" end },
	},
	tavern = {
		key = "MerchantTavernOffer",
		offer = { id = "story_tavern", name = "Таверна", desc = "Мастера у алтаря собирают новых жителей",
			rarity = "legendary", category = "rare", price = 0, stock = 1, model = "IslandHall", showcase = true,
			slots = 1,
			give = function(p) return giveTool(p, "IslandHall") end,
			canBuy = function() return st.stage == "tavern", "Таверну уже купили" end },
	},
}
local function visitKind()
	if st.stage == "intro" or st.stage == "fishing" or st.stage == "fisher_wait" or st.stage == "fisher" then return "fishing" end
	if st.stage == "farm" then return "farm" end
	if st.stage == "tavern" then return "tavern" end
	return nil
end
local visitOffered = nil   -- с чем торговец приплыл В ЭТОТ визит ("fishing"/"farm"/"tavern")
_G.MerchantStoryOffers = function()
	local kind = visitKind()
	local o = kind and OFFERS[kind]
	visitOffered = o and kind or nil
	visitNo += 1
	workspace:SetAttribute("MerchantTalk", o and o.key or nil)
	workspace:SetAttribute("MerchantTalkVisit", visitNo)
	return o and { o.offer } or {}
end

-- ═══ свободное место под ферму: 2 участка + домик = 12 клеток пола ═══
local function freeTiles()
	local raft = workspace:FindFirstChild("Raft")
	if not (raft and raft.PrimaryPart) then return 0 end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { raft.PrimaryPart }
	local n = 0
	for _, child in ipairs(raft:GetChildren()) do
		if child.Name == "Raft_part" or child:GetAttribute("BuildType") == "raft" then
			local cf, size = child:GetBoundingBox()
			local box = CFrame.new(cf.Position + Vector3.new(0, size.Y * 0.5 + 2, 0))
			local busy = false
			for _, part in ipairs(workspace:GetPartBoundsInBox(box, Vector3.new(6, 3, 6), params)) do
				local top = part
				while top and top.Parent ~= raft do top = top.Parent end
				if top and top ~= child and top.Name ~= "Raft_part" and top:GetAttribute("BuildType") ~= "raft"
					and not top:FindFirstChildWhichIsA("Humanoid", true) then
					busy = true
					break
				end
			end
			if not busy then n += 1 end
		end
	end
	return n
end

-- ═══ покупки ═══
_G.MerchantStoryOnBuy = function(player, offer)
	if offer.id == "story_fishing" and st.stage == "intro" then
		st.stage = "fishing"; save()
		print(LOG .. " подарок забрал " .. player.Name)
		workspace:SetAttribute(HammerTabs.BUILDINGS, true)
		quest("story_fishing_place", "Подарок торговца")
	elseif offer.id == "story_farm" and st.stage == "farm" then
		st.stage = "tavern"; st.nextDay = day() + 1; save()
		print(LOG .. " ферму купил " .. player.Name .. ", таверна — на день " .. st.nextDay)
		quest("story_farm_build", "Своя ферма")
		task.wait(1)
		local free = freeTiles()
		if free < 12 then
			thought("RaftTooSmallThought")
			everyone(function(p)
				if typeof(_G.NotifyPlayer) == "function" then
					_G.NotifyPlayer(p, { type = "warn", icon = "warn", title = "Мало места для фермы",
						body = ("Свободных клеток %d из 12 — расширь плот молотком"):format(free) })
				end
			end)
			task.wait(10)
		else
			thought("FarmBoughtThought")
		end
		task.wait(8)
		if typeof(_G.MerchantDepart) == "function" then _G.MerchantDepart() end
	elseif offer.id == "story_tavern" and st.stage == "tavern" then
		st.stage = "tavern_build"; save()
		print(LOG .. " таверну купил " .. player.Name)
		quest("story_tavern_build", "Таверна")
		task.wait(8)
		if typeof(_G.MerchantDepart) == "function" then _G.MerchantDepart() end
	end
end

-- У гостя в старом сейве может остаться экземпляр уже возвращённой покупки.
local GIFT_TOOL = "Raft_fishing_spot"
local GIFT_LOST_AFTER = 60
_G.MerchantCanPlace = function(player, tool, raft)
	-- У старых покупок метки нет. Обычная выдача явно ставит false.
	if tool:GetAttribute("MerchantPurchase") == false then return true end
	if not player:GetAttribute("RaftSaveApplied") or tool.Parent ~= player.Character then return false end
	local left = Plan.remaining(st, Plan.buildings(raft))
	if (left[tool.Name] or 0) > 0 then return true end
	if left[tool.Name] == 0 or (tool.Name == GIFT_TOOL and st.stage ~= "intro") then
		tool:Destroy()
		if _G.SendInventory then _G.SendInventory(player) end
	end
	return false
end

local function missingTools(raft)
	local left = Plan.remaining(st, Plan.buildings(raft))
	for _, p in ipairs(Players:GetPlayers()) do
		for _, where in pairs({ p.Character, p:FindFirstChildOfClass("Backpack") }) do
			for _, tool in ipairs(where:GetChildren()) do
				if left[tool.Name] and tool:IsA("Tool") and tool:GetAttribute("MerchantPurchase") ~= false then
					left[tool.Name] -= 1
				end
			end
		end
	end
	return left
end
task.spawn(function()
	local missingSince = {}
	while true do
		task.wait(10)
		if st.stage == "done" and st.farmBuilt and st.blocksBuilt >= 2 then continue end
		local raft = workspace:FindFirstChild("Raft")
		if not loaded or not raft or not next(Plan.purchases(st.stage)) then continue end
		local missing = missingTools(raft)
		for _, item in ipairs(HammerTabs.buildings) do
			local name = item.id
			if (missing[name] or 0) <= 0 then missingSince[name] = nil; continue end
			missingSince[name] = missingSince[name] or os.clock()
			if os.clock() - missingSince[name] < GIFT_LOST_AFTER then continue end
			for _, p in ipairs(Players:GetPlayers()) do
				local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 and p:GetAttribute("RaftSaveApplied") and _G.HasFreeToolSlot and _G.HasFreeToolSlot(p) then
					giveTool(p, name)
					if _G.SendInventory then pcall(_G.SendInventory, p) end
					if _G.NotifyPlayer then
						_G.NotifyPlayer(p, { type = "info", title = "Торговец вернул покупку", body = item.name })
					end
					break
				end
			end
		end
	end
end)

-- первый житель всегда Рыбак — «друг торговца» (SurvivorDefs.fisherman)
local function pickResident()
	return D.CATALOG.fisherman and "fisherman" or "rose"
end

-- ═══ «Забрать награду» в диалоге торговца: житель-рыбак ═══
local residentClaimed = {}   -- [UserId] = true: забрал жителя-рыбака (за сервер)

--[[ ⚠️ СЦЕНА «НУЖЕН ЖИТЕЛЬ» — ЧЕРЕЗ ОДНУ ДВЕРЬ. Её запускают четыре места
     (установка станции, вход игрока, загрузка сейва, повтор раз в 30 с), и два
     запуска могли прийти с разницей в пару секунд: игрок быстро прокликал первый,
     забрал жителя — и тут же получал ту же речь заново. Теперь: забрал — больше
     никогда; показывали меньше 25 с назад — не повторяем. ]]
local needsShownAt = {}   -- [UserId] = os.clock() последнего показа
local function showNeedsResident(p)
	-- Этап общий, но жителя получает каждый. Первый забравший может выйти.
	if st.stage == "intro" or st.stage == "fishing" or not p:GetAttribute("RaftSaveApplied") then return end
	if residentClaimed[p.UserId] then return end
	if received(p, pickResident()) then
		residentClaimed[p.UserId] = true
		beginAssignment()
		return
	end
	if needsShownAt[p.UserId] and os.clock() - needsShownAt[p.UserId] < 25 then return end
	if typeof(_G.StartDialogue) ~= "function" then return end
	needsShownAt[p.UserId] = os.clock()
	_G.StartDialogue(p, "FishingSpotNeedsResident")
end

--[[ ⚠️ СЦЕНУ «НУЖЕН ЖИТЕЛЬ» ПОВТОРЯЕМ, ПОКА ЖИТЕЛЯ НЕ ЗАБРАЛИ. Окно диалога одно, и
     катсцена острова или мысль в ту же секунду затирала её — игрок оставался без
     кнопки «Забрать награду», без жителя и без «Команды». Раз в 30 с всем, кто
     ещё не забрал, — снова. ]]
task.spawn(function()
	while true do
		task.wait(30)
		everyone(showNeedsResident)
	end
end)

_G.OnDialogueClaim = function(player, key, claim)
	if key ~= "FishingSpotNeedsResident" or claim ~= "resident" then return false, "не та награда" end
	if st.stage == "intro" or st.stage == "fishing" then
		return false, "этап сюжета " .. tostring(st.stage)
	end
	if residentClaimed[player.UserId] then return true end
	local def = pickResident()
	if typeof(_G.GrantSurvivor) ~= "function" then return false, "команда ещё не готова" end
	if not received(player, def) then
		local ok, why = _G.GrantSurvivor(player, def)
		if not ok then
			if _G.NotifyPlayer then _G.NotifyPlayer(player, { type = "warn", title = "Не удалось забрать жителя", body = why }) end
			return false, why
		end
	end
	player:SetAttribute("TeamUnlocked", true)
	residentClaimed[player.UserId] = true
	beginAssignment()
	print(LOG .. " " .. player.Name .. " забрал жителя " .. def)
	task.delay(6, function()
		if player.Parent and st.stage == "fisher" and typeof(_G.StartDialogue) == "function" then
			_G.StartDialogue(player, "FirstResidentThought")
		end
	end)
	return true   -- DialogueService: выдано, повторно не выдавать
end

-- ═══ постройки и назначения ═══

_G.MerchantStoryEvent = function(name, player)
	if name == "placed:FishingSpot" and st.stage == "fishing" then
		--[[ Станция встала ПУСТОЙ: рыбака нет. Игрок замечает пустоту, торговец
		     «вспоминает», что нужен житель, и дарит своего друга-рыбака — кнопкой
		     «Забрать награду» в самом диалоге (_G.OnDialogueClaim ниже). ]]
		st.stage = "fisher_wait"; save()
		print(LOG .. " рыбацкое место встало пустым — сцена «нужен житель»")
		task.wait(2.5)
		everyone(showNeedsResident)
	elseif name == "assigned:Fisher" and (st.stage == "fisher" or st.stage == "fisher_wait") then
		st.stage = "farm"; st.nextDay = day() + 1; save()
		print(LOG .. " рыбак назначен, ферма — на день " .. st.nextDay)
		thought("FisherWorkingThought")
		task.wait(4)
		if typeof(_G.MerchantDepart) == "function" then _G.MerchantDepart() end
	elseif name == "built:FarmBlock" and Plan.purchases(st.stage).Raft_farm_block then
		st.blocksBuilt = math.min(2, st.blocksBuilt + 1)
	elseif name == "built:FarmerHut" and not st.farmBuilt and Plan.purchases(st.stage).Raft_farmer_hut then
		st.farmBuilt = true; save()
		task.wait(3)
		if st.stage == "tavern" then thought("NoWorkerThought") end
	elseif name == "built:IslandHall" and st.stage == "tavern_build" then
		st.stage = "done"; st.tavernBuilt = true; save()
		task.wait(2)
		thought("TavernThought")
		print(LOG .. " сюжет закончен: таверна на плоту")
	end
end

-- «Команда» открыта с этапа, где выдан бесплатный житель (и дальше)
local TEAM_OPEN = { fisher = true, farm = true, tavern = true, tavern_build = true, done = true }
--[[ ⚠️ ИЛИ УЖЕ ЕСТЬ КТО-ТО В КОМАНДЕ. Капитаны теперь навсегда на аккаунте
     (PirateProgress_v1.captains) и при входе встают в команду: такой игрок
     запускает игру не первый раз — кнопка «Команда» нужна ему сразу, а не
     с третьего дня, когда торговец выдаёт рыбака. Раньше этап сюжета
     перезаписывал атрибут и закрывал кнопку при каждой загрузке. ]]
local function gateTeam(p)
	local hasCrew = typeof(_G.SurvivorCrewSize) == "function" and _G.SurvivorCrewSize(p) > 0
	p:SetAttribute("TeamUnlocked", TEAM_OPEN[st.stage] == true or hasCrew)
end

-- ═══ этап сюжета: в сейве плота ═══
-- вернуть квест / сцену того этапа, на котором забег остановился
local function resumeStage(p)
	gateTeam(p)
	local orders = Plan.purchases(st.stage)
	if orders.Raft_fishing_spot then pcall(_G.TrackQuest, p, "story_fishing_place") end
	if st.stage == "fisher" then pcall(_G.TrackQuest, p, "story_assign_fisher") end
	if orders.Raft_farm_block then pcall(_G.TrackQuest, p, "story_farm_build") end
	if orders.IslandHall then pcall(_G.TrackQuest, p, "story_tavern_build") end
end

_G.MerchantStoryExport = function() return table.clone(st) end

-- Для EarlyStart: общий этап и запись нового начала (st.early едет в сейв плота).
_G.MerchantStoryState = function() return st, loaded end
_G.MerchantStorySettled = function()
	if st.stage ~= "intro" then return end
	st.stage = "farm"; st.nextDay = day()
	workspace:SetAttribute(HammerTabs.BUILDINGS, true)
	everyone(gateTeam)
end
-- товар этапа с таблички: проверка и выдача те же, что были в лавке
_G.MerchantStoryBuy = function(player, kind, pay)
	local o = kind == visitKind() and OFFERS[kind]
	if not o then return false, "Пока недоступно" end
	if typeof(_G.GetEmptySlotCount) == "function" and _G.GetEmptySlotCount(player) < (o.offer.slots or 1) then
		return false, "Освободи место в панели инструментов"
	end
	if not pay() then return false, "Не хватает монет" end
	o.offer.give(player)
	task.spawn(_G.MerchantStoryOnBuy, player, o.offer)
	return true
end
_G.MerchantStoryRestore = function(data)
	if type(data) ~= "table" or type(data.stage) ~= "string" then return end
	for k, v in pairs(data) do st[k] = v end
	local raft = workspace:FindFirstChild("Raft")
	if raft then
		local built = Plan.buildings(raft)
		if Plan.purchases(st.stage).Raft_farm_block then
			st.blocksBuilt = math.min(2, math.max(st.blocksBuilt, built.Raft_farm_block))
			st.farmBuilt = st.farmBuilt or built.Raft_farmer_hut > 0
		end
		if st.stage == "tavern_build" and built.IslandHall > 0 then
			st.stage, st.tavernBuilt = "done", true
		end
	end
	print(("%s этап из сейва плота: «%s», следующий визит — день %d"):format(LOG, st.stage, st.nextDay))
	everyone(resumeStage)
	task.delay(15, function() everyone(showNeedsResident) end)
end

-- новая игра: сюжет с начала (сейв, если есть, подменит этап при загрузке плота)
task.spawn(function()
	while #Players:GetPlayers() == 0 do task.wait(0.5) end
	loaded = true
	everyone(gateTeam)
	print(("%s этап «%s», следующий визит — день %d"):format(LOG, st.stage, st.nextDay))
end)

-- новичок посреди сюжета: тот же квест на трекере
Players.PlayerAdded:Connect(function(p)
	while not loaded and p.Parent do task.wait(0.5) end
	if not p.Parent then return end
	gateTeam(p)
	task.wait(12)
	if not p.Parent then return end
	resumeStage(p)
	showNeedsResident(p)
end)

-- ═══ расписание визитов ═══
task.spawn(function()
	local wasPresent = false
	while true do
		task.wait(3)
		if loaded then
			local present = typeof(_G.MerchantPresent) == "function" and _G.MerchantPresent()
			-- визит закончился, а сделки не было: завтра снова (подарок — тоже)
			if wasPresent and not present then
				local offeredNow = visitOffered
				visitOffered = nil
				local kind = visitKind()
				if kind == "farm" or kind == "tavern" or st.stage == "intro" then
					st.nextDay = day() + 1; save()
					print(LOG .. " торговец уплыл без сделки — следующий визит на день " .. st.nextDay)
					--[[ на прощание: «ничего страшного, завтра приплыву с тем же» — только
					     если он В ЭТОТ РАЗ привёз ферму (таверну) и её не купили. Смотреть
					     на текущий этап нельзя: в день подарка этап уже «farm» (рыбака
					     назначили), и торговец прощался словами про нехватку ресурсов. ]]
					if offeredNow == "farm" and kind == "farm" then thought("MerchantFarmMissed")
					elseif offeredNow == "tavern" and kind == "tavern" then thought("MerchantTavernMissed") end
				end
			end
			wasPresent = present
			local t = Lighting.ClockTime
			local p = (t >= 6 and t < 18) and (t - 6) / 12 or nil
			local kind = visitKind()
			local wantVisit = (st.stage == "intro" or st.stage == "farm" or st.stage == "tavern") and kind ~= nil
			if wantVisit and not Early.ENABLED and not present and day() >= st.nextDay and p and p >= VISIT_AT then
				local ok, why = _G.MerchantArrive(kind == "fishing" and STAY_GIFT or STAY_SALE)
				print(("%s день %d: торговец с «%s» → %s"):format(LOG, day(), kind, ok and "плывёт" or ("нет: " .. tostring(why))))
				if ok then wasPresent = true else st.nextDay = day() + 1 end
			end
		end
	end
end)

-- настройки (тест): перемотать сутки к следующему визиту — день визита, 70% светлого дня
_G.MerchantStorySkipToVisit = function()
	local kind = visitKind()
	if not kind then return false, "сюжет закончен" end
	if typeof(_G.SetDayCount) ~= "function" or typeof(_G.SetDayClock) ~= "function" then return false, "нет DayNightCircle" end
	local target = math.max(day(), st.nextDay)
	_G.SetDayCount(target)
	_G.SetDayClock(380 * VISIT_AT + 1)   -- светлая часть суток — 380 с (DayNightCircle)
	local dc = ReplicatedStorage:FindFirstChild("DayCount")
	if dc then dc:SetAttribute("Skipped", true) end   -- рекорд выживания на этом сервере не пишется
	print(("%s перемотка: день %d, вечер — торговец с «%s»"):format(LOG, target, kind))
	return true, target, kind
end

-- настройки (тест): вызвать торговца по сюжету прямо сейчас
_G.MerchantStoryVisitNow = function()
	local kind = visitKind()
	if not kind then return false, "сюжет закончен" end
	return _G.MerchantForceArrive(kind == "fishing" and STAY_GIFT or STAY_SALE)
end

print(LOG .. " готово: день 3 — подарок, дальше ферма и таверна")
