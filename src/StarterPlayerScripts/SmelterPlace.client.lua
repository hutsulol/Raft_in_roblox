-- Local prompts can show the action for the item *this* player is holding.
-- The server checks the action, distance, selection and batch revision.
local RS = game:GetService("ReplicatedStorage")
local Collection = game:GetService("CollectionService")
local Input = game:GetService("UserInputService")
local Actions = game:GetService("ContextActionService")
local player = game:GetService("Players").LocalPlayer
local mouse = player:GetMouse()
local Smelt = require(RS:WaitForChild("Smelting"))
local remote = RS:WaitForChild("SmelterAction")
local stations = {}
local aim, ghost, source
local nextRequest = 0

local function request(st)
	if not st or not st.action or time() < nextRequest or player:GetAttribute("BackpackVisible") then return end
	nextRequest = time() + 0.26
	remote:FireServer(st.action, st.model, st.key, st.revision)
end

-- Heat stays on the visible surface. No glow through the stove or the raft.
local function heat(st, s, current, done)
	local hot = current and (done or s.fuel > 0)
	local mat = hot and Smelt.recipes[current]
	local target = mat and st.model:FindFirstChild(mat.layer .. (done and "_molten" or "_raw"))
	if not target then
		if st.heat then st.heat:Destroy() st.heat = nil end
		return
	end
	local light = st.heat
	if not light then
		light = Instance.new("Highlight")
		light.Name = "BowlHeat"
		light.DepthMode = Enum.HighlightDepthMode.Occluded
		light.OutlineColor = Color3.fromRGB(255,232,177)
		light.OutlineTransparency = 1
		light.Parent = st.body
		st.heat = light
	end
	light.Adornee = target
	local t = s[current]/mat.seconds
	if current == "Iron_Ore" then
		light.FillColor = Color3.fromRGB(244,72,20):Lerp(Color3.fromRGB(255,177,49),t)
		light.FillTransparency = 0.76 - 0.43*t
	else
		light.FillColor = if done then Color3.fromRGB(182,238,81) else Color3.fromRGB(245,190,45)
		light.FillTransparency = if done then 0.60 else 0.91 - 0.24*t
	end
end

local function update(st)
	local model = st.model
	local s = Smelt.restore(model)
	local held = player:GetAttribute("HeldCargo")
	local action, key = Smelt.action(s, held)
	local current, done = Smelt.current(s)
	heat(st,s,current,done)
	local fuel = ("%d/%d"):format(math.ceil(s.fuel / Smelt.logSeconds), Smelt.capacity)
	local status = "Плавильня  ·  Дрова " .. fuel
	if current and not done then
		local mat = Smelt.recipes[current]
		local left = math.ceil(mat.seconds - s[current])
		status = ("%s  ·  %d:%02d  ·  %s"):format(mat.name, math.floor(left/60), left%60,
			if s.fuel > 0 then "Дрова " .. fuel else "Нет дров")
	end
	st.action, st.key, st.revision = action, key, s.revision
	local prompt = st.prompt
	prompt.Enabled = action ~= nil
	if action then
		prompt.ObjectText = status
		prompt.ActionText = if action == "collect" then Smelt.recipes[key].take
			elseif action == "place" then Smelt.recipes[key].put else "Добавить бревно"
	end
	st.label.Text = if current then status else "Топка полна  ·  Выбери сырьё"
end

local function attach(model)
	if stations[model] then return end
	local body = model:WaitForChild("raft_smelter_body", 10)
	if not body or stations[model] or not Collection:HasTag(model, "RaftSmelter") then return end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "UseSmelter"
	prompt.KeyboardKeyCode = Enum.KeyCode.R
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.MaxActivationDistance = Smelt.reach
	prompt.RequiresLineOfSight = false
	prompt.UIOffset = Vector2.new(0, 139)
	local status = Instance.new("BillboardGui")
	status.Name = "SmelterStatus"
	status.Size = UDim2.fromOffset(228, 30)
	status.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	status.AlwaysOnTop = true
	status.MaxDistance = 35
	status.Enabled = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1,1)
	label.Font = Enum.Font.GothamMedium
	label.BackgroundColor3 = Color3.fromRGB(9,36,55)
	label.BackgroundTransparency = 0.16
	label.TextSize = 14
	label.TextColor3 = Color3.fromRGB(255,235,179)
	Instance.new("UICorner", label)
	label.Parent = status
	status.Parent = body
	local st = {model=model, body=body, prompt=prompt, status=status, label=label}
	stations[model] = st
	st.change = model.AttributeChanged:Connect(function(name)
		if name == "SmeltRevision" or name == "FireLeft" or name:find("Prog") or name:find("State") then
			update(st)
		end
	end)
	prompt.Triggered:Connect(function() request(st) end)
	update(st)
	prompt.Parent = body
end

Collection:GetInstanceAddedSignal("RaftSmelter"):Connect(attach)
Collection:GetInstanceRemovedSignal("RaftSmelter"):Connect(function(model)
	local st = stations[model]
	if not st then return end
	st.change:Disconnect()
	if st.heat then st.heat:Destroy() end
	st.prompt:Destroy()
	st.status:Destroy()
	stations[model] = nil
end)
for _, model in Collection:GetTagged("RaftSmelter") do task.spawn(attach, model) end
player:GetAttributeChangedSignal("HeldCargo"):Connect(function()
	for _, st in stations do update(st) end
end)

-- Only the actual bowl under the cursor accepts a click. No screen-space
-- radius or second button on mobile. R, touch and gamepad use the prompt.
local function pointed()
	if player:GetAttribute("BackpackVisible") then return end
	local part = mouse.Target
	local st = part and stations[part.Parent]
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if st and root and (root.Position - st.body.Position).Magnitude <= Smelt.reach then return st end
end

game:GetService("RunService").RenderStepped:Connect(function()
	local st = if next(stations) then pointed() else nil
	if aim and aim ~= st and aim.status.Parent then
		aim.status.Enabled = false
		if aim.heat then aim.heat.OutlineTransparency = 1 end
	end
	aim = st
	if st then st.status.Enabled = not st.action end
	local mat = st and Smelt.recipes[st.key]
	local raw = mat and st.action == "place" and st.model:FindFirstChild(mat.layer .. "_raw")
	if st and st.heat then st.heat.OutlineTransparency = if st.action == "collect" then 0.28 else 1 end
	if source ~= raw then
		if ghost then ghost:Destroy() ghost = nil end
		source = raw
		if raw then
			ghost = raw:Clone()
			for _, child in ghost:GetChildren() do
				if not child:IsA("SurfaceAppearance") then child:Destroy() end
			end
			ghost.Name = "BowlPreview"
			ghost.Anchored, ghost.CanCollide, ghost.CanTouch, ghost.CanQuery = true, false, false, false
			ghost.Transparency = 0.48
			ghost.Color = Color3.fromRGB(144,255,164)
			ghost.Parent = workspace
		end
	end
	if ghost then ghost.CFrame = raw.CFrame end
end)

Actions:BindActionAtPriority("SmelterClick", function(_, state)
	if state == Enum.UserInputState.Begin and not Input:GetFocusedTextBox()
		and Input:GetLastInputType() ~= Enum.UserInputType.Touch then
		local st = pointed()
		if st and (st.action == "place" or st.action == "collect") then
			request(st)
			return Enum.ContextActionResult.Sink
		end
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.ContextActionPriority.High.Value, Enum.UserInputType.MouseButton1)