local Mock = require("./save_mock")
local raft = require("./raft_mock")
local R = require("@lune/roblox")
local failures = {}
local function check(name, test)
	local ok, err = pcall(test)
	if ok then print("OK", name) else
		print("FAIL", name, tostring(err))
		table.insert(failures, name)
	end
end

check("8. Доход без капитана", function()
	local e = Mock.environment()
	local captain, guest = Mock.player(1), Mock.player(2)
	local hut = R.Instance.new("Part")
	hut.Position = R.Vector3.zero
	hut:SetAttribute("StoredCoins", 100)
	e.Players, e.C, e.LOG = e.game.Players, { COLLECT_DIST = 10 }, ""
	e.Players:add(guest)
	e.farms = { [hut] = { hut = hut, sign = hut, id = "1" } }
	e.collectEvent = { OnServerEvent = Mock.signal() }
	e._G.IsRaftOwner = function(p) return p == captain end
	e._G.AddPirate = function(p, n) p.coins = n end
	e.notify = function(p, kind) p.notice = kind end
	guest.Character = { FindFirstChild = function() return hut end }
	captain.Character = guest.Character
	Mock.run(e, Mock.section("RaftFarmService", "collectEvent.OnServerEvent:Connect", "local function farmOfSheep"))
	e.collectEvent.OnServerEvent:fire(guest, hut)
	assert(not guest.coins and guest.notice == "warn" and hut:GetAttribute("StoredCoins") == 100)
	e.Players:add(captain)
	e.collectEvent.OnServerEvent:fire(guest, hut)
	assert(not guest.coins)
	e.collectEvent.OnServerEvent:fire(captain, hut)
	assert(captain.coins == 100 and hut:GetAttribute("StoredCoins") == 0)
end)

check("9. Уволенный работник", function()
	local e = Mock.environment()
	e.crews, e.Players = {}, e.game.Players
	local p = Mock.player(2)
	e.Players:add(p)
	e.crews[p] = { list = {{uid = "keep"}} }
	local a, b, c = raft.node("Part"), raft.node("Part"), raft.node("Part")
	a.attrs = {SurvivorKey = "2:gone", IncomeBonus = 3, WorkerName = "X"}
	b.attrs.SurvivorKey, c.attrs.SurvivorKey = "2:keep", "3:gone"
	e._G.RaftFarmList = function() return {{hut = b}, {hut = c}} end
	e._G.RaftFishingList = function() return {{spot = a}} end
	e._G.RaftFarmRespawnWorker = function() error("чужое место") end
	e._G.RaftFishingRespawn = function(m) m.refreshed = true end
	local function section(first, last) return Mock.section("SurvivorService", first, last) end
	Mock.run(e, section("local function findSurvivor", "local function raftFlat")
		.. section("local function respawnWorker", "local function dedupeCrew")
		.. section("task.spawn(function()\n\twhile true do\n\t\ttask.wait(4)", "Players.PlayerAdded:Connect(loadCrew)"))
	e.task.step(5)
	assert(a.attrs.SurvivorKey)
	p.attrs.RaftSaveApplied = true
	e.task.step(5)
	assert(not next(a.attrs) and a.refreshed and b.attrs.SurvivorKey and c.attrs.SurvivorKey)
end)

check("15. Баланс гостя", function()
	local db, e = raft.seeded()
	local function currency(env) Mock.run(env, Mock.section("Villagers/Currency")) end
	currency(e)
	db.values[raft.guest] = { inventory = { Log = 2 } }
	local guest = e:join(2)
	e.task.step(5)
	assert(guest.attrs.Villagers == 20)
	assert(e._G.SpendVillagers(guest, 20))
	e:manual(guest)
	local nextServer = raft.server(db)
	currency(nextServer)
	local again = nextServer:join(2)
	nextServer.task.step(5)
	assert(again.attrs.Villagers == 0 and again.inv.Log == 2)
end)

check("14. Стены", function()
	local db, e = raft.seeded()
	e.require("RaftWallDefs").SINK = 0
	local walls = {}
	for side = 0, 3 do table.insert(walls, {gx = 1, gz = 2, side = side}) end
	db.values[raft.key].raft = { walls = walls }
	local p = e:join(1)
	e.task.step(5)
	e:manual(p)
	local data = db.values[raft.key].raft
	assert(p.reply and #data.placed == 4 and #data.wallPanels == 4)
	local again = raft.server(db)
	local owner = again:join(1)
	again.task.step(5)
	again:manual(owner)
	assert(owner.reply and #db.values[raft.key].raft.placed == 4)
end)

check("14. Дверь", function()
	local db, e = raft.seeded()
	local count = 0
	e._G.SetupDoor = function(door, parent)
		assert(parent == e.raft and door.Parent == parent and not door:FindFirstChildWhichIsA("WeldConstraint"))
		count += 1
	end
	db.values[raft.key].raft = {placed = {{name = "raft_door", cf = raft.cf, attrs = {BuildType = "door"}}},
		doors = {{cx1 = 0, cz1 = 0, cx2 = 1, cz2 = 0}}}
	e:join(1)
	e.task.step(5)
	assert(count == 1)
end)

check("13. Содержимое контейнеров", function()
	local db, e = raft.seeded()
	local p = e:join(1)
	e.task.step(5)
	for _, name in {"SmallContainer", "PlasticContainer"} do
		local box = raft.node("Model", name, e.raft)
		raft.node("Part", "Wood", box).AssemblyRootPart = e.raft.PrimaryPart
		box.attrs = {Slot1_Name = "Harpoon", Slot1_Count = 2, Slot1_Kind = "tool"}
		local folder = raft.node("Folder", "StoredTools", box)
		for i = 1, 2 do
			local tool = raft.node("Tool", "Harpoon", folder)
			tool.attrs = {Durability = i * 7, ChestHidden = true, Owner = "A"}
			raft.node("IntValue", "Ammo", raft.node("Folder", "Configs", tool)).Value = i
			raft.node("NumberValue", "Power", tool:FindFirstChild("Configs")).Value = i / 2
		end
	end
	e:manual(p)
	assert(p.reply)
	local again = raft.server(db)
	local assets = again.require("AssetFind")
	local find = assets.find
	function assets.find(name)
		if name == "Container_empty" or name == "plastic_container" or name == "Harpoon" then
			local template = raft.node(name == "Harpoon" and "Tool" or "Model", name)
			function template:Clone()
				local m = raft.node(name == "Harpoon" and "Tool" or "Model", name)
				raft.node("Part", "Wood", m).AssemblyRootPart = again.raft.PrimaryPart
				return m
			end
			return template
		end
		return find(name)
	end
	local owner = again:join(1)
	again.task.step(5)
	for _, name in {"SmallContainer", "PlasticContainer"} do
		local box = again.raft:FindFirstChild(name)
		local storage = box and box:FindFirstChild("StoredTools")
		assert(storage and #storage.children == 2 and box.attrs.Slot1_Count == 2, name)
		for i, tool in storage.children do
			assert(tool.attrs.Durability == i * 7 and tool.attrs.Owner == "A" and tool.attrs.ChestHidden)
			assert(tool:FindFirstChild("Configs"):FindFirstChild("Ammo").Value == i)
			local power = tool:FindFirstChild("Configs"):FindFirstChild("Power")
			assert(power:IsA("NumberValue") and power.Value == i / 2)
			local handle = tool:FindFirstChild("Wood")
			assert(handle.Anchored and handle.Transparency == 1 and #handle.children == 0)
		end
	end
	assert(#owner.bp.children == 0)
end)

check("10/1. Сюжет и вещи", function()
	local db, e = raft.seeded()
	db.values[raft.key].quests = {radioDay = 7}
	db.values[raft.guest] = {quests = {radioDay = 2}, inventory = {Log = 5}}
	e._G.RestoreRunQuests = function(p, data) p.story = data and data.quests return true end
	e._G.ExportRunQuests = function(p) return p.story end
	local captain, guest = e:join(1), e:join(2)
	e.task.step(5)
	assert(captain.story and captain.story.radioDay == 7 and guest.story.radioDay == 2)
	captain.story.radioDay, guest.story.radioDay = 8, 3
	e:manual(captain)
	assert(captain.reply and db.values[raft.key].quests.radioDay == 8 and db.values[raft.guest].quests.radioDay == 3)
end)

check("10/1. Гость не пропускает стартовый остров", function()
	local e = Mock.environment()
	local guest = Mock.player(2)
	e.Players, e.Workspace = e.game.Players, raft.node("Workspace")
	e.Players:add(guest)
	e._G.GetQuestState = function() return {permanentlyCompleted = {startisle_cow = true}} end
	e._G.IsRaftOwner = function(p) return p.UserId == 1 end
	local done = Mock.run(e, Mock.section("StartIsleStory", "local function storyDone", "local function adoptSavedIsland")
		.. "return storyDone")
	assert(not done())
	e.Workspace.attrs.StartIsleHuntDone = true
	assert(done())
end)

check("13. Старые ячейки и переименование", function()
	local db, e = raft.seeded()
	local attrs = {SlotCount = 9, Slot1_Name = "Machete", Slot1_Kind = "tool", Slot1_Count = 1,
		Slot2_Name = "Stone", Slot2_Count = 2, Slot3_Name = "Gone", Slot3_Kind = "tool", Slot3_Count = 1}
	db.values[raft.key].raft.placed = {{name = "PlasticContainer", cf = raft.cf, attrs = attrs}}
	local p = e:join(1)
	e.task.step(5)
	local box = e.raft:FindFirstChild("PlasticContainer")
	assert(p.attrs.RaftSaveApplied and box and box.attrs.Slot1_Name == "Harpoon")
	local storage = box:FindFirstChild("StoredTools")
	assert(#storage.children == 2 and storage:FindFirstChild("Harpoon") and storage:FindFirstChild("Gone"))
end)

check("12. Ожидающая награда", function()
	local e = Mock.environment()
	local p, id = Mock.player(1), "onboarding_logs"
	local state = {pendingRewards = {[id] = true}, historyLog = {}}
	e.states, e.archivedQuests, e.CHAIN_AFTER_REWARD = {[p] = state}, {}, {}
	e.markDirty, e.saveState = function() end, function() end
	e.Rewards = require("../src/ServerScriptService/Quests/QuestRewards")
	e.event = {FireClient = function() end}
	local q = "Quests/QuestState"
	Mock.run(e, Mock.section("Quests/QuestCatalog"))
	local claim = Mock.run(e, Mock.section(q, "local function rewardFor", "local SCENE_QUESTS")
		.. Mock.section(q, "local function grantPendingReward", "local function playRadio") .. "return grantPendingReward")
	local received = 0
	e._G.GetInventoryCapacity = function() return 3 end
	e._G.AddResourceToInventory = function(_, _, n) received += n return n, 0 end
	p.attrs.RaftSaveApplied = false
	claim(p, id)
	assert(received == 0 and state.pendingRewards[id])
	p.attrs.RaftSaveApplied = true
	e._G.AddResourceToInventory = function() return 0, 0 end
	assert(not claim(p, id) and state.pendingRewards[id])
	e._G.AddResourceToInventory = function(_, name, n)
		assert(name == "Stone" and n == 3 and state.pendingRewards[id])
		assert(not claim(p, id))
		received += n
		return n, 0
	end
	assert(claim(p, id) and not claim(p, id) and received == 3 and #state.historyLog == 1)
end)

for _, scenario in {"StartIsle_SCENE", "OutpostIsle_SCENE"} do
	check("Остров " .. scenario, function()
		local db, e = raft.seeded()
		db.values[raft.key].world = {islands = {{name = scenario, cf = raft.cf}}}
		db.values[raft.key].extra = {wsFlags = {PlanStationDone = true, PlanOutpostBurns = 2}}
		local spawn = e._G.SpawnIsland
		local opts
		e._G.SpawnIsland = function(rec) opts = rec return spawn(rec) end
		e:join(1)
		e.task.step(5)
		assert(opts and (if scenario == "StartIsle_SCENE" then opts.stationDisabled else opts.burns == 2))
	end)
end

assert(#failures == 0, table.concat(failures, "\n"))
