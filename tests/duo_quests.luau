local fs, luau = require("@lune/fs"), require("@lune/luau")
local root = "src/ServerScriptService/"
local function slice(source, first, after)
	local i = assert(source:find(first, 1, true), first)
	local j = assert(source:find(after, i + 1, true), after)
	return source:sub(i, j - 1)
end
local globals = {}
luau.load(fs.readFile(root .. "Quests/QuestCatalog.server.lua"), { environment = { _G = globals } })()
local function player(id)
	return { Name = "P" .. id, UserId = id, Parent = true,
		SetAttribute = function(self, k, v) self[k] = v end }
end
local a, b = player(1), player(2)
local players = { GetPlayers = function() return { a, b } end }
local id = "story_assign_fisher"
local function fresh()
	return {
		active = { [id] = { progress = { 0 } }, outpost_islands = { progress = { 0 } } },
		unlocked = { outpost_islands = true }, permanentlyCompleted = {}, pendingRewards = {},
	}
end
local states, pending = { [a] = fresh(), [b] = fresh() }, {}
local stage = { stage = "fisher_wait" }
local delayed = {}
local function noop() end
local env = {
	_G = globals, Players = players, states = states, pendingFisher = pending, leaving = {},
	initialized = { [a] = true, [b] = true }, playRadio = noop,
	markDirty = noop, schedulePush = noop, openNextInChain = noop, fixReward = noop,
	CHAIN_AFTER_REWARD = {}, RESUME_AFTER = {}, RESUME_THOUGHT = {},
	st = stage, LOG = "", save = noop, day = function() return 2 end,
	pickResident = function() return "fisherman" end, residentClaimed = {},
	task = { spawn = function(fn, ...) fn(...) end, wait = noop,
		delay = function(_, fn) table.insert(delayed, fn) end },
	buildSnapshot = function() return {} end, grantPendingReward = function() return false end,
	event = { FireClient = noop },
}
local quest = fs.readFile(root .. "Quests/QuestState.server.lua")
local merchant = fs.readFile(root .. "Quests/MerchantStory.server.lua")
local snapshot = luau.load(
	slice(quest, "local function isIssued", "\nend\n") .. "\nend\n"
	.. slice(quest, "local function autoTrack", "local function openNextInChain")
	.. slice(quest, "local function creditPlayer", "-- ─── _G.OnQuestResource")
	.. slice(quest, "function fireSnapshot(player)", "local function getActiveEntry")
	.. slice(merchant, "local function everyone", "local function giveTool")
	.. slice(merchant, "_G.OnDialogueClaim = function", "local TEAM_OPEN")
	.. "\nreturn fireSnapshot", { environment = env })()
globals.MerchantStoryExport = function() return stage end
globals.GrantSurvivor = function(p, who)
	assert(who == "fisherman" and not p.given)
	p.given = true
	return true
end
local function claim(p)
	assert(globals.OnDialogueClaim(p, "FishingSpotNeedsResident", "resident"))
end
claim(a)
assert(states[a].unlocked[id] and states[b].unlocked[id])
claim(b)
claim(b)
assert(a.given and b.given)
-- Первое место занято до конца обеих сцен. Повторный сигнал не даёт второй награды.
globals.OnQuestEvent(a, "assigned:Fisher", 1)
globals.MerchantStoryEvent("assigned:Fisher", a)
assert(stage.stage == "farm")
for _, fn in delayed do fn() end
for _, p in { a, b } do
	local s = states[p]
	assert(s.permanentlyCompleted[id] and s.pendingRewards[id] and not s.active[id].tracked)
	s.pendingRewards[id] = nil
end
globals.OnQuestEvent(b, "assigned:Fisher", 1)
assert(not states[a].pendingRewards[id] and not states[b].pendingRewards[id])

-- Один остров даёт по единице обоим, даже когда оба стоят рядом.
local outpost = fs.readFile(root .. "OutpostIsleStory.server.lua")
local zero = require("@lune/roblox").Vector3.zero
for _, p in { a, b } do
	p.Character = { FindFirstChild = function() return { Position = zero } end }
end
env.credit = globals.OnQuestEvent
env.island = { GetPivot = function() return { Position = zero } end }
luau.load(slice(outpost, "local center = island:GetPivot().Position\n\tfor _, plr", "\nend\n"), { environment = env })()
assert(states[a].active.outpost_islands.progress[1] == 1 and states[b].active.outpost_islands.progress[1] == 1)

-- У второго не успел загрузиться QuestState.
stage.stage, states[a], states[b] = "fisher", fresh(), nil
globals.OnQuestEvent(a, "assigned:Fisher", 1)
assert(pending[b] and states[a].permanentlyCompleted[id])
states[b] = fresh()
snapshot(b)
assert(not pending[b] and states[b].permanentlyCompleted[id])

-- Выход посреди чтения не должен воскресить состояние ушедшего.
local store = { GetAsync = coroutine.yield, UpdateAsync = coroutine.yield }
local loaded, dirty = {}, {}
local loadState, markDirty, saveState, leaving = luau.load(
	slice(quest, "local function freshState", "-- ── ЦЕПОЧКА")
	.. slice(quest, "local loading = {}", "-- ─── Daily roll")
	.. "\nreturn loadState, markDirty, saveState, leaving", { environment = {
		states = loaded, dirty = dirty, archivedQuests = {}, store = store, task = { wait = coroutine.yield },
		QuestRun = require("../src/ServerScriptService/Quests/QuestRun"),
	} })()
local read = coroutine.create(loadState)
assert(coroutine.resume(read, b))
leaving[b] = true
assert(coroutine.resume(read, {}))
assert(not loaded[b])
local initial = coroutine.create(loadState)
assert(coroutine.resume(initial, a))
assert(coroutine.resume(initial, fresh()))
assert(loaded[a] and loaded[a].active[id])
markDirty(a)
local write = coroutine.create(saveState)
assert(coroutine.resume(write, a))
markDirty(a)
local exit = coroutine.create(saveState)
assert(coroutine.resume(exit, a))
assert(coroutine.resume(write))
assert(dirty[a])
local ok, _, key = coroutine.resume(exit)
assert(ok and key == "Player_1")
assert(coroutine.resume(exit) and not dirty[a])
print("PASS duo_quests: две личные выдачи, одно назначение, загрузка гостя, общий зачёт острова")
