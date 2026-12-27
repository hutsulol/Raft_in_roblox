-- Смерть и резервный респавн используют один и тот же экземпляр персонажа.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local Save = require("../src/ServerScriptService/ToolSave")
local function section(name, start, stop)
	local src = fs.readFile("src/ServerScriptService/" .. name .. ".server.lua")
	local first = assert(src:find(start, 1, true))
	return src:sub(first, assert(src:find(stop, first + 1, true)) - 1)
end
local flags = { TeamMaxPlayers = 2 }
local world = {}
function world:GetAttribute(k) return flags[k] end
function world:SetAttribute(k, v) flags[k] = v end
function world:GetServerTimeNow() return 100 end
local events, globals = {}, {}
local env = {
	Workspace = world, Players = { RespawnTime = 5 }, RunService = { IsStudio = function() return false end },
	remote = { FireAllClients = function(_, data) table.insert(events, data) end },
	task = { delay = function() end }, _G = globals,
	script = { Parent = { WaitForChild = function(_, key) return key end } },
	require = function(key) assert(key == "DeathOnce") return require("../src/ServerScriptService/DeathOnce") end,
}
local die = luau.load(section("DeathPenalty", "local CFG =", "local remote =")
	.. section("DeathPenalty", "local function attr", "local function countPlayers")
	.. section("DeathPenalty", "local function showDeath", "local function cancelPrompt")
	.. "return onDied", { environment = env })()
local player, char = { Name = "Игрок" }, {}
-- Корень исчез, а Humanoid остаётся ещё дольше двух секунд до LoadCharacter.
local pending, heartbeat
player.Character, player.Parent = char, true
char.Parent = true
function char:GetAttribute(k) return k == "RescueOn" end
local hum = { GetAttribute = function(_, k) return k == "DeathSource" and "пиратский катер" or nil end }
function char:FindFirstChildOfClass(k) return k == "Humanoid" and hum or nil end
local function other() return { FindFirstChildOfClass = function() return nil end } end
local body = { player = player, char = char, hum = hum, root = {}, state = "land" }
env.downed, env.final = { [player] = body }, {}
env.Run = { Heartbeat = { Connect = function(_, fn) heartbeat = fn end } }
env.Players.GetPlayers = function() return { player } end
env.anyRescuer = function() return true end
env.parts = function() return char, hum, nil end
env.release = function(s)
	assert(env.final[s.char])
	env.downed[s.player] = nil
end
globals.TeamDeath = die
env.task.delay = function(_, fn, p, c) pending = function() fn(p, c) end end
luau.load(section("RescueSystem", "local function current", "local function separate")
	.. section("RescueSystem", "local function chargeLife", "local function die")
	.. section("RescueSystem", "local lost =", "print(\"[Спасение] готово"), { environment = env })()
for _ = 1, 4 do heartbeat(1) end
assert(pending)
die(player, char) -- запоздалый Died
assert(flags.TeamLivesSpent == 1 and flags.TeamLives == 3 and #events == 1)
assert(events[1].source == "пиратский катер")
die(player, other())
assert(flags.TeamLivesSpent == 2 and #events == 2)
local fallback = pending
env.task.delay = function() end
flags.TeamLivesSpent, flags.TeamLivesBonus = 4, 1
globals.TeamLivesRestored()
assert(flags.TeamLives == 1 and #events == 2)
flags.TeamLivesBonus = 0
globals.TeamLivesRestored()
globals.TeamLivesRestored()
die(player, other())
assert(flags.TeamLivesSpent == 4 and flags.TeamLives == 0 and #events == 3)
assert(events[3].generation == 1 and events[3].deadline == 130)

local function tool(name, n)
	local t = { Name = name, attrs = { Durability = n } }
	function t:IsA(kind) return kind == "Tool" end
	function t:GetAttribute(k) return self.attrs[k] end
	function t:GetAttributes() return table.clone(self.attrs) end
	function t:SetAttribute(k, v) self.attrs[k] = v end
	function t:FindFirstChild() return nil end
	function t:Clone()
		local clone = tool(self.Name)
		clone.attrs = self:GetAttributes()
		table.insert(self.copies, clone)
		return clone
	end
	t.copies = {}
	return t
end
local backpack = { items = { tool("Harpoon", 100), tool("Harpoon", 100) } }
function backpack:GetChildren() return self.items end
function player:FindFirstChild() return backpack end
local serialize, apply = luau.load(section("RaftSaveSystem", "local function toolStateOf", "local lastToolsStateSnapshot")
	.. section("RaftSaveSystem", "local function applyToolState", "-- снимок обновляем")
	.. "return toolStateOf, applyToolState")()
local data = {
	tools = { "Machete", "Harpoon" },
	toolsState = {
		{ name = "Machete", attrs = { Durability = 12, Out = true } },
		{ name = "Harpoon", attrs = { Durability = 35, Out = true } },
	},
	slotLayout = {
		["19"] = { type = "tool", name = "Machete", toolName = "Machete", count = 1 },
		["3"] = { type = "tool", name = "Machete" },
		["7"] = { type = "resource", name = "Machete" },
	},
}
Save.migrate({})
Save.migrate(data)
Save.migrate(data)
assert(data.tools[1] == "Harpoon" and data.toolsState[1].name == "Harpoon")
assert(data.slotLayout["19"].name == "Harpoon" and data.slotLayout["19"].toolName == "Harpoon")
assert(data.slotLayout["3"].name == "Harpoon" and data.slotLayout["7"].name == "Machete")
assert(apply(player, data.toolsState) == 2)
local spear = backpack.items[1]
assert(spear.attrs.Durability == 12 and backpack.items[2].attrs.Durability == 35)
assert(not spear.attrs.Out and not backpack.items[2].attrs.Out)
spear.attrs.Out = true
assert(not serialize(spear).attrs.Out and serialize(spear).attrs.Durability == 12)

local gear = { cleared = 0 }
function gear:ClearAllChildren() self.cleared += 1 end
function player:FindFirstChildOfClass(k) return k == "StarterGear" and gear or backpack end
player.Character, player.Parent = char, true
function char:GetChildren() return { spear } end
function char:FindFirstChildOfClass() return nil end
local axe, broken = tool("Axe", 5), tool("Harpoon", 0)
backpack.items = { axe, broken }
env.StarterPack = { GetChildren = function() return {} end }
luau.load(section("KeepToolsOnDeath", "local LOG_TAG", "local function watch(player)"), { environment = env })()
function player:LoadCharacter()
	assert(gear.cleared == 1 and axe.copies[1].Parent == gear and spear.copies[1].Parent == gear)
	assert(not spear.copies[1].attrs.Out and #broken.copies == 0)
end
fallback()
globals.SnapshotDeathTools(player, char)
assert(gear.cleared == 1 and #axe.copies == 1 and #spear.copies == 1)

-- Прерывание лечения. Шаг физики здесь заменён явной сменой сборки.
local R = require("@lune/roblox")
local deck = { AssemblyLinearVelocity = R.Vector3.zero }
deck.AssemblyRootPart = deck
local raft = { PrimaryPart = deck }
local bed = { Parent = raft, AssemblyRootPart = deck, CFrame = R.CFrame.identity, Size = R.Vector3.new(4, 1, 2) }
function bed:IsA(kind) return kind == "BasePart" end
function bed:GetAttribute() return self.broken end
function world:FindFirstChild() return raft end
local carrier = { player = { Name = "Друг", Parent = true, Character = char }, char = char,
	root = { Parent = char }, hum = { Parent = char } }
local root = { Parent = char, Position = R.Vector3.zero, CFrame = R.CFrame.identity }
local elapsed, resting, revived, interrupt
env.workspace, env.Vector3, env.CFrame = world, R.Vector3, R.CFrame
env.BED_TIME, env.REVIVE_HEALTH = 2.5, 0.4
env.parts = function() return char, hum, root end
env.healthy = function() return true end
env.letGo = function(s) s.carrier = nil end
env.setState = function(s, state) s.state = state end
env.rest = function(s)
	assert(not s.weld and not s.busy and s.left == 17)
	resting = true
end
env.release = function(s) assert(not s.weld and elapsed >= 2.5) revived = true end
env.refresh = function() end
env.Enum = { HumanoidStateType = { GettingUp = 1 } }
env.Instance = { new = function()
	return { Enabled = true, Destroy = function(self) self.Parent = nil end }
end }
env.os = { clock = function() return elapsed end }
env.task.wait = function()
	elapsed += 0.25
	root.AssemblyRootPart = body.weld and deck or root
	if elapsed == 1 then interrupt() end
end
local revive = luau.load(section("RescueSystem", "local function detach", "local function setState")
	.. section("RescueSystem", "local function bedSpot", "local function fall")
	.. "return revive", { environment = env })()
hum.MaxHealth, hum.ChangeState = 100, function() end
for _, cause in { "Broken", "removed", "weld", "support", "ok" } do
	bed.Parent, bed.broken, bed.AssemblyRootPart = raft, false, deck
	env.downed[player], body.carrier, body.root = body, carrier, root
	body.left, body.prompt, body.weld = 17, {}, env.Instance.new()
	elapsed, hum.Health, resting, revived = 0, 0, false, false
	interrupt = function()
		if cause == "Broken" then bed.broken = true
		elseif cause == "removed" then bed.Parent = nil
		elseif cause == "weld" then body.weld:Destroy()
		elseif cause == "support" then bed.AssemblyRootPart = bed end
	end
	revive(body, bed)
	assert(revived == (cause == "ok") and resting ~= revived)
	assert(hum.Health == (revived and 40 or 0))
end
print("Rescue and save OK")
