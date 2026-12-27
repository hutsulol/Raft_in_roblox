-- Запускаем настоящий каталог и QuestState. Вместо Roblox — часы, игроки,
-- очередь отложенных вызовов, инвентарь и сохраняемые копии таблиц.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local base = "src/ServerScriptService/Quests/"
local plan = require("../src/ServerScriptService/Quests/QuestPlan")
local g = {}
luau.load(fs.readFile(base .. "QuestCatalog.server.lua"), { environment = { _G = g } })()
local catalog = g.QuestCatalog
local first, second, third = "plan_hook_press", "plan_station", "plan_harpoon"
assert(#catalog.plan == 10 and catalog.plan[9].link[1] == "outpost_clear")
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
local world = { signals = {}, GetAttribute = child, GetAttributeChangedSignal = changed }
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
local store = {
	GetAsync = function(_, key) return clone(saves[key]) end,
	SetAsync = function(_, key, s) saves[key] = clone(s) end,
}
local rs = { DayCount = clock, QuestState = event, FindFirstChild = child, WaitForChild = child,
	ResourceNamesRu = function(name) return name end }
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
luau.load(fs.readFile(base .. "QuestState.server.lua"), { environment = {
	_G = g, game = game, workspace = world, print = noop,
	script = { Parent = { WaitForChild = child, QuestPlan = plan } },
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
		GetJoinData = function() return { TeleportData = { loadSave = resume, raftOwnerId = 1 } } end,
		FindFirstChild = child, FindFirstChildOfClass = child, Character = { GetChildren = function() return {} end },
	}
	table.insert(players.list, p)
	players.PlayerAdded.fire(p)
	flush()
	return p
end
local function leave(p)
	players.PlayerRemoving.fire(p)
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
a = join(1, true, 14)
assert(a.tracked == first and not a.visible.onboarding_logs)
assert(a.visible[first].objectives[1].progress == 6)
credit(a, "press:cycle")
credit(a, "hook:landed", 4)
assert(a.visible[first].rewardPending and not a.items.Plank)
leave(a)
a = join(1, true, 30, true)
assert(a.visible[first].rewardPending and not a.items.Plank)
a.free = 0
a.RaftSaveApplied = true
changed(a, "RaftSaveApplied").fire()
flush()
act(a, "claimReward", first)
assert(a.visible[first].rewardPending and not a.items.Plank)
a.free = 15
act(a, "claimReward", first)
act(a, "claimReward", first)
assert(a.items.Plank == 15 and not a.visible[first] and not a.visible[second])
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
hook(c)
assert(c.visible[third] and not c.visible[second] and c.items.Plank == 15)
spear(c)
assert(c.visible.outpost_clear.objectives[1].progress == 1)
act(c, "getState")
assert(c.visible.outpost_clear.objectives[1].progress == 1)
world.PlanOutpostKills = 2
credit(b, "killed:OutpostPirate")
assert(a.tracked == "onboarding_raft" and b.visible.outpost_burn and c.visible.outpost_burn)
world.PlanOutpostBurns = 12
credit(c, "burned:VirusCrop", 12)
flag("PlanOutpostCleared", true)
assert(a.items.Log == 6 and a.items.Plastic == 6 and b.items.Log == 6 and b.items.Plastic == 6)
local late = join(4)
hook(late)
spear(late)
assert(not late.visible.outpost_clear and not late.visible.outpost_burn)
assert(g.GetQuestState(late).permanentlyCompleted.outpost_burn)
assert(late.items.Plank == 15 and not late.items.Log and not late.items.Plastic)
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
hook(saved)
assert(saved.visible[third] and not saved.visible[second])
saved.Backpack = { GetChildren = function() return {{Name = "Harpoon", IsA = function() return true end}} end }
act(saved, "getState")
assert(saved.visible[third].objectives[1].progress == 1)
credit(saved, "kill:ThrownHarpoonPirate")
assert(saved.visible.outpost_burn.objectives[1].progress == 7)
assert(not saved.items.Log and not saved.items.Plastic)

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
