-- ./bin/lune.exe run tests/playtest_leftovers.luau
local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local function load(path, env)
	return luau.load(luau.compile(fs.readFile("src/" .. path .. ".lua")), {
		debugName = path, injectGlobals = true, environment = env or {},
	})()
end

-- Порядок важен: смерть может произойти прямо внутри TakeDamage.
local player, char, hits = {}, {}, {}
local hum = { Health = 10, Parent = char }
function hum:SetAttribute(key, value)
	assert(key == "DeathSource")
	self.source = value
end
function hum:TakeDamage(amount)
	if self.protected then return end
	self.Health = math.max(0, self.Health - amount)
	if self.Health == 0 then self.atDeath = self.source end
end
local event = {}
function event:FireClient(who, kind, source, target)
	assert(who == player and kind == "damage" and target == hum)
	table.insert(hits, source)
end
local services = {
	Players = { GetPlayerFromCharacter = function(_, c) assert(c == char) return player end },
	ReplicatedStorage = { FindFirstChild = function(_, key) assert(key == "HazardWarning") return event end },
}
local damage = load("ServerScriptService/DamageWithSource", {
	game = { GetService = function(_, name) return services[name] end },
})
damage(hum, 0.625, "голод")
damage(hum, 0.625, "жажда")
assert(hum.Health == 8.75 and not hum.source and table.concat(hits, ",") == "голод,жажда")
hum.protected = true
damage(hum, 10, "пиратский катер")
assert(not hum.source and #hits == 2 and hum.Health == 8.75)
hum.protected = false
damage(hum, 8.75, "ядовитая вода")
damage(hum, 1, "жажда")
assert(hum.atDeath == "ядовитая вода" and hum.source == hum.atDeath and #hits == 2)
print("OK урон, защита и причина смерти")

local armed = load("ServerScriptService/IslandWeapon")
local axes = load("ReplicatedStorage/AxeTools")
local bag, hand = rb.Instance.new("Backpack"), rb.Instance.new("Model")
player.Character = hand
function player:FindFirstChildOfClass(class) assert(class == "Backpack") return bag end
local tool = rb.Instance.new("Tool")
local function checkWeapon(name, parent, expected)
	tool.Name, tool.Parent = name, parent
	assert(armed(player, axes, { "Revolver", "Pirate_Gun" }) == expected, name)
end
checkWeapon("Hook", hand, false)
checkWeapon("Cannon", bag, false)
checkWeapon("Harpoon", hand, true)
checkWeapon("Harpoon", bag, true)
checkWeapon("Stone_Axe", hand, true)
checkWeapon("Revolver (6/18)", bag, true)
print("OK оружие в руках и рюкзаке")

-- Проверяем штатный проход StoneAxe по настоящему файлу растительности.
local island = rb.Instance.new("Model")
island.Name = "StartIsle_SCENE"
local plants = rb.deserializeModel(fs.readFile("src/ReplicatedStorage/StartIsle_SCENE/Vegetation.rbxm"))[1]
plants.Parent = island
local signal = { Connect = function() end }
local remote = { OnServerEvent = signal }
load("ServerScriptService/StoneAxe.server", {
	game = { GetService = function() return { WaitForChild = function() return remote end } end },
	script = { Parent = { WaitForChild = function() return remote end } },
	require = function() return {} end,
	Instance = { new = function(class) return if class == "RemoteEvent" then remote else rb.Instance.new(class) end },
	workspace = { ChildAdded = signal, GetChildren = function() return { island } end },
})
local count = 0
for _, plant in plants:GetChildren() do
	if plant.Name == "Palm Tree" then
		local palm = plant.PrimaryPart
		assert(plant:GetAttribute("Choppable") and plant:GetAttribute("TreeHealth") == 5)
		assert(palm.CanQuery and not palm.CanCollide)
		-- Lune округляет компоненты при записи свойства MeshPart.
		assert((palm.PivotOffset.Position - palm.GroundAnchor.CFrame.Position).Magnitude < 0.0001)
		count += 1
	else
		assert(not plant:GetAttribute("Choppable"))
	end
end
assert(count == 8, tostring(count))
print("OK пальмы острова", count)

local guard = load("ServerScriptService/RaftGrounding").underHull
local function trapped(below, depth, mask, swimming, step)
	local sample, stuck
	for i = 0, 8 do
		sample, stuck = guard(sample, i * 0.2, rb.Vector3.new(i * step, 0, 0), below, depth, mask, swimming)
		if i < 6 then assert(not stuck) end
	end
	return stuck, sample
end
local stuck, sample = trapped(3, 1, false, false, 0.05)
assert(stuck)
assert(not trapped(nil, 1, false, false, 0)) -- рядом с бортом или в проёме
assert(not trapped(-3, -4, false, false, 0)) -- на палубе
assert(not trapped(3, 1, true, false, 0)) -- маска
assert(not trapped(3, 1, false, true, 0)) -- свободно плывёт
assert(not trapped(5, 4, false, false, 0)) -- глубина
assert(not trapped(3, 1, false, false, 0.8)) -- проплывает мимо
local _, afterGap = guard(sample, 3, sample.offset, 3, 1, false, false)
assert(not afterGap)
print("OK застревание, проход мимо и ныряние")
