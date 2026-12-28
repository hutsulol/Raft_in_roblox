-- Гонки на общем ключе валюты и отдельных ключах прогресса.
local Mock = require("./save_mock")
local function progression(db)
	local e = Mock.environment(db)
	local day = {Value = 1, Changed = Mock.signal(), GetAttribute = function() return false end}
	local rs = e.game.ReplicatedStorage
	function rs:FindFirstChild(k) if k == "DayCount" then return day end end
	function rs:WaitForChild(k) return self:FindFirstChild(k) or k end
	e.script.Parent.PirateSessions = require("../src/ServerScriptService/PirateSessions")
	e.require = function(k)
		if k == "DaysTop" or type(k) == "table" and k.Name == "DaysTop" then return { submit = function() end } end
		if k == e.script.Parent.PirateSessions then return k end
		assert(k == "WeaponUpgradeConfig")
		return { KEY_PREFIX = "player_", BALANCE_ATTR = "Pirate", DAYS_RECORD_ATTR = "DaysRecord",
			ATTR_PREFIX = "Up_", Weapons = {{id = "gun"}}, maxLevelsFor = function() return 5 end }
	end
	for _, name in {"PirateCurrency", "DaysRecord", "PirateProgression"} do
		Mock.run(e, Mock.section(name))
	end
	local p = Mock.player(1)
	p.attrs.RaftSaveApplied = true
	e.game.Players:add(p)
	return e, p, day
end

local key = "player_1"
do
	local db = Mock.store()
	db.values[key] = { pirate = 80, upgrades = {gun = 2}, daysRecord = 6 }
	local e, p, day = progression(db)
	assert(p.attrs.Pirate == 80 and p.attrs.Up_gun == 2)
	e._G.AddPirate(p, 25)
	assert(e._G.SpendPirate(p, 5))
	db.conflict[key] = { pirate = 70, upgrades = {gun = 4}, class = {selected = "test"}, daysRecord = 12 }
	e.game.close()
	assert(db.calls[key] == 2 and db.values[key].pirate == 90 and db.values[key].upgrades.gun == 4)
	e.game.close()
	assert(db.values[key].pirate == 90 and db.values[key].class.selected == "test")
	e._G.SetRunDaysBase(p, 9)
	day.Value = 3
	day.Changed:fire()
	assert(db.values[key].daysRecord == 12 and db.values[key].pirate == 90)
	e._G.AddPirate(p, 2)
	e.game.Players:remove(p) -- обработчики валюты и дней зарегистрированы раньше
	assert(db.values[key].pirate == 92, "очистка счётчиков до записи")
	assert(e._G.GetRunDays(p) == 11, "очистка дней до сохранения плота")
	local q = Mock.player(1)
	e.game.Players:add(q)
	e.game.Players:remove(q)
	assert(db.values[key].pirate == 92, "перезаход в тот же сервер вычел старую дельту")
end

do
	local db = Mock.store()
	local e, p = progression(db)
	e._G.AddPirate(p, 31)
	db.writeHook = function() e.task.wait(1) end
	e.game.Players:remove(p)
	local closed = false
	e.task.spawn(function() e.game.close() closed = true end)
	assert(not closed)
	e.task.step(2)
	assert(closed and db.values[key].pirate == 31)
end

do
	local db = Mock.store()
	db.values[key], db.fail[key] = {pirate = 77, daysRecord = 22}, true
	local e, p = progression(db)
	e.task.step(15)
	e.game.Players:remove(p)
	assert(db.values[key].pirate == 77 and db.values[key].daysRecord == 22 and db.values[key].session == nil)
end

do
	local db = Mock.store()
	local e, p, day = progression(db)
	db.writeHook = function(_, s) if s.daysRecord == 2 then e.task.wait(2) end end
	day.Value = 2
	day.Changed:fire()
	day.Value = 3
	day.Changed:fire()
	e.game.Players:remove(p)
	e.task.step(5)
	assert(db.values[key].daysRecord == 3 and db.values[key].session, "второй рекорд во время записи")
end

local function personal(name, db)
	local e = Mock.environment(db)
	e.store, e.dnaStore, e.inventoryStore = db, db, db
	e.states, e.dirty, e.archivedQuests = {}, {}, {}
	e.RESOURCE_SET, e.RESOURCE_NAMES, e.FRAGMENT_COUNT = {Log = true}, {"Log"}, 3
	local function section(a, b) return Mock.section(name, a, b) end
	local src
	if name == "Quests/QuestState" then
		e.RunService = e.game:GetService("RunService")
		e.QuestRun = require("../src/ServerScriptService/Quests/QuestRun")
		src = section("local function freshState", "-- ── ЦЕПОЧКА") ..
			section("local loading = {}", "-- ─── Daily roll")
	elseif name == "InventoryManager" then
		src = section("local inventories =", "-- ─── Helper: count") ..
			section("local function wantsSavedInventory", "-- _G API") ..
			"return loadInventory, saveInventory"
	elseif name == "Mercenarys/DnaResearch" then
		src = section("local function freshMercState", "local function getOrCreateMercState") ..
			section("local writable =", "-- ─── Capsule helpers")
	elseif name == "Mercenarys/WeaponSeenState" then
		src = section("local writable =", "seenEvent.OnServerEvent:Connect")
	else
		src = section("local function freshState", "-- ─── Lifecycle hooks")
	end
	if name ~= "InventoryManager" then src ..= "return loadState, saveState" end
	if name == "Quests/QuestState" then src ..= ", markDirty, writable" end
	local load, save, markDirty, writable = Mock.run(e, src)
	e.writable = writable
	e.markDirty = markDirty or function(p) e.dirty[p] = true end
	return e, load, save
end

local personalKey = "Player_1"
do
	local db = Mock.store()
	local e, load = personal("InventoryManager", db)
	local p = Mock.player(1, {loadSave = true})
	p.Parent = true
	local reads = 0
	db.values[personalKey] = {Log = 4}
	db.readHook = function() reads += 1 e.task.wait(1) end
	e.task.spawn(function() load(p).Log = 14 end)
	local inv
	e.task.spawn(function() inv = load(p) end)
	e.task.step(2)
	assert(reads == 1 and inv.Log == 14)
	local friend = Mock.player(2, {loadSave = true, raftOwnerId = 1})
	assert(load(friend).Log == 0 and reads == 1)
end

for _, name in {"Quests/QuestState", "InventoryManager", "Mercenarys/DnaResearch", "Mercenarys/WeaponSeenState", "OnBoarding/OnboardingState"} do
	local db = Mock.store()
	local e, load, save = personal(name, db)
	local p = Mock.player(1, {loadSave = true})
	p.Parent = true
	db.values[personalKey], db.fail[personalKey] = {Log = 25}, true
	e.task.spawn(load, p)
	e.task.step(5)
	p.attrs.RaftSaveApplied = true
	e.markDirty(p)
	save(p)
	assert(not db.writes[personalKey] and db.values[personalKey].Log == 25, name)
	db.fail[personalKey] = nil
	local q = Mock.player(1, {loadSave = true})
	q.Parent = true
	load(q)
	q.attrs.RaftSaveApplied = true
	e.markDirty(q)
	save(q)
	assert(db.writes[personalKey] == 1, name .. " не записывает после успешного чтения")
end

do -- Разовый сбой чтения квестов не выгоняет игрока из мира.
	local db = Mock.store()
	local e, load = personal("Quests/QuestState", db)
	local p, state = Mock.player(1), nil
	p.Parent = true
	db.values[personalKey], db.fail[personalKey] = {permanentlyCompleted = {old = true}}, true
	e.task.spawn(function() state = load(p) end)
	e.task.step(0.5)
	db.fail[personalKey] = nil
	e.task.step(3)
	assert(state and state.permanentlyCompleted.old and e.writable[state])
end

do
	local db = Mock.store()
	local e, load, save = personal("Quests/QuestState", db)
	local p = Mock.player(1)
	p.Parent = true
	db.values[personalKey] = {active = {logs = {progress = {"3", false}}, bad = 5}, historyLog = false,
		permanentlyCompleted = {old = true}, pendingRewards = {gift = true}}
	local state = load(p)
	assert(state.active.logs.progress[1] == 3 and state.active.logs.progress[2] == 0 and not state.active.bad)
	assert(state.permanentlyCompleted.old and state.pendingRewards.gift and #state.historyLog == 0)
	e.markDirty(p)
	db.writeHook = function() e.task.wait(1) end
	e.task.spawn(save, p)
	state.active.logs.progress[1] = 4
	e.markDirty(p)
	e.task.step(2)
	assert(e.dirty[p], "изменение во время сохранения потеряно")
	e.task.spawn(save, p)
	e.task.step(2)
	assert(db.values[personalKey].active.logs.progress[1] == 4 and not e.dirty[p])
end

do
	local db = Mock.store()
	local e, load, save = personal("Quests/QuestState", db)
	local name = "Quests/QuestState"
	e.FIRST_QUEST_ID = "onboarding_logs"
	local def = {id = e.FIRST_QUEST_ID, objectives = {{}}}
	e.waitForCatalog = function() return {get = function() return def end, getByKind = function() return {def} end} end
	local function noop() end
	e.loadState, e.rollDailiesIfNeeded, e.seedDailyActiveEntries = load, noop, noop
	e.initialized, e.SCENE_QUESTS, e.schedulePush = {}, {}, noop
	e.ReplicatedStorage = {FindFirstChild = noop}
	local init, export = Mock.run(e, Mock.section(name, "local function ensureStoryActiveEntries", "Players.PlayerRemoving:Connect")
		.. "return initPlayerQuestState, exportRunQuests")
	for _, mode in {"частично", "награда", "новая игра"} do
		local p = Mock.player(1, {loadSave = mode ~= "новая игра"})
		p.Parent = true
		db.values[personalKey] = {active = {onboarding_logs = {progress = {2}}},
			permanentlyCompleted = {onboarding_logs = mode ~= "частично"},
			pendingRewards = {onboarding_logs = mode ~= "частично"}}
		init(p, mode ~= "новая игра" and {} or nil, "slot")
		assert(e.initialized[p] and e.dirty[p])
		save(p)
		db:SetAsync("slot", {quests = export(p)})
		local s = db:GetAsync("slot").quests
		assert(not db.values[personalKey].active.onboarding_logs)
		if mode == "частично" then
			assert(s.active.onboarding_logs.progress[1] == 2 and s.unlocked.onboarding_logs)
		elseif mode == "награда" then
			assert(s.permanentlyCompleted.onboarding_logs and s.pendingRewards.onboarding_logs)
		else
			assert(s.active.onboarding_logs.progress[1] == 0 and not s.pendingRewards.onboarding_logs)
		end
	end
end

do
	local db = Mock.store()
	local e = Mock.environment(db)
	e.questStore, e.state = db, {}
	e.todayDateString = function() return "today" end
	e.storeKey = function() return personalKey end
	e.generateDailySave = function() return {} end
	e.buildFolder, e.tick = function() end, os.clock
	e.MIN_QUESTS, e.MAX_QUESTS = 2, 4
	local name = "Phone_Menu/DailyQuests"
	local load = Mock.run(e, Mock.section(name, "local function readSave", "local function onQuestResource") ..
		Mock.section(name, "local function loadForPlayer", "local function unloadForPlayer") .. "return loadForPlayer")
	local p = Mock.player(1)
	p.Parent = true
	db.values[personalKey], db.fail[personalKey] = {claimed = true}, true
	load(p)
	assert(not db.writes[personalKey] and db.values[personalKey].claimed and not e.state[p])
end
print("OK PirateProgression, DaysRecord, QuestState, Inventory, DNA, WeaponSeen, Onboarding, DailyQuests")
