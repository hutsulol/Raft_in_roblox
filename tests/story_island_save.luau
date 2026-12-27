local R = require("@lune/roblox")
local Mock = require("./save_mock")
local Save = require("../src/ServerScriptService/StoryIslandSave")
local State = require("../src/ReplicatedStorage/PoisonStationState")
local function island(name)
	local m = R.Instance.new("Model")
	m.Name = name
	local root = R.Instance.new("Part")
	root.CFrame, root.Name, root.Parent = R.CFrame.identity, "Root", m
	m.PrimaryPart = root
	return m
end

local start = island("StartIsle_SCENE")
local station = R.Instance.new("Model")
station:SetAttribute("PoisonMechanicsVersion", 1)
station.Parent = start
Save.apply(start, { stationDisabled = true })
assert(station:GetAttribute("PoisonStationDisabled") and station:GetAttribute("PoisonFlowEnabled") == false)
assert(State.new(station, 1):step(50) == "Disabled")
local ws = {GetAttribute = function() return true end}
local shutdown = Mock.run({workspace = ws}, Mock.section("PoisonStationOperation", "local function restoreShutdown", "local function bind")
	.. "return restoreShutdown")
station:SetAttribute("PoisonStationDisabled", nil)
shutdown(station)
assert(station:GetAttribute("PoisonStationDisabled"))
local other = island("Other")
station.Parent = other
station:SetAttribute("PoisonStationDisabled", nil)
shutdown(station)
assert(not station:GetAttribute("PoisonStationDisabled"))

local function field(order, opts)
	local m = island("OutpostIsle_SCENE")
	local crops = {}
	for _, i in ipairs(order) do
		local crop = R.Instance.new("Part")
		crop.Name, crop.Position, crop.Parent = "Virus_crop_sm", R.Vector3.new(i, 2, 0), m
		crops[i] = crop
	end
	for _, crop in ipairs(Save.apply(m, opts)) do crop:Destroy() end
	assert(m:GetAttribute("OutpostCropTotal") == 4)
	return m, crops
end
local m, crops = field({3, 1, 4, 2}, {})
local world = R.Instance.new("Folder")
local env = {Workspace = world, Players = {GetPlayers = function() return {} end},
	_G = {}, task = {spawn = function() end}, burning = {}, markActor = function() end,
	CROP_NAME = "Virus_crop_sm", isFreeBurn = function() return false end}
local burn = Mock.run(env, Mock.section("TerraceIsland", "local function burnOut", "local function ignite")
	.. "return burnOut")
burn(crops[3], nil)
burn(crops[1], nil)
local opts = {burntCrops = m:GetAttribute("BurntCrops"), burns = world:GetAttribute("PlanOutpostBurns")}
assert(opts.burns == 2)
local restored, after = field({4, 2, 1, 3}, opts)
assert(not after[1].Parent and not after[3].Parent and after[2].Parent and after[4].Parent)
burn(after[4], nil)
local _, again = field({1, 2, 3, 4}, {burntCrops = restored:GetAttribute("BurntCrops")})
assert(not again[4].Parent and again[2].Parent and world:GetAttribute("PlanOutpostBurns") == 3)
local legacy = field({4, 2, 1, 3}, {burns = 2})
assert(#legacy:GetChildren() == 3)
print("OK story_island_save")
