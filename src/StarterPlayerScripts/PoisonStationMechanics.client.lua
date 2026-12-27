local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Mechanics = require(ReplicatedStorage:WaitForChild("PoisonStationMechanics"))
local G = require(ReplicatedStorage:WaitForChild("PoisonStationVFX"):WaitForChild("Geometry"))
local active = {}
local discovery, elapsed = 1, 0
local heartbeat = RunService.Heartbeat:Connect(function(dt)
	discovery += dt; elapsed += dt
	if discovery >= 1 then
		discovery = 0
		-- По тегу, а не обходом всего Workspace: в игре в нём десятки тысяч объектов.
		for _, model in ipairs(game:GetService("CollectionService"):GetTagged(G.Tag)) do
			if model:IsDescendantOf(workspace) and model:GetAttribute("PoisonMechanicsVersion") == 1 and not active[model] then
				local refs = G.getReferences(model)
				if refs and G.validate(refs) then active[model] = Mechanics.new(model, refs) end
			end
		end
	end
	if elapsed < 1 / 30 then return end
	local step = math.min(elapsed, 0.2); elapsed = 0
	local now = workspace:GetServerTimeNow()
	for model, mechanism in pairs(active) do
		if not mechanism:step(step, now) then active[model] = nil end
	end
end)
script.Destroying:Connect(function() heartbeat:Disconnect(); table.clear(active) end)
