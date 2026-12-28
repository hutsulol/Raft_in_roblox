-- Included only in the local preview. The standard place uses the normal spawn rotation.
if not game:GetService("RunService"):IsStudio() then return end
local players = game:GetService("Players")
local function ready()
	local raft = workspace:FindFirstChild("Raft")
	local player = players:GetPlayers()[1]
	local ch = player and player.Character
	return typeof(_G.SpawnIsland) == "function" and typeof(workspace:GetAttribute("WaterY")) == "number"
		and ch and ch:FindFirstChild("HumanoidRootPart") and raft and raft.PrimaryPart
end
local root
repeat
	task.wait(.25)
	root = ready()
until root
local origin = _G.GetRaftCenter and _G.GetRaftCenter() or root.Position
local sea = Vector3.new(origin.X, workspace:GetAttribute("WaterY"), origin.Z)
local yaw = root:GetAttribute("RestYaw")
local front = if yaw then Vector3.new(-math.sin(yaw), 0, -math.cos(yaw)) else root.CFrame.LookVector * Vector3.new(1,0,1)
if front.Magnitude < .01 then front = Vector3.new(0,0,-1) end
front = front.Unit
local right = front:Cross(Vector3.yAxis)
-- Keep a clear sailing lane, with the two sets of islands in separate local demos.
local course = if script:GetAttribute("PirateCoasts") then {
    {"FangsIsle_SCENE", -173, 195},
    {"NeckIsle_SCENE", 186, 267},
    {"JawsIsle_SCENE", -174, 551},
    {"MangoBowlIsle_SCENE", 186, 658},
    {"EbbIsle_SCENE", -200, 930},
} else {
    { "SistersIsle_SCENE", -85, 108 },
    { "BreachIsle_SCENE", 122, 176 },
    { "HighwaterIsle_SCENE", -156, 367 },
}
for _, entry in course do
	local pos = sea + front * entry[3] + right * entry[2]
	local cf = CFrame.lookAt(pos, pos + (pos-sea).Unit)
	-- opts.test would remove the previous island on every call.
	local ok, why = _G.SpawnIsland({name=entry[1], cframe=cf, attrs={TestSpawn=true}})
	if not ok then warn("[Island preview]", entry[1], why) end
	task.wait(.35)
end
