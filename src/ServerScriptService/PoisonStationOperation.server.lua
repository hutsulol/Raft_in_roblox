-- The server owns shutdown, contents and operating state. No client remote can restart it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local State = require(ReplicatedStorage:WaitForChild("PoisonStationState"))
local PollutionClock = require(ReplicatedStorage:WaitForChild("PoisonPollutionClock"))
-- второй способ остановить станцию — взорвать (пушки / ручная пушка / револьвер)
local StationWreck = require(script.Parent:WaitForChild("PoisonStationWreck"))
local active = {}

local function restoreShutdown(model)
	if workspace:GetAttribute("PlanStationDone") and not model:GetAttribute("PoisonStationDisabled")
		and model:FindFirstAncestor("StartIsle_SCENE") then
		model:SetAttribute("PoisonStationDisabled", true)
		model:SetAttribute("PoisonFlowEnabled", false)
	end
end

local function bind(model)
	if not model:IsA("Model") or model:GetAttribute("PoisonMechanicsVersion") ~= 1 or active[model] then return end
	local prompt = model:FindFirstChild("DisableStation", true)
	if not prompt or not prompt:IsA("ProximityPrompt") then return end
	restoreShutdown(model)
	local control = State.new(model, workspace:GetServerTimeNow())
	if model:GetAttribute("PoisonStationDisabled") then prompt.Enabled = false end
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

workspace:GetAttributeChangedSignal("PlanStationDone"):Connect(function()
	for model in pairs(active) do restoreShutdown(model) end
end)

local function scan()
	-- По тегу, а не обходом всего Workspace: в игре в нём десятки тысяч объектов.
	for _, model in ipairs(game:GetService("CollectionService"):GetTagged("PoisonStationVFX")) do
		if model:IsDescendantOf(workspace) then bind(model) end
	end
	-- В старой сборке остров может прийти без рабочей станции. Не зовём
	-- игрока к отсутствующему клапану. Оба способа остановки ставят один флаг.
	if workspace:GetAttribute("PlanStationDone") then return end
	local island = workspace:FindFirstChild("StartIsle_SCENE")
	if island and workspace:GetAttribute("PoisonCoveScene") then
		local ready = false
		for model, entry in pairs(active) do
			if not model:IsDescendantOf(island) then continue end
			if model:GetAttribute("PoisonStationDisabled") then
				local players = game:GetService("Players")
				local actor = players:GetPlayerByUserId(model:GetAttribute("PoisonDisabledByUserId") or 0)
					or players:GetPlayers()[1]
				if actor and _G.OnQuestEvent then pcall(_G.OnQuestEvent, actor, "disabled:PoisonStation", 1) end
				workspace:SetAttribute("PlanStationDone", true)
				return
			end
			local anchor = entry.prompt.Parent
			if anchor and anchor:IsA("Attachment") and entry.prompt:IsDescendantOf(model)
				and State.hasContents(model) then ready = true end
		end
		workspace:SetAttribute("PlanStationReady", ready)
	elseif not workspace:GetAttribute("PlanStationMissing") then
		workspace:SetAttribute("PlanStationReady", nil)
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
