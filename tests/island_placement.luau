local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, CF, Enum = R.Vector3, R.CFrame, R.Enum
local function section(path, first, last)
	local src = fs.readFile("src/" .. path .. ".lua")
	local i = assert(src:find(first, 1, true))
	return src:sub(i, assert(src:find(last, i, true)) - 1)
end
local world, globals = {}, {}
local env = {
	Vector3 = V, CFrame = CF, Enum = Enum, Color3 = R.Color3, _G = globals,
	workspace = world, Workspace = world, Transfer = require("../src/ReplicatedStorage/ItemTransfer"),
	HammerTabs = require("../src/ReplicatedStorage/HammerTabs"),
	RaycastParams = { new = function() return { AddToFilter = function(self, part) self.skip = part end } end },
	OverlapParams = { new = function() return {} end },
}
local function load(code) return luau.load(code, { environment = env })() end
local function defs(name) return load(fs.readFile("src/ReplicatedStorage/" .. name .. "Defs.lua")) end
local rig = defs("OilRig")
env.Defs = rig
local char = R.Instance.new("Model")
char.Parent = R.Instance.new("Folder")
local function child(class, name)
	local obj = R.Instance.new(class)
	obj.Name, obj.Parent = name, char
	return obj
end
local hum, root, hammer = child("Humanoid", "Humanoid"), child("Part", "HumanoidRootPart"), child("Tool", "Hammer")
hum.Health = 100
local player = { Character = char, GetAttribute = function() return false end }
env.game = { GetService = function() return { GetPlayers = function() return { player } end } end }
function world:GetAttribute(k) return k == env.HammerTabs.ISLAND end
local tile, grass = R.Instance.new("Part"), R.Instance.new("Part")
tile.Name, grass.Name = "Island_terrain_r1c2_003", "Grass"
local y, slope, water, occupied, missing, decor = 0, 0
function world:Raycast(origin, dir, params)
	assert(dir.Y < 0 and dir.X == 0 and dir.Z == 0 and params.FilterDescendantsInstances[1] == char)
	if missing then return nil end
	local h = y + (origin.X > 20 and slope or 0)
	if h > origin.Y or h < origin.Y + dir.Y then return nil end
	if decor and params.skip ~= grass then return { Instance = grass, Position = V.new(origin.X, h + 1, origin.Z) } end
	return { Instance = tile, Position = V.new(origin.X, h, origin.Z),
		Material = water and Enum.Material.Water or Enum.Material.Sand }
end
local wall = R.Instance.new("Part")
wall.Size, wall.CanCollide = V.new(8, 8, 8), true
function world:GetPartBoundsInBox() return occupied and { wall } or {} end
local server = "ServerScriptService/OilRigSystem.server"
load(section(server, "local waterRay =", "local function findTemplate"))
env.placement = globals.OilRigSpotOK
local template = {
	GetBoundingBox = function() return CF.new(0, 100, 0), V.new(16, 20, 12) end,
	GetPivot = function() return CF.new(0, 98, 0) end,
}
local paid = 0
globals.GetInventory = function() return { Log = 1000 } end
globals.RemoveResourceFromInventory = function() paid += 1 end
env.findTemplate = function() return template end
env.islandAt = function() return tile.Parent end
env.islandHostile = function() return false end
env.placeEvent = { FireClient = function() end }
local catalog = section("ServerScriptService/WorldEventSpawner.server", "local ISLAND_TEMPLATES =", "-- Дистанция для кнопки")
local islands = load(catalog .. "return ISLAND_TEMPLATES")
assert(#islands >= 26)
for _, name in { "OilRig", "Farm", "House" } do
	local d = defs(name)
	env.Defs = d
	env.RIG_COST_RES, env.RIG_COST, env.HOUSE_COST_RES, env.HOUSE_COST = "Log", 12, "Log", 20
	local path = "ServerScriptService/" .. name .. "System.server"
	local handler = load("return " .. section(path, "placeEvent.OnServerEvent:Connect(function(player, x", " = tpl:Clone()")
		:gsub("^placeEvent.OnServerEvent:Connect%(", ""):gsub("local %w+$", "") .. "return cf end")
	-- Геометрия макетная, без привязки к имени, высоте или пивоту конкретного острова.
	for i, spec in islands do
		local island = R.Instance.new("Model")
		island.Name, tile.Parent = spec.name, island
		y = (i - 12) * 50
		root.Position = V.new(0, y + 3, 0)
		for rot = 0, 3 do
			local before = paid
			local cf = assert(handler(player, 20, 6, rot), spec.name)
			assert(paid == before + 1 and math.abs(cf.Y - (y + 8 - d.SINK)) < 0.001)
			assert(cf.UpVector == V.yAxis and (cf.LookVector - CF.Angles(0, rot * math.pi / 2, 0).LookVector).Magnitude < 0.001)
		end
	end
	local function reject(...)
		local before = paid
		assert(not handler(player, ...) and paid == before)
	end
	for _, v in { 0/0, math.huge, -math.huge, "1", CF.new(0, 100, 0) } do
		reject(v, 6, 0)
		reject(20, v, 0)
		reject(20, 6, v)
	end
	reject(20, 6, 0.5)
	reject(20, 6, 4)
	reject(81, 0, 0)
	root.Position = V.new(0, y - 74, 0)
	reject(20, 6, 0)
	root.Position = V.new(0, y + 3, 0)
	hammer.Parent = nil
	reject(20, 6, 0)
	hammer.Parent, hammer.Name = char, "Axe"
	reject(20, 6, 0)
	hammer.Name, hum.Health = "Hammer", 0
	reject(20, 6, 0)
	hum.Health, water = 100, true
	reject(20, 6, 0)
	water, missing = false, true
	reject(20, 6, 0)
	missing, occupied = false, true
	reject(20, 6, 0)
	occupied, slope = false, 7
	reject(20, 6, 0)
	slope = 4
	if name == "Farm" then reject(20, 6, 0) else assert(handler(player, 20, 6, 0)) end
	slope, decor = 0, true
	assert(handler(player, 20, 6, 0))
	decor = false
end
print("OK island_placement", #islands, "шаблонов на имитации рельефа × 3 постройки × 4 поворота")
