local RS = game:GetService("ReplicatedStorage")
if require(RS:WaitForChild("BuildInfo")).isLobby() then return end
local player = game:GetService("Players").LocalPlayer
local mouse = player:GetMouse()
local input = game:GetService("UserInputService")
local sound = game:GetService("SoundService")
local gamepad = require(RS:WaitForChild("GamepadInput"))
local touch = require(RS:WaitForChild("HudScale")).Place
local check = require(RS:WaitForChild("PlaceCheck"))
local bricks = require(RS:WaitForChild("Bricks"))
local action = RS:WaitForChild("WetBrickAction")
local raft = workspace:WaitForChild("Raft")
local deck = raft:WaitForChild("OceanDeck")
local ghost, target, step
local turn = 0
local nextClick = 0
local ray = RaycastParams.new()
ray.IgnoreWater = true

local function update()
	target = nil
	local ch = player.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart")
	local aim = touch.ray(mouse)
	if not root or not aim or (_G.IsInventoryOpen and _G.IsInventoryOpen()) then
		ghost.Parent = nil
		return
	end
	ray.FilterDescendantsInstances = {ch, ghost}
	local hit = workspace:Raycast(aim.Origin, aim.Direction*200, ray)
	if not hit or not hit.Instance:IsDescendantOf(raft) then
		hit = workspace:Spherecast(aim.Origin,.13,aim.Direction*200,ray)
	end
	if not hit or not check.isFloorPart(hit.Instance,raft) then ghost.Parent=nil return end
	local pose = bricks.pose(raft,hit.Position,turn,root)
	if not pose then ghost.Parent=nil return end
	touch.setHit(hit.Position)
	ghost:PivotTo(pose)
	ghost.Parent = workspace
	local valid = not check.blocked(ghost,raft)
	if valid then target = deck.CFrame:PointToObjectSpace(hit.Position) end
	for _,p in ghost:GetChildren() do
		p.Color = if valid then Color3.fromRGB(98,235,151) else Color3.fromRGB(245,99,70)
	end
end

local function place()
	if not ghost or os.clock()<nextClick then return end
	update()
	if target then
		nextClick = os.clock()+.22
		action:FireServer("placeWetBrick",target,turn)
	end
end
local function rotate() turn = (turn+1)%4 end
local function sync()
	if player:GetAttribute("HeldCargo")=="Wet_Brick" then
		if ghost then return end
		turn = 0
		ghost = bricks.model(false)
		ghost.Name = "WetBrickGhost"
		ghost:SetAttribute("PlacementGhost",true)
		for _,p in ghost:GetChildren() do
			p.CanQuery,p.CastShadow,p.Transparency = false,false,.42
		end
		touch.begin({confirm=place,rotate=rotate,ignore=function() return ghost end,label="Положить"})
		step = game:GetService("RunService").RenderStepped:Connect(update)
	elseif ghost then
		step:Disconnect()
		ghost:Destroy()
		ghost,target,step = nil,nil,nil
		touch.finish()
	end
end
player:GetAttributeChangedSignal("HeldCargo"):Connect(sync)
sync()
gamepad.onPrimary(mouse,function()
	if not touch.isPhone() then place() end
end)
input.InputBegan:Connect(function(key,processed)
	if ghost and not processed and gamepad.isKey(key,Enum.KeyCode.R) then rotate() end
end)
action.OnClientEvent:Connect(function(msg)
	if msg~="placed" then return end
	local sounds = sound:FindFirstChild("Building",true)
	local clip = sounds and sounds:FindFirstChild("Place_Block")
	if clip then clip:Play() end
end)