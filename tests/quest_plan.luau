-- Запускаем настоящий каталог и QuestState. Вместо Roblox — часы, игроки,
-- очередь отложенных вызовов, инвентарь и сохраняемые копии таблиц.
require("../src/ServerScriptService/Quests/QuestRewards").FINDS_ENABLED = false   -- сверяем точную награду; находка — в quest_find
local fs, luau = require("@lune/fs"), require("@lune/luau")
local base = "src/ServerScriptService/Quests/"
local plan = require("../src/ServerScriptService/Quests/QuestPlan")
local radio = require("../src/ServerScriptService/Quests/PlanRadio")
local g = {}
luau.load(fs.readFile(base .. "QuestCatalog.server.lua"), { environment = { _G = g } })()
local catalog = g.QuestCatalog
local first, second, third = "plan_hook_press", "plan_station", "plan_harpoon"
assert(#catalog.plan == 30 and catalog.plan[9].link[1] == "outpost_clear")
for day, row in ipairs(catalog.plan) do
	if table.find({4, 5, 6, 7, 8, 10}, day) then
		assert(row.needs and not catalog.get(row.id))
	end
end
assert(not plan.nextId(catalog.plan, 0, {}))
assert(plan.nextId(catalog.plan, 30, {}) == first)
assert(not plan.nextId(catalog.plan, 1, {[first] = true}))
local future = table.clone(catalog.plan)
future[10] = { id = "plan_fang" }
local complete = {[first] = true, [second] = true, [third] = true, outpost_clear = true, outpost_burn = true}
assert(not plan.nextId(future, 10, complete, false))
assert(plan.nextId(future, 10, complete, true) == "plan_fang")
assert(catalog.get(second).objectives[1].shared)
assert(not catalog.get(first).objectives[1].shared and not catalog.get(third).objectives[1].shared)

local function signal()
	local listeners = {}
	return {
		Connect = function(_, fn) table.insert(listeners, fn) end,
		fire = function(...)
			for _, fn in ipairs(listeners) do fn(...) end
		end,
	}
end
local function clone(t)
	if type(t) ~= "table" then return t end
	local result = {}
	for k, v in pairs(t) do result[k] = clone(v) end
	return result
end
local deferred = {}
local function flush()
	while #deferred > 0 do table.remove(deferred, 1)() end
end
local function noop() end
local function child(self, key) return self[key] end
local function changed(self, key)
	self.signals[key] = self.signals[key] or signal()
	return self.signals[key]
end
local world = { signals = {}, FindFirstChild = child, GetChildren = function() return {} end, GetAttribute = child, GetAttributeChangedSignal = changed }
local function flag(key, value)
	world[key] = value
	changed(world, key).fire()
	flush()
end
local clock = { Value = 1, Changed = signal() }
local function day(n)
	clock.Value = n
	clock.Changed.fire()
	flush()
end
local players = { PlayerAdded = signal(), PlayerRemoving = signal(), list = {} }
function players:GetPlayers() return self.list end
local event = { OnServerEvent = signal() }
function event:FireClient(p, action, data)
	if action ~= "state" then return end
	p.visible, p.tracked = {}, nil
	local current
	for _, q in ipairs(data.quests) do
		assert(not p.visible[q.id], "Дубль карточки " .. q.id)
		p.visible[q.id] = q
		if q.tracked then
			assert(not p.tracked, "Два задания на трекере")
			p.tracked = q.id
		end
		if catalog.get(q.id).planDay and not q.completed then
			assert(not current, "Открыты два дня")
			current = q.id
		end
	end
end
local saves = {}
local runs = {}
local store = {
	GetAsync = function(_, key) return clone(saves[key]) end,
	SetAsync = function(_, key, s) saves[key] = clone(s) end,
	UpdateAsync = function(_, key, fn)
		saves[key] = clone(fn(clone(saves[key])))
		return clone(saves[key])
	end,
}
local rs = { DayCount = clock, QuestState = event, FindFirstChild = child, WaitForChild = child,
	ResourceNamesRu = function(name) return name end, QuestGraph = require("../src/ReplicatedStorage/QuestGraph") }
local game = {
	GetService = child, BindToClose = noop, Players = players, ReplicatedStorage = rs,
	RunService = { IsStudio = function() return false end },
	ServerStorage = { MechanicArchive = { Quests = {} } },
	DataStoreService = { GetDataStore = function(_, key) assert(key == "QuestState_v1") return store end },
}
g.GetInventoryCapacity = function(p) return p.free end
g.AddResourceToInventory = function(p, name, count)
	assert(count <= p.free, "Награда не помещается")
	p.items[name] = (p.items[name] or 0) + count
	return count, 0
end
g.AddPirate = function(p, n)
	p.Pirate = (p.Pirate or 0) + n
	return p.Pirate
end
luau.load(fs.readFile(base .. "QuestState.server.lua"), { environment = {
	_G = g, game = game, workspace = world, print = noop,
	script = { Parent = { WaitForChild = child, QuestPlan = plan, PlanRadio = radio,
		QuestRun = require("../src/ServerScriptService/Quests/QuestRun"),
		QuestRewards = require("../src/ServerScriptService/Quests/QuestRewards"), QuestDirector = require("../src/ServerScriptService/Quests/QuestDirector") } },
	require = function(m) return m end,
	task = {
		spawn = function(fn, ...) coroutine.wrap(fn)(...) end,
		defer = function(fn) table.insert(deferred, fn) end,
		wait = coroutine.yield,
	},
} })()
local function join(id, resume, free, restoring)
	local p = {
		UserId = id, Parent = players, Name = "Player" .. id, free = free or 30, items = {},
		RaftSaveApplied = not restoring, signals = {}, GetAttributeChangedSignal = changed, GetAttribute = child,
		SetAttribute = function(self, k, v) self[k] = v end,
		GetJoinData = function() return { TeleportData = { loadSave = resume, raftOwnerId = 1 } } end,
		FindFirstChild = child, FindFirstChildOfClass = child, Character = { GetChildren = function() return {} end },
	}
	table.insert(players.list, p)
	players.PlayerAdded.fire(p)
	local record = (resume or id ~= 1) and runs[id] or nil
	if resume and not record then record = {} end
	assert(g.RestoreRunQuests(p, record, "raft:" .. id))
	flush()
	return p
end
local function leave(p)
	players.PlayerRemoving.fire(p)
	runs[p.UserId] = { quests = clone(g.ExportRunQuests(p)) }
	table.remove(players.list, table.find(players.list, p))
	p.Parent = nil
end
local function act(p, action, id)
	event.OnServerEvent.fire(p, action, id)
	flush()
end
local function credit(p, name, count)
	g.OnQuestEvent(p, name, count or 1)
	flush()
end
local function hook(p)
	credit(p, "hook:landed", 10)
	credit(p, "press:cycle")
end
local function spear(p)
	credit(p, "crafted:Harpoon")
	credit(p, "kill:ThrownHarpoonPirate")
end
--[[ Награду считает QuestRewards (сами числа — в tests/quest_rewards). Здесь
     проверяем обещание: выплачено ровно то, что стояло на карточке, и один раз. ]]
local function owned(p)
	local all = clone(p.items)
	all.Coins = p.Pirate
	return all
end
local function pays(p, id, act)
	local parts, before = p.visible[id].reward.parts, owned(p)
	assert(#parts > 0, "Без награды " .. id)
	act()
	local after = owned(p)
	for _, part in ipairs(parts) do before[part.name] = (before[part.name] or 0) + part.count end
	for name, n in pairs(after) do assert(before[name] == n, ("%s: %s %s вместо %s"):format(id, name, n, tostring(before[name]))) end
	for name in pairs(before) do assert(after[name], id .. ": не выдано " .. name) end
end

local a, b = join(1), join(2)
assert(a.tracked == "onboarding_logs" and a.visible[first])
act(a, "track", first)
g.TrackQuest(a, "story_fishing_place")
act(a, "suggest", "onboarding_bed")
credit(a, "resource:Log", 3)
assert(a.tracked == first and a.visible.onboarding_raft)
credit(a, "hook:landed", 6)
assert(b.visible[first].objectives[1].progress == 0)
leave(a)
a = join(1, true, 3)
assert(a.tracked == first and not a.visible.onboarding_logs)
assert(a.visible[first].objectives[1].progress == 6)
credit(a, "press:cycle")
credit(a, "hook:landed", 4)
assert(a.visible[first].rewardPending and not next(a.items))
leave(a)
a = join(1, true, 30, true)
assert(a.visible[first].rewardPending and not next(a.items))
a.free = 0
a.RaftSaveApplied = true
changed(a, "RaftSaveApplied").fire()
flush()
act(a, "claimReward", first)
assert(a.visible[first].rewardPending and not next(a.items))
a.free = 15
act(a, "claimReward", first)
act(a, "claimReward", first)
-- За крюк и пресс — две клетки плота: 4 бревна и 4 пластика, ровно один раз.
assert(a.items.Log == 4 and a.items.Plastic == 4 and not a.visible[first] and not a.visible[second])
flag("PlanStationReady", true)
assert(not a.visible[second])
day(2)
assert(a.visible[second] and not b.visible[second])
hook(b)
act(b, "untrack")
g.TrackQuest(b, "story_fishing_place")
assert(not b.tracked)
credit(a, "disabled:PoisonStation")
flag("PlanStationDone", true)
assert(g.GetQuestState(b).permanentlyCompleted[second] and not b.visible[third])
day(3)
credit(a, "crafted:Harpoon")
credit(a, "pirate:kill")
assert(a.visible[third].objectives[2].progress == 0 and b.visible[third].objectives[1].progress == 0)
credit(a, "kill:ThrownHarpoonPirate")
flag("OutpostIsleScene", true)
flag("PlanOutpostReady", true)
assert(not g.TrackQuest(a, "outpost_clear"))
day(8)
assert(not a.visible.outpost_clear)
day(9)
assert(a.visible.outpost_clear and not b.visible.outpost_clear)
act(b, "track", "outpost_clear")
assert(not b.visible.outpost_clear)
spear(b)
act(a, "track", "onboarding_raft")
world.PlanOutpostKills = 1
credit(a, "killed:OutpostPirate")
assert(b.visible.outpost_clear.objectives[1].progress == 1)

-- Старый сейв, вход посреди боя и отложенные дни без оплаты за прошлое.
day(12)
saves.Player_3 = { permanentlyCompleted = { onboarding_logs = true, story_farm_build = true },
	active = { onboarding_raft = { progress = {1, 0} } } }
local c = join(3, true)
assert(not next(c.items) and c.visible[first] and not c.visible[third])
assert(c.visible.onboarding_raft.objectives[1].progress == 1 and g.GetQuestState(c).permanentlyCompleted.story_farm_build)
pays(c, first, function() hook(c) end)
assert(c.visible[third] and not c.visible[second])
pays(c, third, function() spear(c) end)
assert(c.visible.outpost_clear.objectives[1].progress == 1)
act(c, "getState")
assert(c.visible.outpost_clear.objectives[1].progress == 1)
world.PlanOutpostKills = 2
pays(b, "outpost_clear", function() credit(b, "killed:OutpostPirate") end)
assert(a.tracked == "onboarding_raft" and b.visible.outpost_burn and c.visible.outpost_burn)
world.PlanOutpostBurns = 12
-- Общий шаг закрывает c, а a и b получают каждый своё обещанное.
pays(a, "outpost_burn", function()
	pays(b, "outpost_burn", function() credit(c, "burned:VirusCrop", 12) end)
end)
flag("PlanOutpostCleared", true)
local late = join(4)
pays(late, first, function() hook(late) end)
pays(late, third, function() spear(late) end)
assert(not late.visible.outpost_clear and not late.visible.outpost_burn)
assert(g.GetQuestState(late).permanentlyCompleted.outpost_burn)
leave(late)
late = join(4, false)
assert(not late.visible[first] and not next(late.items))

-- Старый слот с закрытым гарнизоном и незавершённым полем. Нет клапана,
-- острога уже сделана. Загруженный инструмент приезжает после DayCount.
flag("PlanStationDone", nil)
flag("PlanStationReady", false)
flag("PlanOutpostCleared", nil)
world.PlanOutpostBurns = 0
saves.Player_5 = { permanentlyCompleted = {outpost_clear = true},
	active = {outpost_burn = { progress = {7} }} }
local saved = join(5, true)
assert(not saved.visible.outpost_burn)
pays(saved, first, function() hook(saved) end)
assert(saved.visible[third] and not saved.visible[second])
saved.Backpack = { GetChildren = function() return {{Name = "Harpoon", IsA = function() return true end}} end }
act(saved, "getState")
assert(saved.visible[third].objectives[1].progress == 1)
pays(saved, third, function() credit(saved, "kill:ThrownHarpoonPirate") end)
assert(saved.visible.outpost_burn.objectives[1].progress == 7)

-- Проверяем источники событий, включая отказы сервера и разные типы целей.
local function source(path, firstLine, after, name, env)
	local text = fs.readFile("src/ServerScriptService/" .. path .. ".server.lua")
	local start = assert(text:find(firstLine, 1, true))
	local stop = assert(text:find(after, start + 1, true))
	return luau.load(text:sub(start, stop - 1) .. "\nreturn " .. name, {environment = env})()
end
local events = {}
local hooks = {
	OnQuestEvent = function(_, name, count) events[name] = (events[name] or 0) + count end,
	GetInventoryCapacity = g.GetInventoryCapacity, AddResourceToInventory = g.AddResourceToInventory,
}
local hurt = source("HarpoonSystem", "local function hurt", "local function finite", "hurt",
	{_G = hooks, Flight = { KILL_UNDER = 100, HEAVY_DAMAGE = 50 }})
local function hit(name, hp, stab)
	local hum = {Health = hp, MaxHealth = hp, TakeDamage = function(self, n) self.Health -= n end}
	hurt(a, hum, {Name = name, SetAttribute = noop, GetAttribute = noop}, stab)
end
hit("Pirate_Bow", 40, 50)
hit("Pirate_Bow", 150)
hit("Infected Military", 50)
hit("Cow", 50)
assert(not events["kill:ThrownHarpoonPirate"])
hit("Swimming_Hero", 50)
hit("Pirate_Gunner_Gate_Gunner", 50)
assert(events["kill:ThrownHarpoonPirate"] == 2)

local vec = require("@lune/roblox").Vector3
local root = { Position = vec.zero }
local function user() return root end
local floating = {}
local collect = source("ResourceSpawner", "local function collect(player", "local function takeNet", "collect", {
	_G = hooks, user = user, floating = floating, gearRemote = {FireClient = noop}, forget = noop, message = noop,
	flat = vec.new(1, 0, 1), raft = {OceanDeck = { Position = vec.new(50, 0, 0) }},
})
local function barrel(owner)
	local m = { Name = "Barrel", PrimaryPart = root, Parent = world, Destroy = noop }
	floating[m] = { owner = owner, button = {}, contents = {{kind = "Log", amount = 5}, {kind = "Plastic", amount = 4}} }
	return m
end
local cargo = barrel(a)
a.free = 0
collect(a, cargo, a)
a.free = 2
collect(a, barrel(nil), nil)
assert(not events["hook:landed"])
collect(a, cargo, a)
a.free = 30
collect(a, cargo, a)
assert(events["hook:landed"] == 1)
for _ = 1, 3 do collect(a, barrel(a), a) end
assert(events["hook:landed"] == 4)
local paid = 0
hooks.RemoveResourceFromInventory = function() return paid end
hooks.AddPirate, hooks.SendInventory = noop, noop
local cycle = source("OceanGear", "local function cycle(p)", "press.Triggered:Connect", "cycle", {
	_G = hooks, user = user, att = {WorldPosition = vec.zero}, press = {Enabled = true},
	cargo = {types = {Log = true}}, mill = {SetAttribute = noop}, request = {FireAllClients = noop},
	CoinDrop = {plan = function() return {} end}, workspace = {GetServerTimeNow = function() return 1 end},
	task = {delay = noop},
})
a.HeldCargo, a.Character.FindFirstChildOfClass = "Log", noop
cycle(a)
assert(not events["press:cycle"])
paid = 1
cycle(a)
cycle(a)
assert(events["press:cycle"] == 1)

-- Станция готова лишь с рабочим клапаном. Повторный обход отключённой
-- станции не выдаёт второе событие, соседний остров не считается.
local island = {}
local station = { GetAttribute = child, IsDescendantOf = function(_, m) return m == island end }
local map = { GetAttribute = child, FindFirstChild = child, SetAttribute = function(self, k, v) self[k] = v end }
local services = {
	GetService = child, CollectionService = { GetTagged = function() return {} end },
	Players = { GetPlayerByUserId = function() return a end },
}
local active = {}
local scan = source("PoisonStationOperation", "local function scan()", "\nscan()", "scan", {
	_G = hooks, workspace = map, game = services, active = active,
	State = require("../src/ReplicatedStorage/PoisonStationState"),
})
scan()
assert(map.PlanStationReady == nil)
map.StartIsle_SCENE, map.PoisonCoveScene = island, true
scan()
assert(map.PlanStationReady == false)
active[station] = {prompt = {Parent = {IsA = function(_, name) return name == "Attachment" end},
	IsDescendantOf = function(_, m) return m == station end}}
scan()
assert(map.PlanStationReady and not map.PlanStationDone)
station.PoisonStationDisabled = true
scan()
scan()
assert(map.PlanStationDone and events["disabled:PoisonStation"] == 1)
print("PASS: порядок, сроки, ручной выбор, сохранение, полный рюкзак, старая игра, дуэт и поздний вход")

-- Отдельный прогон всех тридцати суток с реальными карточками и входами
-- серверных событий. Ожидаемые дни заданы независимо от каталога.
local story = require("@lune/serde").decode("json", fs.readFile("gamedesign/plan30/story.json"))
local playable = { first, second, third, [9] = "outpost_clear", [11] = "plan_convoy",
	[14] = "plan_iron", [15] = "plan_plantation" }
assert(#story.days == #catalog.plan)
for _, scene in ipairs(story.scenes) do assert(radio.forDay(scene[1]), scene[2]) end
local function resetWorld()
	for _, p in ipairs(table.clone(players.list)) do leave(p) end
	for k in pairs(world) do
		if k:match("^Plan") or k == "OutpostIsleScene" then world[k] = nil end
	end
	day(1)
end
function world:SetAttribute(k, v)
	self[k] = v
	changed(self, k).fire()
end
g.StartCustomDialogue = function(p, data)
	assert(not p.radio[clock.Value], "Повтор эфира")
	p.radio[clock.Value] = data.lines
	return true
end
local function listen(p)
	p.radio = {}
	act(p, "radioReady")
end

-- Реальное расписание, включая занятое место и пропущенный рейс.
local function convoySchedule()
	local dc, runs, tick = { Value = 11 }, 0, nil
	local cargoSpec = { ru = "грузовой" }
	source("PiratePatrolBoat", "local function dayProgress()", "RunService.Heartbeat:Connect", "dayProgress", {
		_G = g, Lighting = { ClockTime = 12 }, ReplicatedStorage = { DayCount = dc, WaitForChild = child },
		task = { spawn = function(fn) tick = coroutine.wrap(fn) end, wait = coroutine.yield },
		SPAWN_FIRST_DAY = 2, SPAWN_EVERY_DAYS = 2, SPAWN_AT_DAY_FRACTION = 0.4,
		PATROL_FROM_DAY = 6, PATROL_CHANCE = 1, TYPES = { Cargo = cargoSpec },
		raftModel = function() return true end, dbg = noop,
		spawnBoat = function(spec, opts)
			assert(opts.convoy and spec == cargoSpec)
			runs += 1
			if runs > 1 then return {} end
			return nil, "занято"
		end,
	})
	tick()
	tick()
	tick()
	tick()
	assert(runs == 2)
	dc.Value = 12
	tick()
	assert(runs == 3)
end

local function robBoat(p)
	local prompts = {}
	local function newPrompt()
		local prompt = { Enabled = true, Triggered = signal() }
		table.insert(prompts, prompt)
		return prompt
	end
	local setup = source("PiratePatrolBoat", "local function setupCargo", "local Boat =", "setupCargo", {
		_G = g, Workspace = world, Instance = { new = newPrompt }, CARGO_RU = {}, dbg = noop,
		giveLoot = function() return "груз" end,
	})
	local parts = {}
	for _ = 1, 4 do
		table.insert(parts, { Name = "Cargo_Crate_A", IsA = function() return true end,
			Position = vec.zero, Parent = world, Destroy = noop })
	end
	local boat = { convoy = true, aggro = true }
	local folder = { GetDescendants = function() return parts end }
	assert(setup(folder, { Cargo_Crate_A = {{"Log", 1, 1}} }, boat) == 4)
	p.Character.FindFirstChild = child
	p.Character.HumanoidRootPart = { Position = vec.new(100, 0, 0) }
	prompts[1].Triggered.fire(p)
	assert(prompts[1].Enabled)
	p.Character.HumanoidRootPart.Position = vec.zero
	prompts[1].Triggered.fire(p)
	boat.aggro, boat.convoy = false, false
	prompts[2].Triggered.fire(p)
	assert(not world.PlanConvoyDone)
	boat.convoy = true
	prompts[3].Triggered.fire(p)
	prompts[3].Triggered.fire(p)
	prompts[4].Triggered.fire(p)
	flush()
	assert(world.PlanConvoyDone and not g.IsPlanQuestOpen("plan_convoy"))
end

local function deck()
	local offsets = source("BuildingSystem.server", "local function getFloorOffsets", "-- When PrimaryPart", "getFloorOffsets", {
		CFrame = require("@lune/roblox").CFrame, GRID_SIZE = 10, getGridPhase = function() return 0, 0 end,
		RaftReinforce = {
			isFloorTile = function(t) return t.Name == "Raft_part" end,
			isReinforced = function(t) return t.TileKind == "iron" end,
		},
	})
	local tiles = {}
	local raft = { GetChildren = function() return tiles end }
	local function tile(x, name, kind)
		local t = { Name = name, Position = vec.new(x * 10, 0, 0), TileKind = kind, RestYaw = 0,
			GetAttribute = child, IsA = function(_, class) return class == "BasePart" end }
		table.insert(tiles, t)
		return t
	end
	raft.PrimaryPart = tile(0, "Raft_part", "wood")
	for x = 1, 4 do tile(x, "Raft_part", "iron") end
	tile(4, "Raft_part", "iron")
	tile(5, "Net_Part", "net")
	tile(6, "Raft_floor_upper", "iron")
	assert(#offsets(raft, true) == 4)
	flag("PlanIronTiles", #offsets(raft, true))
	return function()
		raft.PrimaryPart.TileKind = "iron"
		flag("PlanIronTiles", #offsets(raft, true))
	end
end

local function field(p)
	local island = { Name = "ShipIsle_SCENE", GetAttribute = child, Parent = world }
	local function crop(name)
		return { Name = name, GetAttribute = child, SetAttribute = function(self, k, v) self[k] = v end,
			FindFirstAncestor = function(_, key) return key == island.Name and island end,
			GetChildren = function() return {} end, FindFirstChild = child }
	end
	local one, two, grass = crop("Virus_crop_sm"), crop("Virus_crop_sm2"), crop("BurnGrass_1")
	local burn = source("TerraceIsland", "local function hasField", "local function ignite(", "burnOut", {
		_G = g, Workspace = world, Players = players, task = { spawn = noop }, burning = {}, markActor = noop,
		CROP_NAME = "Virus_crop_sm", isFreeBurn = function(n) return n == grass.Name end,
		cropParts = function()
			local live = {}
			for _, t in ipairs({ one, two, grass }) do if not t.Burnt then table.insert(live, t) end end
			return live
		end,
	})
	burn(crop(one.Name), nil)
	island.Name = "TerraceIsle_SCENE"
	burn(one, nil)
	flush()
	assert(not world.PlanPlantationDone and p.visible.plan_plantation)
	burn(two, nil)
	flush()
	assert(world.PlanPlantationDone and not grass.Burnt and not g.IsPlanQuestOpen("plan_plantation"))
end

local function play30(size)
	resetWorld()
	local team = {}
	for i = 1, size do
		local p = join(size * 10 + i)
		listen(p)
		act(p, "radioReply", "yes")
		assert(not g.GetQuestState(p).radioReply)
		table.insert(team, p)
	end
	local lastTile
	for n, design in ipairs(story.days) do
		if n == 2 then flag("PlanStationReady", true) end
		if n == 9 then
			flag("OutpostIsleScene", true)
			flag("PlanOutpostReady", true)
		end
		if n == 13 then lastTile = deck() end
		day(n)
		local row, id = catalog.plan[n], playable[n]
		for _, p in ipairs(team) do
			act(p, "getState")
			assert((p.radio[n] ~= nil) == (design[3] ~= "" and not radio.held(n, row)), "Эфир дня " .. n)
			if id then
				assert(not row.needs and p.visible[id] and not p.visible[id].completed, design[4])
				assert(catalog.get(id).planDay == n and g.IsPlanQuestOpen(id))
			else
				assert(type(row.needs) == "string" and #row.needs > 0 and not catalog.get(row.id), design[4])
				for key, card in pairs(p.visible) do
					assert(not catalog.get(key).planDay or card.completed, "Зависший день " .. n)
				end
			end
		end
		if n == 1 then
			for _, p in ipairs(team) do hook(p) end
		elseif n == 2 then
			credit(team[size], "disabled:PoisonStation")
			flag("PlanStationDone", true)
		elseif n == 3 then
			for _, p in ipairs(team) do spear(p) end
		elseif n == 9 then
			credit(team[1], "killed:OutpostPirate")
			credit(team[size], "killed:OutpostPirate")
			for _, p in ipairs(team) do assert(p.visible.outpost_burn) end
			credit(team[size], "burned:VirusCrop", 12)
			flag("PlanOutpostCleared", true)
		elseif n == 11 then
			for i, p in ipairs(team) do
				local options = p.radio[n][1].options
				act(p, "radioReply", "bad")
				act(p, "radioReply", options[i].planReply)
				act(p, "radioReply", options[3-i].planReply)
				assert(g.GetQuestState(p).radioReply == options[i].planReply)
			end
			convoySchedule()
			local before = {}
			for i, p in ipairs(team) do p.free, before[i] = 0, owned(p) end
			robBoat(team[size])
			for i, p in ipairs(team) do
				assert(p.visible[id].rewardPending and (p.items.Log or 0) == (before[i].Log or 0))
				p.free = 60
				pays(p, id, function()
					act(p, "claimReward", id)
					act(p, "claimReward", id)
				end)
				assert(p.items.Log >= (before[i].Log or 0) + 30)
			end
		elseif n == 14 then
			flag("PlanIronTiles", 3)
			for _, p in ipairs(team) do assert(p.visible[id].objectives[1].progress == 3) end
			flag("PlanIronTiles", 4)
			credit(team[1], "reinforced:RaftFloor", 5)
			for _, p in ipairs(team) do assert(p.visible[id].objectives[1].progress == 4) end
			lastTile()
			for _, p in ipairs(team) do assert(g.GetQuestState(p).historyLog[1].id == id) end
		elseif n == 15 then
			credit(team[1], "burned:VirusCrop", 50)
			field(team[1])
		elseif n == 26 then
			-- Возвращение на том же дне без дубля эфира, выбор доехал до финала.
			local uid = team[1].UserId
			leave(team[1])
			team[1] = join(uid, true)
			listen(team[1])
			assert(not team[1].radio[n] and g.GetQuestState(team[1]).radioReply == "yes")
		elseif n == 30 then
			assert(radio.held(n, row) and not radio.held(n, {}))
			local yes, no = radio.forDay(n, "yes").lines, radio.forDay(n, "no").lines
			assert(#yes == 5 and #no == 5)
			for i = 2, 3 do assert(yes[i].text ~= no[i].text) end
		end
		if id then
			for _, p in ipairs(team) do
				assert(g.GetQuestState(p).permanentlyCompleted[id] and not p.visible[id], "Не закрыт день " .. n)
			end
		end
	end
end
play30(1)
play30(2)

-- При входе на готовый плот не выдаём оплату за сделанное до открытия.
local guest = join(45)
pays(guest, first, function() hook(guest) end)
pays(guest, third, function() spear(guest) end)
assert(g.GetQuestState(guest).permanentlyCompleted.plan_plantation)
resetWorld()
day(30)
local solo = join(60)
hook(solo)
flag("PlanStationReady", false)
spear(solo)
local had = owned(solo)
local function unpaid()
	for name, n in pairs(owned(solo)) do if had[name] ~= n then return false end end
	return true
end
flag("PlanOutpostMissing", true)
assert(solo.visible.plan_convoy)
flag("PlanConvoyMissing", true)
assert(solo.visible.plan_iron and unpaid())
pays(solo, "plan_iron", function() flag("PlanIronTiles", 5) end)
assert(solo.visible.plan_plantation)
had = owned(solo)
flag("PlanPlantationMissing", true)
assert(not solo.visible.plan_plantation and unpaid())
print("PASS: 30 дней соло и вдвоём, пропуски, рейс, разные плиты, поле, эфир и обе развязки")

-- Куплены обе постройки, но отслеживание снято и часть событий уже прошла.
resetWorld()
world.FindFirstChild = child
local models = {}
world.Raft = { GetChildren = function() return models end }
local function build(name, ghost)
	table.insert(models, { Name = name, PlacementGhost = ghost, GetAttribute = child,
		IsA = function(_, class) return class == "Model" end })
end
local stage = { stage = "tavern" }
g.MerchantStoryExport = function() return stage end
local farm, hall = "story_farm_build", "story_tavern_build"
local p = join(70)
act(p, "untrack")
assert(p.visible[farm] and not p.visible[hall])
leave(p)
stage.stage = "tavern_build"
build("Raft_farm_block")
build("Raft_farm_block", true)
build("Raft_farmer_hut")
p = join(70, true)
assert(p.visible[farm] and p.visible[hall] and not p.tracked)
assert(p.visible[farm].objectives[1].progress == 1 and p.visible[farm].objectives[2].progress == 1)
act(p, "getState")
assert(not next(p.items))
build("Raft_farm_block")
local ahead = p.visible[hall].reward.parts
pays(p, farm, function() credit(p, "built:FarmBlock") end)
assert(not p.visible[farm])
leave(p)
build("IslandHall")
stage.stage = "done"
p = join(70, true, 30, true)
assert(not next(p.items))
p.RaftSaveApplied = true
changed(p, "RaftSaveApplied").fire()
flush()
-- Выплачено обещанное до выхода и ни штукой больше.
local function exact()
	local n = 0
	for name in pairs(p.items) do n += 1 end
	for _, part in ipairs(ahead) do if p.items[part.name] ~= part.count then return false end end
	return n == #ahead
end
assert(exact())
credit(p, "built:IslandHall")
assert(not g.TrackQuest(p, hall) and exact())
leave(p)
p = join(70, true)
assert(not next(p.items) and not p.visible[farm] and not p.visible[hall])
leave(p)
g.MerchantStoryExport = nil

-- Рация закончилась после убийства у одного и после освобождения у другого.
local pirate, captive = { GetAttribute = child }, { GetAttribute = child }
world.StartIsle_SCENE = { FindFirstChild = child, StartCoveActors = {
	FindFirstChild = child, Pirate_StationKeeper = pirate, Captive_Prisoner = captive } }
flag("PoisonCoveScene", true)
local start = signal()
source("PoisonCoveStory", "local missionStart =", "if RunService:IsStudio()", "missionStart", {
	_G = g, Workspace = world, Players = players, SCENE_FLAG = "PoisonCoveScene",
	Instance = { new = function() return { OnServerEvent = start } end },
})
local id = "poisoncove_pirate"
local early, late = join(71), join(72)
start.fire(early)
local gift = early.visible[id].reward.parts[1]
pirate.PirateState = "Dead"
credit(early, "kill:CovePirate")
assert(not late.visible[id])
start.fire(late)
assert(late.PoisonCoveMissionActive and late.visible[id].objectives[1].progress == 1)
leave(late)
late = join(72, true)
assert(late.PoisonCoveMissionActive and late.visible[id].objectives[1].progress == 1)
captive.Freed = true
credit(early, "freed:CoveCaptive")
assert(early.items[gift.name] == gift.count and late.items[gift.name] == gift.count)
local last = join(73)
last.QuestRewardHalf_poisoncove_pirate = true
start.fire(last)
local halved = math.max(1, gift.count // 2)
assert(last.items[gift.name] == halved and last.PoisonCoveMissionActive == false)
start.fire(last)
act(last, "getState")
assert(last.items[gift.name] == halved and not last.visible[id])
leave(last)
last = join(73, true)
start.fire(last)
assert(not next(last.items) and last.PoisonCoveMissionActive == false)
print("PASS: стройка без трекера, опоздание к рации, одинарные награды и перезаход")
