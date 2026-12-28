local Rescue = {range = 20, hold = 1.8}
function Rescue.valid(c, player)
	local b, char = c.boat, player.Character
	if not player.Parent or not char or char:GetAttribute("RescueState") or not player:GetAttribute("RaftSaveApplied") then return false end
	if b.civilian ~= c or c.freed or c.fall or c.dead or c.hum.Health <= 0 or not c.model.Parent then return false end
	if not b.folder.Parent or b.phase ~= "DERELICT" or b.sinking or b:aliveCrew() > 0 then return false end
	if b.damage and b.damage.depth > 1.5 then return false end
	local hum, root = char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart")
	return hum and hum.Health > 0 and root and (root.Position-c.rig.hrp.Position).Magnitude <= Rescue.range
end

function Rescue.begin(c, player, t)
	if not Rescue.valid(c,player) then return end
	c.holds = c.holds or {}
	c.holds[player] = t
end

function Rescue.protected(c, t)
	if not c then return false end
	if c.freed then return true end
	for p, start in c.holds or {} do
		if t-start < Rescue.hold+.8 and Rescue.valid(c,p) then return true end
		c.holds[p] = nil
	end
	return false
end

function Rescue.finish(c, player, t, grant)
	local start = c.holds and c.holds[player]
	if not grant or not start or t-start < Rescue.hold-.15 or t-start > Rescue.hold+.8 or not Rescue.valid(c,player) then return false end
	c.freed = true
	if not grant(player,c.loader and "loader" or "mechanic") then c.freed = false return false end
	c.holds = nil
	return true
end

function Rescue.mount(c)
	if c.prompt or c.freed or c.boat.sinking then return end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText, prompt.ObjectText = "Освободить", c.loader and "Грузчик" or "Механик"
	prompt.HoldDuration, prompt.MaxActivationDistance = Rescue.hold, Rescue.range
	prompt.RequiresLineOfSight, prompt.KeyboardKeyCode = false, Enum.KeyCode.R
	prompt.PromptButtonHoldBegan:Connect(function(player) Rescue.begin(c,player,os.clock()) end)
	prompt.PromptButtonHoldEnded:Connect(function(player)
		local at = c.holds and c.holds[player]
		if at and os.clock()-at < Rescue.hold-.15 then c.holds[player] = nil end
	end)
	prompt.Triggered:Connect(function(player)
		if Rescue.finish(c,player,os.clock(),_G.GrantBoatWorker) then
			prompt:Destroy()
			c.model:SetAttribute("Freed",true)
			c.model:SetAttribute("Flammable",nil)
			c.model:SetAttribute("BurnSelf",nil)
			for _, part in c.model:GetDescendants() do
				if part:IsA("BasePart") then part.CanQuery, part.CanTouch = false, false end
			end
			c.force = nil
		end
	end)
	prompt.Parent = c.rig.hrp
	c.prompt = prompt
end
return Rescue
