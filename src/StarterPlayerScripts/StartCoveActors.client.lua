local Animation = require(game:GetService("ReplicatedStorage"):WaitForChild("StartCoveActorAnimation"))
local Assets = game:GetService("ReplicatedStorage"):WaitForChild("StartCoveCharacterAssets")
local FaceModules = {
	Pirate = require(Assets:WaitForChild("PirateFace")),
	Captive = require(Assets:WaitForChild("PrisonerFace")),
}
local RunService = game:GetService("RunService")
local active = {}
local elapsed, discovery = 0, 1
local connection = RunService.PreSimulation:Connect(function(dt)
	elapsed += dt;discovery += dt
	if discovery >= 1 then
		discovery = 0
		local folder = workspace:FindFirstChild("StartCoveActors")
		if folder then
			for _, model in ipairs(folder:GetChildren()) do
				if model:IsA("Model") and model:GetAttribute("CoveActorRole") and not active[model] then
					local rig = Animation.bind(model)
					if rig and model:FindFirstChild("FaceCarrier") then
						rig.faceModule = FaceModules[rig.role]
						rig.face = rig.faceModule.Face(model.Head, { Adornee = model.FaceCarrier, Emotion = model:GetAttribute("FaceEmotion") })
						active[model] = rig
					end
				end
			end
		end
	end
	if elapsed < 1 / 30 then return end
	elapsed = 0
	local now = workspace:GetServerTimeNow()
	for model, rig in pairs(active) do
		if not model:IsDescendantOf(workspace) then active[model] = nil
		elseif model.PrimaryPart then
			local camera = workspace.CurrentCamera
			if not camera or (camera.CFrame.Position - model.PrimaryPart.Position).Magnitude < 180 then
				Animation.apply(rig, now + (model:GetAttribute("ActorPhase") or 0))
				if model:GetAttribute("ActorAnimationEnabled") ~= false then
					rig.faceModule.Expression(rig.face, model:GetAttribute("FaceEmotion") or (rig.role == "Pirate" and "Focused" or "Worried"), now, false)
				end
			end
		end
	end
end)
script.Destroying:Connect(function() connection:Disconnect();table.clear(active) end)
