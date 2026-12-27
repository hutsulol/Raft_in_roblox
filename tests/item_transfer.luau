-- Настоящие обработчики инвентаря и передачи на двух игроках без Roblox.
local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local Transfer = require("../src/ReplicatedStorage/ItemTransfer")
local function event()
	local e = {}
	function e:Connect(fn) self.fire = fn end
	return e
end
local objects = {}
local function object(class, name, parent)
	local o = { class = class, Name = name, Parent = parent, attrs = {} }
	function o:IsA(k) return k == self.class end
	function o:GetAttribute(k) return self.attrs[k] end
	function o:GetAttributes() return self.attrs end
	function o:SetAttribute(k, v) self.attrs[k] = v end
	function o:GetChildren()
		local children = {}
		for _, child in objects do
			if child.Parent == self then table.insert(children, child) end
		end
		return children
	end
	function o:FindFirstChild(k)
		for _, child in self:GetChildren() do if child.Name == k then return child end end
	end
	function o:FindFirstChildOfClass(k)
		for _, child in self:GetChildren() do if child:IsA(k) then return child end end
	end
	table.insert(objects, o)
	return o
end
local players = { PlayerAdded = event(), PlayerRemoving = event() }
local function player(name, x)
	local p = object("Player", name, players)
	p.DisplayName, p.attrs.RaftSaveApplied = name, true
	p.Character = object("Model", name, true)
	p.bag = object("Backpack", "Backpack", p)
	p.hum = object("Humanoid", "Humanoid", p.Character)
	p.hum.Health = 100
	p.root = object("Part", "HumanoidRootPart", p.Character)
	p.root.Position = R.Vector3.new(x, 0, 0)
	p.root.CFrame = R.CFrame.new(p.root.Position)
	return p
end
local a, b = player("А", 0), player("Б", 8)
function players:GetPlayers() return { a, b } end
function players:GetPlayerFromCharacter(c)
	for _, p in self:GetPlayers() do if p.Character == c then return p end end
end
local rs = object("ReplicatedStorage", "RS")
function rs:WaitForChild(k) return k end
local services = { Players = players, ReplicatedStorage = rs }
local api, layouts, updates, notices = {}, {}, {}, {}
function api.GetClientSlotLayout(p) return layouts[p] end
function api.SpawnResourceDrop() error("Переполнение при передаче") end
function api.NotifyPlayer(p, data) notices[p] = data end
local clock = 0
local env = {
	game = { GetService = function(_, k) return services[k] end, BindToClose = function() end },
	_G = api, task = { spawn = function() end }, Players = players, ReplicatedStorage = rs,
	require = function(k) assert(k == "ItemTransfer") return Transfer end,
	tick = function() return clock end, DROP_COOLDOWN = 0.3, lastDropTime = {},
	typeof = function(o) return type(o) == "table" and o.class and "Instance" or typeof(o) end,
	ItemNames = { lookup = function(name) return name end },
	Instance = { new = function(class)
		local e = object(class)
		e.OnServerEvent = event()
		function e:FireClient(p, inv, index) updates[p] = { inv.Log, index } end
		return e
	end },
}
local function source(scriptName)
	return fs.readFile("src/ServerScriptService/" .. scriptName .. ".server.lua")
end
luau.load(source("InventoryManager"), { environment = env })()
local drop = source("DropItem")
local beginDrop = luau.load(drop:sub(assert(drop:find("local function beginDrop", 1, true)),
	assert(drop:find("dropEvent.OnServerEvent", 1, true)) - 1) .. "return beginDrop", { environment = env })()
local hand = rs:FindFirstChild("HandOverItem").OnServerEvent.fire
local give = api.TransferHeldItem
local from, to = api.GetInventory(a), api.GetInventory(b)
local function slot(n) return { type = "resource", name = "Log", count = n } end
layouts[a] = { ["1"] = slot(7), ["2"] = slot(30) }
a.attrs.HeldCargo, a.attrs.HeldCargoSlot, from.Log = "Log", 1, 37
local function refused()
	assert(not give(a, b, "Log", 1))
	assert(from.Log == 37 and to.Log == 0 and a.attrs.HeldCargo == "Log")
end
for _, p in { a, b } do
	p.hum.Health = 0
	refused()
	p.hum.Health = 1
	p.Character.attrs.RescueState = "water"
	refused()
	p.Character.attrs.RescueState = nil
	p.Parent = nil
	refused()
	p.Parent = players
	p.attrs.RaftSaveApplied = nil
	refused()
	p.attrs.RaftSaveApplied = true
	p.attrs.LoadingGuestItems = true
	refused()
	p.attrs.LoadingGuestItems = nil
end
b.root.Position = R.Vector3.new(8.01, 0, 0)
refused()
b.root.Position = R.Vector3.new(8, 0, 0)
b.Team = "Другая"
refused()
b.Team = nil
assert(not give(a, a, "Log", 1) and not give(a, b, "Plastic", 1) and not give(a, b, "Log", 2))
for _, n in { 0, -1, 8, 31, 0/0, math.huge, 7.5, "7" } do
	layouts[a]["1"].count = n
	refused()
end
layouts[a]["1"].count = 7
-- Заняты все 13 слотов. Сфальсифицированная раскладка не увеличивает остаток.
to.Stone, to.Log = 360, 24
layouts[b] = { ["1"] = slot(1) }
assert(not give(a, b, "Log", 1) and from.Log == 37 and to.Log == 24)
to.Log, layouts[b]["1"].count = 23, 23
-- В один кадр первым может прийти любое действие.
assert(beginDrop(a))
hand(a, a.Character, b.Character, "Log", 1)
assert(from.Log == 37 and not notices[a])
clock += 1
hand(a, b.Character, b.Character, "Log", 1)
assert(from.Log == 37)
hand(a, a.Character, b.Character, "Log", 1)
assert(not beginDrop(a) and not give(a, b, "Log", 1))
assert(from.Log == 30 and to.Log == 30 and a.attrs.HeldCargo == nil)
assert(updates[a][2] == 1 and updates[b][1] == 30 and api.GetInventoryCapacity(b, "Log") == 0)
assert(notices[a].body == "Log ×7" and notices[b].body == notices[a].body)

local gun = object("Tool", "Pirate_Gun (3)", a.Character)
gun.CanBeDropped, gun.attrs.Durability, gun.attrs.Skin = true, 12, "Gold"
local ammo = object("IntValue", "Ammo", object("Folder", "Configs", gun))
ammo.Value = 3
local save = source("RaftSaveSystem")
local collect, state = luau.load(save:sub(assert(save:find("local lastToolsSnapshot", 1, true)),
	assert(save:find("local function watchToolsOf", 1, true)) - 1) .. "return collectToolData, collectToolState", {
	environment = {
		_G = api, script = { Parent = rs },
		require = function(k) assert(k == "ToolSave") return require("../src/ServerScriptService/ToolSave") end,
	},
})()
api.RefreshToolSnapshot(a)
assert(not give(a, b, gun)) -- нет свободного слота
to.Stone, layouts[b] = 0, nil
local duplicate = object("Tool", "PirateGun", b.bag)
assert(not give(a, b, gun) and not give(a, b, duplicate))
duplicate.Parent = nil
gun.CanBeDropped = false
assert(not give(a, b, gun))
gun.CanBeDropped = true
for _, key in { "QuestBound", "QuestItem", "NoDrop", "RelocateItem", "FoodResource", "BushSeedResource", "FromSeedBag", "StarterSalvage" } do
	gun.attrs[key] = true
	assert(not give(a, b, gun))
	gun.attrs[key] = nil
end
gun.attrs.Durability = 0
assert(not give(a, b, gun))
gun.attrs.Durability = 12
assert(gun.Parent == a.Character)
gun.Parent = a.bag
assert(not give(a, b, gun))
gun.Parent = a.Character
assert(give(a, b, gun) == gun.Name and not give(a, b, gun))
assert(gun.Parent == b.bag and ammo.Value == 3 and gun.attrs.Durability == 12 and gun.attrs.Skin == "Gold")
-- При мгновенном выходе уже нет ни персонажей, ни рюкзака. Снимки не
-- должны вернуть ствол прежнему хозяину или потерять патроны у нового.
local ca, cb = a.Character, b.Character
a.Character, b.Character, b.bag.Parent = nil, nil, nil
assert(#collect(a) == 0 and #state(a) == 0)
assert(collect(b)[1] == gun.Name and state(b)[1].cfg.Ammo == 3 and state(b)[1].attrs.Durability == 12)
a.Character, b.Character, b.bag.Parent = ca, cb, b

-- Локальная подсказка. Третий игрок упал рядом с живым адресатом.
local c = player("В", 3)
c.hum.Health, c.Character.attrs.RescueState = 0, "land"
local rescue = object("ProximityPrompt", "RescuePrompt", c.root)
rescue.Enabled, rescue.MaxActivationDistance = true, 9
function players:GetPlayers() return { a, b, c } end
players.LocalPlayer = a
local beat = event()
services.RunService = { Heartbeat = beat }
local equip = { busy = function() return false end, selectedStack = slot(30) }
api.InventorySlotData = { [2] = equip.selectedStack }
a.attrs.HeldCargo, a.attrs.HeldCargoSlot = "Log", 2
local sent
local remote = { FireServer = function(_, ...) sent = { ... } end }
function rs:WaitForChild(k) return if k == "HandOverItem" then remote elseif k == "OceanGear" then self else k end
local pad = false
env.require = function(k)
	if k == "GamepadInput" then return { active = function() return pad end } end
	return if k == "Equip" then equip else Transfer
end
env.Enum = { KeyCode = { G = "G", DPadRight = "DPadRight" } }
env.Instance.new = function(class)
	local e = object(class)
	e.Triggered = event()
	function e:Destroy() self.Parent = nil end
	return e
end
luau.load(fs.readFile("src/StarterPlayerScripts/HandOverItem.client.lua"), { environment = env })()
local function prompt()
	beat.fire(0.1)
	assert(not c.root:FindFirstChild("HandOverPrompt"))
	return b.root:FindFirstChild("HandOverPrompt")
end
assert(not prompt() and rescue.Enabled)
c.root.Position = R.Vector3.new(10, 0, 0)
local action = assert(prompt())
assert(action.ActionText == "Передать" and action.ClickablePrompt and action.GamepadKeyCode and action.KeyboardKeyCode)
api.DialoguePadFocus = function() return true end
pad = true
action.Triggered.fire()
assert(not sent)
pad = false
action.Triggered.fire()
assert(sent[1] == a.Character and sent[2] == b.Character and sent[3] == "Log" and sent[4] == 2 and not sent[5])
api.DialoguePadFocus = nil
sent = nil
b.Character.attrs.RescueState = "land"
action.Triggered.fire()
assert(not sent and not prompt())
b.Character.attrs.RescueState = nil
a.attrs.HeldCargo = nil
assert(not prompt())
players.PlayerRemoving.fire(a)
gun.Parent = b.Character
assert(not give(b, a, gun) and gun.Parent == b.Character)
print("Item transfer OK")
