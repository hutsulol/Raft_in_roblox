-- Imported PoisonStation_Connected / PoisonStation_Empty models bind automatically.
-- Renamed models opt in with CollectionService tag "PoisonStationVFX".
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local VFX = require(ReplicatedStorage:WaitForChild("PoisonStationVFX"))
local Assets = require(ReplicatedStorage.PoisonStationVFX.Assets)
task.spawn(function()
	-- Warm the shared atlases once; no per-station texture downloads or disk paths.
	pcall(function()
		game:GetService("ContentProvider"):PreloadAsync({Assets.Jet, Assets.Aura})
	end)
end)
local G = VFX.Geometry
local candidates, active, warnings = {}, {}, {}
local connections = {}

local function eligible(model)
	return model:IsA("Model") and (CollectionService:HasTag(model, G.Tag)
		or G.nameMatches(model.Name, "PoisonStation_Connected")
		or G.nameMatches(model.Name, "PoisonStation_Empty"))
end

local function register(model)
	if not eligible(model) then return end
	-- glTF imports can wrap the named root in another Model. Bind once, at the outer root.
	local ancestor = model.Parent
	while ancestor and ancestor ~= workspace do
		if eligible(ancestor) then model = ancestor end
		ancestor = ancestor.Parent
	end
	for existing, fx in pairs(active) do
		if existing ~= model and existing:IsDescendantOf(model) then
			fx:Destroy(); active[existing] = nil; candidates[existing] = nil
		end
	end
	candidates[model] = true
end

for _, item in ipairs(workspace:GetDescendants()) do if item:IsA("Model") then register(item) end end
for _, item in ipairs(CollectionService:GetTagged(G.Tag)) do if item:IsDescendantOf(workspace) then register(item) end end
table.insert(connections, workspace.DescendantAdded:Connect(function(item)
	if item:IsA("Model") then register(item) end
end))
table.insert(connections, CollectionService:GetInstanceAddedSignal(G.Tag):Connect(function(item)
	if item:IsDescendantOf(workspace) then register(item) end
end))
table.insert(connections, CollectionService:GetInstanceRemovedSignal(G.Tag):Connect(function(item)
	if not eligible(item) then
		if active[item] then active[item]:Destroy(); active[item] = nil end
		candidates[item] = nil
	end
end))

local discovery, elapsed = 1, 0
table.insert(connections, RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	discovery += dt
	if elapsed < 1 / 30 then return end
	local step = math.min(elapsed, 0.2)
	elapsed = 0
	local camera = workspace.CurrentCamera
	if discovery >= 1 then
		discovery = 0
		local nearby = {}
		for model in pairs(candidates) do
			if not model:IsDescendantOf(workspace) then
				if active[model] then active[model]:Destroy(); active[model] = nil end
				candidates[model], warnings[model] = nil, nil
			else
				local nested = false
				local parent = model.Parent
				while parent and parent ~= workspace do
					if candidates[parent] then nested = true; break end
					parent = parent.Parent
				end
				if not nested then
					local part = G.findPart(model, "Left_MetalCoupling_00")
					local distance = camera and part and (part.Position - camera.CFrame.Position).Magnitude or math.huge
					local range = model:GetAttribute("PoisonVFXDistance")
					range = type(range) == "number" and math.clamp(range, 20, 1500) or 240
					if distance < range then table.insert(nearby, { model = model, distance = distance }) end
				end
			end
		end
		table.sort(nearby, function(a, b) return a.distance < b.distance end)
		local wanted = {}
		for i = 1, math.min(4, #nearby) do
			local model = nearby[i].model
			wanted[model] = true
			if not active[model] then
				local refs = G.getReferences(model)
				if refs then
					local valid, reason = G.validate(refs)
					if valid then active[model] = VFX.new(model, refs)
					elseif not warnings[model] then warnings[model] = true; warn("[PoisonVFX] " .. model.Name .. ": " .. reason) end
				end
			end
		end
		for model, fx in pairs(active) do
			if not wanted[model] then fx:Destroy(); active[model] = nil end
		end
	end
	local now = workspace:GetServerTimeNow()
	for model, fx in pairs(active) do
		if not fx:step(step, now, camera) then fx:Destroy(); active[model] = nil end
	end
end))

script.Destroying:Connect(function()
	for _, connection in ipairs(connections) do connection:Disconnect() end
	for _, fx in pairs(active) do fx:Destroy() end
end)
