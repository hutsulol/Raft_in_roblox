local fs, luau = require("@lune/fs"), require("@lune/luau")
local Tabs = require("../src/ReplicatedStorage/HammerTabs")

local function newWorld()
	local attrs = {}
	return {
		GetAttribute = function(_, k) return attrs[k] end,
		SetAttribute = function(_, k, v) attrs[k] = v end,
	}
end
local function check(save, buildings, island)
	local world = newWorld()
	Tabs.restore(world, save)
	local flags = Tabs.snapshot(world)
	assert(flags.buildings == buildings and flags.island == island)
	-- После сноса постройки и исчезновения острова флаги остаются.
	local nextWorld = newWorld()
	Tabs.restore(nextWorld, { raft = { hammerTabs = flags } })
	assert(Tabs.isOpen(nextWorld, Tabs.BUILDINGS) == buildings)
	assert(Tabs.isOpen(nextWorld, Tabs.ISLAND) == island)
end

check({}, false, false)
check({ extra = { dayCount = 3, merchantStory = { stage = "intro" } },
	world = { islands = { { seen = true, cleared = false } } } }, false, false)
check({ raft = { hammerTabs = { buildings = "true", island = 1 } } }, false, false)
check({ raft = { hammerTabs = 1 }, extra = { merchantStory = true }, world = { islands = { false } } }, false, false)
check({ raft = { placed = { { name = "Raft_part" }, { name = "Raft_fishing_spot" } } } }, true, false)
check({ raft = { objects = { { name = "Raft_fishing_spot" } } } }, true, false)
check({ world = { islands = { {}, { cleared = true } } } }, false, true)
check({ extra = { wsFlags = { PlanOutpostCleared = true } } }, false, true)
for _, stage in { "fishing", "fisher_wait", "fisher", "farm", "tavern", "tavern_build", "done" } do
	check({ extra = { merchantStory = { stage = stage } }, world = { islands = { { cleared = true } } } }, true, true)
end

local tools = {}
for _, item in Tabs.buildings do
	assert(not tools[item.id] and item.name and item.hint)
	assert(not item.id:lower():find("storage") and not item.name:find("Склад"))
	tools[item.id] = true
end
assert(tools.Raft_fishing_spot and tools.Raft_farm_block and tools.Raft_farmer_hut and tools.IslandHall)

-- Настоящие обработчики без запуска фоновых циклов Roblox.
local function section(name, first, last)
	local source = fs.readFile("src/ServerScriptService/" .. name .. ".server.lua")
	local start = assert(source:find(first, 1, true))
	return source:sub(start, assert(source:find(last, start, true)) - 1)
end
local world, globals, story = newWorld(), {}, { stage = "intro" }
local quest
local env = {
	HammerTabs = Tabs, workspace = world, Workspace = world, _G = globals,
	st = story, LOG = "", print = function() end, warn = function() end, save = function() end,
	quest = function(id) quest = id end,
}
luau.load(section("Quests/MerchantStory", "_G.MerchantStoryOnBuy = function", "local GIFT_TOOL"), { environment = env })()
local player = { Name = "Игрок" }
globals.MerchantStoryOnBuy(player, { id = "other" })
assert(not Tabs.isOpen(world, Tabs.BUILDINGS))
globals.MerchantStoryOnBuy(player, { id = "story_fishing" })
assert(quest == "story_fishing_place" and Tabs.isOpen(world, Tabs.BUILDINGS))
assert(not Tabs.isOpen(world, Tabs.ISLAND))

env.sweepLost = function() end
env.IslandReward = require("../src/ServerScriptService/IslandReward")
globals.AddVillagers = function() end
env.liveEnemyCount = function() return 0 end
env.Players = { GetPlayers = function() return {} end }
env.task = { delay = function() end }
env.effectRemote = { FireAllClients = function() end }
local clear = luau.load(section("IslandClearSystem", "local function objectivesDone", "local function normalizeOne")
	.. "return checkCleared", { environment = env })()
local model = newWorld()
model.Name, model.GetDescendants, model.GetPivot = "Остров", function() return {} end, function() return {} end
local island = { armed = true, lastLive = 0, model = model }
clear(island)
assert(not Tabs.isOpen(world, Tabs.ISLAND))
island.everHadLive = true
model:SetAttribute("ClearHold", true)
clear(island)
assert(not Tabs.isOpen(world, Tabs.ISLAND))
model:SetAttribute("ClearHold", false)
clear(island)
assert(Tabs.isOpen(world, Tabs.ISLAND))

-- Закрытый запрос останавливается до проверки позиции или предмета.
-- Открытие соседней категории на это не влияет.
for _, name in { "FishingSpotPlace", "FarmBlockPlace", "HouseSystem", "OilRigSystem", "FarmSystem" } do
	local action = ({ FishingSpotPlace = "placeFishingSpot", FarmBlockPlace = "placeFarmBlock" })[name]
	local event = action and "cupActionEvent" or "placeEvent"
	local server, reached = newWorld(), false
	local function probe() reached = true end
	local prefix = event .. ".OnServerEvent:Connect("
	local body = section(name, prefix, "\nend)"):sub(#prefix + 1)
	local handler = luau.load("return " .. body .. "\nend", {
		environment = { workspace = server, HammerTabs = Tabs, typeof = probe, LOG = "", print = function() end, warn = function() end },
	})()
	local request = setmetatable({ Name = "Игрок" }, { __index = probe })
	server:SetAttribute(action and Tabs.ISLAND or Tabs.BUILDINGS, true)
	handler(request, action)
	assert(not reached, name)
	server:SetAttribute(action and Tabs.BUILDINGS or Tabs.ISLAND, true)
	handler(request, action)
	assert(reached, name)
end
print("OK hammer_tabs")
