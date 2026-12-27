-- One local beam, aimed by server time. No replicated movement or extra lights per frame.
local RS = game:GetService("ReplicatedStorage")
if require(RS:WaitForChild("BuildInfo")).isLobby() then return end
local player = game:GetService("Players").LocalPlayer
local run = game:GetService("RunService")

local function mount(island)
	if island.Name ~= "LightkeepIsle_SCENE" or not island:IsA("Model") then return end
	local tower = island:WaitForChild("Lighthouse", 12)
	local wreck = island:WaitForChild("Wreck", 12)
	if not tower or not wreck or island.Parent ~= workspace then return end
	local lamp = tower:WaitForChild("Lamp", 10)
	if not lamp or island.Parent ~= workspace then return end
	local from = Instance.new("Attachment", lamp)
	local to = Instance.new("Attachment", lamp)
	local shaft = Instance.new("Beam")
	shaft.Attachment0, shaft.Attachment1 = from, to
	shaft.Color = ColorSequence.new(Color3.fromRGB(255, 222, 146))
	shaft.Width0, shaft.Width1 = 2.4, 13
	shaft.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, .54), NumberSequenceKeypoint.new(.45, .87), NumberSequenceKeypoint.new(1, 1)
	})
	shaft.Segments, shaft.FaceCamera, shaft.LightEmission = 10, true, 1
	shaft.Enabled, shaft.Parent = false, lamp

	local marker = Instance.new("BillboardGui")
	marker.Name = "BeaconObjective"
	marker.Size = UDim2.fromOffset(180, 27)
	marker.StudsOffsetWorldSpace = Vector3.new(0, 3.75, 0)
	marker.AlwaysOnTop, marker.Enabled = true, false
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundColor3, text.BackgroundTransparency = Color3.fromRGB(15, 44, 71), .16
	text.TextColor3 = Color3.fromRGB(255, 225, 141)
	text.Font, text.TextSize = Enum.Font.GothamBold, 14
	text.Parent = marker
	Instance.new("UICorner", text).CornerRadius = UDim.new(0, 9)
	marker.Parent = tower
	local points = {wreck.CaseRim, tower.Socket, tower.Supplies.Latch}
	local hints = {"Линза в лодке", "Зажги маяк", "Ящик смотрителя"}
	local nextCheck, lit = 0, false
	local conn
	conn = run.Heartbeat:Connect(function(dt)
		nextCheck -= dt
		if nextCheck <= 0 then
			nextCheck = .15
			local stage = island:GetAttribute("LightkeepStage") or 0
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local camera = workspace.CurrentCamera
			lit = stage >= 2 and camera and (camera.CFrame.Position-lamp.Position).Magnitude < 520
			shaft.Enabled = lit == true
			local target = points[stage+1]
			local dist = root and target and (root.Position-target.Position).Magnitude
			local show = dist and dist > 8 and dist < 92 and root.Position.Y > (workspace:GetAttribute("WaterY") or 0)-1
			if show then
				marker.Adornee, text.Text = target, hints[stage+1]
			end
			marker.Enabled = show == true
		end
		if lit then
			local a = workspace:GetServerTimeNow() * .72
			local dir = lamp.CFrame:VectorToObjectSpace(Vector3.new(math.sin(a), -.085, math.cos(a)))
			from.Position, to.Position = dir * 3.7, dir * 126
		end
	end)
	island.AncestryChanged:Once(function() conn:Disconnect() end)
end
workspace.ChildAdded:Connect(mount)
for _, island in workspace:GetChildren() do task.spawn(mount, island) end
