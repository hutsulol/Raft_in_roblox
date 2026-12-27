-- Серверные события остроги, включая отложенный возврат после смены владельца.
local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local State = require("../src/ServerScriptService/HarpoonState")
local Use = require("../src/ServerScriptService/WeaponUse")
local Save = require("../src/ServerScriptService/ToolSave")
local V, C = R.Vector3, R.CFrame
local function event()
	local e = {}
	function e:Connect(fn)
		e.fire = fn
		return { Disconnect = function() e.fire = nil end }
	end
	return e
end
local function object(name)
	local o = { Name = name, attrs = {} }
	function o:GetAttribute(k) return self.attrs[k] end
	function o:SetAttribute(k, v) self.attrs[k] = v end
	function o:IsA(k) return k == "Tool" and self.Name == "Harpoon" or k == "Model" and self.Name == "Rig" end
	function o:FindFirstChild(k) return self[k] end
	function o:WaitForChild(k) return k end
	return o
end
local now, ping = 10, 0
local char, hum, tool = object("Rig"), { Health = 100 }, object("Harpoon")
char.HumanoidRootPart = { CFrame = C.identity, Position = V.zero, Parent = char }
char.ChildRemoved, char.FindFirstChildOfClass = event(), function() return hum end
char.Harpoon, tool.Parent = tool, char
local player = { Character = char, UserId = 1, GetNetworkPing = function() return ping end }
local players = { PlayerRemoving = event(), GetPlayers = function() return { player } end }
function players:GetPlayerFromCharacter(c) return c == char and player or nil end
local run, rs, world = { Heartbeat = event() }, object("RS"), object("World")
rs.Harpoon, rs.HarpoonAction, rs.WeaponMotionPlay = {}, { OnServerEvent = event() }, {}
local effects = {}
rs.HarpoonFX = { FireAllClients = function(_, what) table.insert(effects, what) end }
function world:GetServerTimeNow() return now end
local wall, target
function world:Raycast() return wall end
function world:GetPartBoundsInRadius() return target and {target} or {} end
local services = { Players = players, RunService = run, ReplicatedStorage = rs }
local delayed
local env = {
	game = { GetService = function(_, key) return services[key] end },
	workspace = world, script = { Parent = rs }, os = { clock = function() return now end },
	Vector3 = V, CFrame = C, Enum = { RaycastFilterType = { Exclude = 1 } },
	RaycastParams = { new = function() return {} end }, OverlapParams = { new = function() return {} end },
	task = {
		wait = function(t) now += t end,
		spawn = function(fn, s) delayed = function() fn(s) end end,
	},
}
local function load(path) return luau.load(fs.readFile("src/" .. path .. ".lua"), { environment = env })() end
local targets = load("ReplicatedStorage/CombatTargets")
local modules = {
	HarpoonState = State, WeaponUse = Use, CombatTargets = targets,
	HarpoonFlight = load("ReplicatedStorage/HarpoonFlight"), HarpoonModel = { NAME = "Harpoon" },
	WeaponMotion = { RELEASE = 0.12, STAB_HIT = 0.24 },
}
env.require = function(key) return assert(modules[key], key) end
local breaks = 0
Use.configure({
	ATTR_CUR = "Durability", ATTR_MAX = "MaxDurability",
	maxFor = function() return 20 end, costFor = function() return 1 end,
}, function(t) breaks += 1 t.Parent = nil end)
load("ServerScriptService/HarpoonSystem.server")
local function send(...) rs.HarpoonAction.OnServerEvent.fire(player, ...) end
local point = V.new(0, 0, -20)
send("throw", point)
send("draw")
send("throw", point)
assert(not tool.attrs.Durability and not char.attrs.HarpoonOut)
send("aim", false)
send("stab")
send("stab")
assert(tool.attrs.Durability == 19, "отклонённый укол не изнашивает оружие")

local function launch(elapsed)
	now += 1
	local before, start = tool.attrs.Durability, now
	send("draw")
	now += elapsed
	send("aim", true, 20)
	send("throw", point)
	send("aim", false)
	send("throw", point)
	send("stab")
	assert(now - start >= 0.419 and tool.attrs.Durability == before - 1)
	assert(char.attrs.HarpoonOut and not tool.attrs.Out and not char.attrs.HarpoonAim)
	assert(effects[#effects] == "fly" and State.active[player].phase == "fly")
end
local function returned()
	assert(not char.attrs.HarpoonOut and not State.active[player] and not char.ChildRemoved.fire)
	assert(effects[#effects] == "clear")
end
ping = 0.15
launch(0) -- оба пакета за один кадр, при RTT 300 мс
run.Heartbeat.fire(1.2)
local stale = delayed
char.Harpoon, tool.Parent = nil, {}
char.ChildRemoved.fire(tool)
returned()
players.PlayerRemoving.fire(player)
char.Harpoon, tool.Parent = tool, char
ping = 0
launch(0.5)
stale()
assert(char.attrs.HarpoonOut and effects[#effects] == "fly")
hum.Health = 0
run.Heartbeat.fire(0.01)
returned()
hum.Health = 100
launch(0.3)
players.PlayerRemoving.fire(player)
returned()
launch(0.3)
run.Heartbeat.fire(1.2)
delayed()
returned()
assert(effects[#effects - 1] == "back")

local npc, parent = object("Rig"), object("Rig")
local enemy = { MaxHealth = 500, Health = 500 }
function enemy:TakeDamage(n) self.Health -= n end
function npc:FindFirstChildWhichIsA() return enemy end
npc.Parent = parent
target = object("Head")
target.Parent, target.Position, target.CFrame = npc, V.new(0, 0, -2), C.identity
for _, attr in { "Friendly", "RaftFriendly" } do
	for _, model in { npc, parent } do
		model:SetAttribute(attr, true)
		assert(not targets.hostile(target))
		model:SetAttribute(attr, nil)
	end
end
assert(targets.isFriendly(char))
local block = object("Wall")
block.CFrame, block.IsDescendantOf = C.identity, function() return false end
wall = { Instance = block, Distance = 1, Normal = V.zAxis, Position = V.new(0, 0, -1) }
launch(0.5)
run.Heartbeat.fire(0.02)
delayed()
assert(enemy.Health == 500, "радиус у стены не должен захватить врага за ней")
wall = nil
for _, hp in { 499, 500, 501, 600 } do
	enemy.MaxHealth, enemy.Health = hp, 400
	launch(0.5)
	run.Heartbeat.fire(0.02)
	delayed()
	assert(enemy.Health == (hp <= 500 and 0 or 250))
end
tool.attrs.Durability = 1
launch(0.5)
assert(tool.Parent and not Save.keep(tool) and not Use.accept(tool))
run.Heartbeat.fire(0.02)
assert(enemy.Health == 100, "последний бросок должен попасть")
delayed()
returned()
assert(not tool.Parent and breaks == 1)

-- Один принятый замах, даже когда Activated не пришёл, а RemoteEvent повторился.
local axe = object("Axe")
axe.Parent, axe.attrs.Durability, player.Parent = char, 3, players
function axe:IsA(kind) return kind == "Tool" end
function char:FindFirstChildWhichIsA() return axe end
function npc:GetPivot() return C.new(target.Position) end
rs.AxeSwing = { OnServerEvent = event() }
modules.AxeTools = load("ReplicatedStorage/AxeTools")
env.task.delay = function(_, fn) delayed = fn end
local api, feedback, resources, quests = {}, 0, 0, 0
env._G = api
load("ServerScriptService/AxeCombat.server")
local swing = rs.AxeSwing.OnServerEvent.fire
for left = 2, 0, -1 do
	now += 1
	parent.attrs.Friendly = left == 2
	wall = left == 1 and { Instance = block } or nil
	swing(player, "AxeChop")
	swing(player, "AxeChop")
	assert(axe.attrs.Durability == left and axe.Parent)
	delayed()
	assert(enemy.Health == (left == 0 and 85 or 100))
end
assert(not axe.Parent and breaks == 2)
print("Weapon lifecycle OK")

-- Оба настоящих обработчика. В сеть уходит один замах с целью.
local tree = object("Tree")
tree.Parent, tree.attrs = world, { Choppable = true, TreeHealth = 5, DropPoolReady = true, DropLog = 5 }
function tree:IsA(k) return k == "Model" end
function tree:IsDescendantOf(root) return self.Parent == root end
function tree:GetPivot() return C.new(0, 0, -5) end
function tree:Destroy() self.Parent = nil end
env.typeof = function(v) return if v == tree then "Instance" else typeof(v) end
world.ChildAdded, world.GetChildren = event(), function() return {} end
local chop = { OnServerEvent = event(), FireClient = function(_, p, action, drops, hp)
	feedback += 1
	assert(p == player and action == "drops" and drops.Log == 1 and hp == 5 - feedback)
end }
env.Instance = { new = function(k) assert(k == "RemoteEvent") return chop end }
env.task.spawn = function() end
env.warn = error
modules.AssetFind, modules.GiveCraftedTool = { find = function() end }, {}
function rs:WaitForChild(k) return if k == "InventoryCraft" then { OnServerEvent = event() } else k end
function api.AddResourceToInventory(_, _, n) assert(axe.Parent) resources += n end
function api.OnQuestResource(_, _, n) quests += n end
load("ServerScriptService/StoneAxe.server")
assert(not chop.OnServerEvent.fire, "ChopTree не должен принимать удары")
target, ping = nil, 0.15
local sent = now
for i, name in { "Stone_Axe", "Fire_Axe" } do
	axe.Name, axe.Parent, axe.attrs.Durability = name, char, 1
	-- RTT 300 мс: замах и цель приходят одновременно.
	sent += 0.81
	now = sent + ping
	swing(player, "AxeChop", tree)
	swing(player, "AxeChop", tree)
	assert(axe.Parent and tree.attrs.TreeHealth == 6 - i)
	now += modules.AxeTools.HIT_DELAY
	delayed()
	assert(not axe.Parent and breaks == 2 + i)
	assert(feedback == i and resources == i and quests == i and tree.attrs.TreeHealth == 5 - i)
end
-- Боевой топор деревья не рубит, но замах и износ у него прежние.
axe.Name, axe.Parent, axe.attrs.Durability = "Axe", char, 5
now += 1
swing(player, "AxeChop", tree)
delayed()
assert(tree.attrs.TreeHealth == 3 and feedback == 2 and axe.attrs.Durability == 4)
axe.Name, tree.attrs.TreeHealth, axe.attrs.Durability = "Stone_Axe", 5, 2
now += 1
swing(player, "AxeChop", tree)
char.HumanoidRootPart.Position = V.new(50, 0, 0)
delayed()
assert(tree.attrs.TreeHealth == 5 and feedback == 2 and axe.attrs.Durability == 1)
print("OK рубка, повторы замаха, поломка и дальность в момент удара")
