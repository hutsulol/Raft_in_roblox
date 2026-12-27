-- The server owns shutdown, contents and operating state. No client remote can restart it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local State = require(ReplicatedStorage:WaitForChild("PoisonStationState"))
local PollutionClock = require(ReplicatedStorage:WaitForChild("PoisonPollutionClock"))
-- второй способ остановить станцию — взорвать (пушки / ручная пушка / револьвер)
local StationWreck = require(script.Parent:WaitForChild("PoisonStationWreck"))
local active = {}

local function bind(model)
	if not model:IsA("Model") or model:GetAttribute("PoisonMechanicsVersion") ~= 1 or active[model] then return end
	local prompt = model:FindFirstChild("DisableStation", true)
	if not prompt or not prompt:IsA("ProximityPrompt") then return end
	local control = State.new(model, workspace:GetServerTimeNow())
	local pollution = PollutionClock.new(model, workspace:GetServerTimeNow())
	local connection = prompt.Triggered:Connect(function(player)
		if not prompt.Enabled or not model:IsDescendantOf(workspace) then return end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local anchor = prompt.Parent
		if not humanoid or humanoid.Health <= 0 or not root or not anchor or not anchor:IsA("Attachment") then return end
		if (root.Position - anchor.WorldPosition).Magnitude > prompt.MaxActivationDistance + 1 then return end
		local now = workspace:GetServerTimeNow()
		if control:disable(player.UserId, now) then prompt.Enabled = false;pollution:update(false, now) end
	end)
	active[model] = { control = control, pollution = pollution, prompt = prompt, connection = connection }
	StationWreck.attach(model)
end

local function scan()
	-- По тегу, а не обходом всего Workspace: в игре в нём десятки тысяч объектов.
	for _, model in ipairs(game:GetService("CollectionService"):GetTagged("PoisonStationVFX")) do
		if model:IsDescendantOf(workspace) then bind(model) end
	end
end
scan()
local discovery, elapsed = 0, 0
local heartbeat = RunService.Heartbeat:Connect(function(dt)
	discovery += dt; elapsed += dt
	if discovery >= 2 then discovery = 0; scan() end
	if elapsed < 0.1 then return end
	elapsed = 0
	local now = workspace:GetServerTimeNow()
	for model, entry in pairs(active) do
		if not model:IsDescendantOf(workspace) then
			entry.pollution:update(false, now)
			entry.connection:Disconnect(); active[model] = nil
		else
			local state = entry.control:step(now)
			entry.pollution:update(state == "Cooking" and model:GetAttribute("PoisonFlowEnabled") ~= false, now)
			entry.prompt.Enabled = state == "Cooking" or state == "Closing"
			entry.prompt.ObjectText = state == "Closing" and "Подготовка смеси" or "Ядовитая станция"
		end
	end
end)
script.Destroying:Connect(function()
	heartbeat:Disconnect()
	for _, entry in pairs(active) do
		entry.pollution:update(false, workspace:GetServerTimeNow())
		entry.connection:Disconnect()
	end
end)
