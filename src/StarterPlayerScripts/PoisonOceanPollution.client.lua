local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Field = require(ReplicatedStorage:WaitForChild("PoisonPollutionField"))
local G = require(ReplicatedStorage:WaitForChild("PoisonStationVFX"):WaitForChild("Geometry"))
task.spawn(function()
	pcall(function() game:GetService("ContentProvider"):PreloadAsync({Field.Texture}) end)
end)
local active, candidates = {}, {}
local function register(item)
	if item:IsA("Model") and (item:GetAttribute("PoisonPollutionVersion") == 1
		or G.nameMatches(item.Name, "PoisonStation_Connected")) then candidates[item] = true end
end
for _, item in ipairs(workspace:GetDescendants()) do register(item) end
local added = workspace.DescendantAdded:Connect(register)
local discovery, elapsed = 1, 0
local heartbeat = RunService.Heartbeat:Connect(function(dt)
	discovery += dt;elapsed += dt
	local camera = workspace.CurrentCamera
	if discovery >= 1 then
		discovery = 0
		local near = {}
		for model in pairs(candidates) do
			if not model:IsDescendantOf(workspace) then candidates[model] = nil
			elseif model:GetAttribute("PoisonPollutionVersion") == 1 then
				local part = G.findPart(model, "Left_MetalCoupling_00")
				local distance = camera and part and (part.Position - camera.CFrame.Position).Magnitude or math.huge
				if distance < 650 then table.insert(near, { model = model, distance = distance }) end
			end
		end
		table.sort(near, function(a, b) return a.distance < b.distance end)
		local wanted = {}
		for i = 1, math.min(2, #near) do
			local model = near[i].model;wanted[model] = true
			if not active[model] then
				local refs = G.getReferences(model)
				if refs and G.validate(refs) then active[model] = Field.new(model, refs) end
			end
		end
		for model, effect in pairs(active) do
			if not wanted[model] then effect:Destroy();active[model] = nil end
		end
	end
	if elapsed < 0.1 then return end
	local step = math.min(elapsed, 0.3);elapsed = 0
	local now = workspace:GetServerTimeNow()
	for model, effect in pairs(active) do
		if not effect:step(step, now, camera) then effect:Destroy();active[model] = nil end
	end
end)
script.Destroying:Connect(function()
	added:Disconnect();heartbeat:Disconnect()
	for _, effect in pairs(active) do effect:Destroy() end
end)
