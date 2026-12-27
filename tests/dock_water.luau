local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local CF, V = R.CFrame, R.Vector3
local server = fs.readFile("src/ServerScriptService/BuildingSystem.server.server.lua")
local client = fs.readFile("src/StarterPlayerScripts/BuildingSystem.client.lua")
local function section(src, first, last)
	local i = assert(src:find(first, 1, true))
	return src:sub(i, assert(src:find(last, i, true)) - 1)
end
local grid = luau.load(fs.readFile("src/ReplicatedStorage/FishingSpotGrid.lua"), { environment = { CFrame = CF } })()
local yaw = 0.6
local rest = CF.Angles(0, yaw, math.pi / 2)
local primary = { CFrame = CF.new(60, 9, -42) * CF.Angles(0.13, 0, -0.07) * rest }
function primary:GetAttribute(k) return k == "RestCFrame" and rest or yaw end
local raft = { PrimaryPart = primary }
local globals, storage = {}, { FishingSpotGrid = grid }
local env = {
	_G = globals, GRID_SIZE = 10, FLOOR_FINE_X = 0, FLOOR_FINE_Z = 0, Vector3 = V,
	rs = storage, ReplicatedStorage = storage, require = function(m) return m end,
	raft = raft, getRaft = function() return raft end, getGridPhase = function() return 2, -3 end,
	deckCenterRestY = function() return 4 end, dockMetrics = function() return 0, 0, 0, 1, 0, 2 end,
	getFloorOffsets = function() return {} end, isFloorOccupied = function() return false end,
	isFloorAdjacent = function(_, x, z) return x == 1 and z == 2 end,
	AssetFind = { find = function() return {} end }, warn = function() end,
}
local checkServer = luau.load(section(server, "local function dockStep", "local function dockWorldCF")
	.. "return function(gx, gz, rot)\n" .. section(server, "local cells = dockCells(template,", "local _, dFloorH")
	.. "return true end", { environment = env })()
local checkClient = luau.load(section(client, "local function dockStep", "local function dockWorldCF")
	.. section(client, "local function dockPlacementOk", "-- ===================== Build Mode")
	.. "return dockPlacementOk", { environment = env })()
globals.BuildFishFrontBlocked = function(pos) return globals.FishingFrontReserved(pos) or globals.MerchantYachtBlocks(pos) end
for rot = 0, 3 do
	for _, kind in { "FishingFrontReserved", "MerchantYachtBlocks" } do
		for i = 0, 3 do
			local cell = V.new(12, 4, 17) + CF.Angles(0, rot * math.pi / 2, 0):VectorToWorldSpace(V.xAxis * (10 * i))
			local offset = CF.Angles(0, yaw, 0):VectorToWorldSpace(cell)
			local pos = primary.CFrame:PointToWorldSpace(rest:VectorToObjectSpace(offset))
			globals.FishingFrontReserved = function() return false end
			globals.MerchantYachtBlocks = function() return false end
			globals[kind] = function(p) return (p - pos).Magnitude < 0.001 end
			assert((checkServer(1, 2, rot) == true) == (i == 3), kind)
			assert(checkClient(1, 2, rot) == (i == 3), kind)
		end
	end
end
print("OK dock_water")
