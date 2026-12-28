-- Run with Lune from the repository root. No live player or DataStore needed.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local base = "src/ServerScriptService/Quests/"
local archive = "src/ServerStorage/MechanicArchive/"
local archived = luau.load(fs.readFile(archive .. "Quests.lua"))()
local globals = {}
luau.load(fs.readFile(base .. "QuestCatalog.server.lua"), {environment = {_G = globals}})()
local catalog = globals.QuestCatalog
for _, id in {"onboarding_diver", "outpost_flamer"} do
	assert(archived[id] and not catalog.get(id), id)
end
local live = luau.load(fs.readFile("src/ReplicatedStorage/DialogueDefs.lua"))().dialogues
for name in luau.load(fs.readFile(archive .. "Dialogues.lua"))() do
	assert(not live[name], name)
end
assert(live.OutpostRebelTalk and live.OutpostVirusThought)

-- Exercise the production load, credit and claim paths with a pre-archive save.
local source = fs.readFile(base .. "QuestState.server.lua")
local function section(first, last)
	local start = assert(source:find(first, 1, true), first)
	return source:sub(start, assert(source:find(last, start + 1, true), last) - 1)
end
local player = {Name = "QuestRegression", UserId = 1, GetAttribute = function(p, key) return p[key] end}
local old = {
	active = {onboarding_diver = {tracked = true}, outpost_flamer = {tracked = true},
		outpost_clear = {progress = {1}}},
	pendingRewards = {onboarding_diver = true, outpost_flamer = true},
}
local inventory = {}
globals.GetInventoryCapacity = function() return 30 end
globals.AddResourceToInventory = function(_, name, count)
	inventory[name] = (inventory[name] or 0) + count
	return count, 0
end
local function noop() end
local loadState, credit, claim = luau.load(table.concat({
	section("local function freshState", "local function resetOnboarding"),
	section("local function isIssued", "local loading = {}"),
	section("local loading = {}", "local function saveState"),
	section("local function alreadyDone", "local sharedEventCache"),
	section("local function grantPendingReward", "function fireSnapshot"),
	"return loadState, creditPlayer, grantPendingReward",
}, "\n"), {environment = {
	_G = globals, archivedQuests = archived, states = {}, store = {GetAsync = function() return old end,
		UpdateAsync = function(_, _, fn) return fn(old) end},
	QuestRun = require("../src/ServerScriptService/Quests/QuestRun"),
	Rewards = require("../src/ServerScriptService/Quests/QuestRewards"),
	event = {FireClient = noop}, fixReward = noop,
	markDirty = noop, saveState = noop, schedulePush = noop,
	announceNext = function(_, def, key)
		assert(def.id == "outpost_burn" and key == "OutpostVirusThought")
	end,
}})()
local state = loadState(player, {}, "old")
assert(not state.active.onboarding_diver and not state.active.outpost_flamer)
for id in archived do assert(not claim(player, id) and state.pendingRewards[id]) end
player.RaftSaveApplied = true
for id in archived do
	assert(claim(player, id))
	assert(not claim(player, id))
end
assert(inventory.Stone == 8 and inventory.Plastic == 8 and #state.historyLog == 2)
state.unlocked.outpost_clear = true
credit(player, "killed:OutpostPirate", 1)
assert(state.unlocked.outpost_burn and state.active.outpost_burn.tracked)
credit(player, "burned:VirusCrop", catalog.get("outpost_burn").objectives[1].goal)
assert(state.permanentlyCompleted.outpost_burn)
print("PASS: mechanic archive, legacy rewards, outpost chain")
