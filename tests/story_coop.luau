-- Серверные обработчики с общим плотом и раздельными рюкзаками.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local root = "src/ServerScriptService/"
local function source(name)
	return fs.readFile(root .. name .. ".server.lua")
end
local function section(name, first, after)
	local s = source(name)
	local i = assert(s:find(first, 1, true))
	return s:sub(i, assert(s:find(after, i + 1, true)) - 1)
end
local function noop() end
local function child(t, k) return t[k] end
local function signal()
	return { Connect = function(self, f) self.fire = f end }
end
local function obj(class, name)
	return {
		Name = name, children = {}, IsA = function(_, k) return class == k end,
		GetAttribute = child, SetAttribute = function(t, k, v) t[k] = v end,
		WaitForChild = child, FindFirstChild = child, FindFirstChildOfClass = child,
		GetChildren = function(self) return self.children end,
		Destroy = function(self) self.Parent = nil end,
	}
end
local function player(id)
	local p = obj("Player", "P" .. id)
	p.UserId, p.Parent, p.RaftSaveApplied = id, true, true
	p.Character, p.Backpack = obj("Model"), obj("Backpack")
	p.Character.Humanoid = { Health = 100 }
	return p
end
local a, b = player(1), player(2)
local players = { PlayerAdded = signal(), PlayerRemoving = signal(), list = { a, b } }
function players:GetPlayers() return self.list end
local world, rs = obj("Workspace"), obj("ReplicatedStorage")
world.Raft = obj("Model", "Raft")
local g = {}
local env = { _G = g, workspace = world, Workspace = world, Players = players, print = noop,
	game = { GetService = child, Players = players, ReplicatedStorage = rs },
	require = function(m) return assert(m) end, Instance = { new = obj }, Vector3 = { one = {} },
}

-- Миграция только для владельца и только при отсутствии флага.
env.sessions = { [a] = {}, [b] = {} }
env.restoreTools, env.restoreInventory = function() return true end, function() return true end
env.restoreExtras = function(_, extra, owner)
	if owner and extra and extra.wsFlags then world.PlanOutpostCleared = extra.wsFlags.PlanOutpostCleared end
end
local restore, done = luau.load(section("RaftSaveSystem", "local function restoreItems", "local function restoreGuest")
	.. section("OutpostIsleStory", "local function storyDone", "local function adoptSavedIsland")
	.. "return restoreItems, storyDone", { environment = env })()
local reads = 0
g.GetQuestState = function(p)
	reads += 1
	return { permanentlyCompleted = { outpost_burn = p == b or a.completed } }
end
restore(b, env.sessions[b], {}, false)
assert(not done() and reads == 0)
restore(a, env.sessions[a], {}, true)
assert(not done() and reads == 1)
a.completed = true
restore(a, env.sessions[a], {extra = {wsFlags = {PlanOutpostCleared = false}}}, true)
assert(not done() and reads == 1)
restore(a, env.sessions[a], {}, true)
assert(done() and reads == 2)
world.PlanOutpostCleared = true
a.completed = false
assert(done() and reads == 2)

local clock, loops = 0, {}
env.os = { clock = function() return clock end }
env.task = {
	delay = noop,
	wait = function(time)
		loops[time] = coroutine.running()
		return coroutine.yield()
	end,
	spawn = function(fn, ...) coroutine.wrap(fn)(...) end,
}
local function tick(now, seconds)
	clock = now
	local ok, err = coroutine.resume(loops[seconds or 10])
	assert(ok, err)
end
env.script = { Parent = { WaitForChild = child, QuestPlan = require("../src/ServerScriptService/Quests/QuestPlan") } }
rs.HammerTabs = require("../src/ReplicatedStorage/HammerTabs")
rs.EarlyStart = require("../src/ReplicatedStorage/EarlyStart")
rs.SurvivorDefs = { CATALOG = { fisherman = {} } }
rs.AssetFind = {}
rs.DialogueDefs = require("../src/ReplicatedStorage/DialogueDefs")
local key = "FishingSpotNeedsResident"
local results = {}
rs.DialogueEvent = { OnServerEvent = signal(), FireClient = function(_, p, action, k, line, success)
	if action == "start" and k == key then p.offered = true end
	if action == "claimResult" then
		assert(k == key and line == 3)
		table.insert(results, success)
	end
end }
luau.load(source("DialogueService"), { environment = env })()
luau.load(source("Quests/MerchantStory"), { environment = env })()
g.SurvivorCrewExport = function(p) return p.crew end
g.GrantSurvivor = function(p, def)
	assert(not p.crew and def == "fisherman")
	if p.full then return false, "нет места" end
	p.crew = { daily = { fisherman = true } }
	return true
end
local function click(p)
	rs.DialogueEvent.OnServerEvent.fire(p, "claim", key, 3, 1)
end
g.MerchantStoryRestore({ stage = "fisher_wait" })
tick(30, 30)
assert(a.offered and b.offered)
click(a)
env.task.spawn(g.MerchantStoryEvent, "assigned:Fisher", a)
assert(g.MerchantStoryExport().stage == "farm")
b.full = true
click(b)
assert(results[1] and results[2] == false and not b.crew)
b.full = false
click(b)
click(b)
assert(results[3] and results[4] and b.crew and b.TeamUnlocked)
assert(g.MerchantStoryExport().stage == "farm")
local returning, newcomer = player(3), player(4)
returning.crew = { daily = { fisherman = true } }
players.list = { returning, newcomer }
g.MerchantStoryRestore({ stage = "done" })
tick(60, 30)
assert(not returning.offered and newcomer.offered)
click(newcomer)
assert(newcomer.crew and g.MerchantStoryExport().stage == "done")

-- Клиент не закрывает реплику по клику, чужому подтверждению или отказу.
local ui = fs.readFile("src/StarterPlayerScripts/DialogueUI.client.lua")
local function part(first, after)
	local i = assert(ui:find(first, 1, true))
	return ui:sub(i, assert(ui:find(after, i + 1, true)) - 1)
end
local responses, claimed, closed, button = signal(), {}, 0, {}
local show = luau.load("local claimPending\n"
	.. part("local function showOptions", "local function finishLine")
	.. part("remote.OnClientEvent:Connect", "-- с клиента:")
	.. "return showOptions", { environment = {
		currentKey = key, lineIndex = 3, current = rs.DialogueDefs.dialogues[key],
		claimedKeys = claimed, dialogueQueue = { key }, clearOptions = noop,
		advance = function() closed += 1 end,
		claimPill = { Show = function(_, fn) button.click = fn end },
		remote = { OnClientEvent = responses, FireServer = noop },
	} })()
show(rs.DialogueDefs.dialogues[key].lines[3].options)
button.click()
button.click = nil
responses.fire("claimResult", key, 2, true)
assert(not claimed[key] and closed == 0 and not button.click)
responses.fire("claimResult", key, 3, false)
assert(not claimed[key] and closed == 0)
button.click()
responses.fire("claimResult", key, 3, true)
responses.fire("claimResult", key, 3, true)
assert(claimed[key] and closed == 1)

-- Один участок уже стоит. Второй в рюкзаке, дом в руках, таверна у вышедшего гостя.
local function tool(p, name, equipped)
	local t = obj("Tool", name)
	t.Parent = equipped and p.Character or p.Backpack
	table.insert(t.Parent.children, t)
	return t
end
players.list = { a }
local models = world.Raft.children
table.insert(models, obj("Model", "Raft_farm_block"))
tool(a, "Raft_farm_block")
tool(a, "Raft_farmer_hut", true)
local old = tool(b, "IslandHall", true)
local issued = {}
g.GiveToolOrDrop = function(p, t)
	assert(t.MerchantPurchase and p == a)
	t.Parent = p.Backpack
	table.insert(p.Backpack.children, t)
	table.insert(issued, t)
end
g.HasFreeToolSlot = function(p) return not p.full end
local tracked = {}
g.TrackQuest = function(p, id) tracked[id] = p end
g.MerchantStoryRestore({ stage = "tavern_build" })
assert(tracked.story_farm_build == a and tracked.story_tavern_build == a)
tick(70)
tick(129)
assert(#issued == 0)
a.full = true
tick(130)
assert(#issued == 0)
a.full = false
tick(140)
tick(220)
assert(#issued == 1 and issued[1].Name == "IslandHall")
players.list = { a, b }
issued[1].Parent = a.Character
assert(g.MerchantCanPlace(a, issued[1], world.Raft))
table.insert(models, obj("Model", "IslandHall"))
assert(not g.MerchantCanPlace(b, old, world.Raft) and old.Parent == nil)
env.task.spawn(g.MerchantStoryEvent, "built:IslandHall", a)
table.remove(models)
assert(not g.MerchantCanPlace(b, tool(b, "IslandHall", true), world.Raft))
local block = tool(a, "Raft_farm_block", true)
assert(g.MerchantCanPlace(a, block, world.Raft))
g.MerchantStoryEvent("built:FarmBlock", a)
assert(not g.MerchantCanPlace(b, tool(b, "Raft_farm_block", true), world.Raft))
assert(g.MerchantStoryExport().blocksBuilt == 2)
print("PASS: флаг владельца, личные жители, отказ и повтор, возврат покупок и лимит установки")
