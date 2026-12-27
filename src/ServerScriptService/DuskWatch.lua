-- Bastion uses LowBay's cast on the existing island navigation and detection system.
local Watch = {}

function Watch.prepare(rig, marker, index)
	local root, hum = rig.HumanoidRootPart, rig.Humanoid
	rig.PrimaryPart = root
	rig.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	rig:SetAttribute("DuskIndex", index)
	hum.EvaluateStateMachine = true
	hum.AutoRotate = true
	hum.BreakJointsOnDeath = false
	hum.MaxHealth, hum.Health = 100, 100
	for _, part in rig:GetDescendants() do
		if not part:IsA("BasePart") then continue end
		part.Anchored = false
		local body = part.Parent == rig and part.Name ~= "DuskTide"
		part.CanCollide = body and (part.Name == "Head" or part.Name == "Torso")
		part.CanQuery = body
		part.CanTouch = body
		part.Massless = not body
	end
	local look = marker.CFrame.LookVector
	rig:PivotTo(CFrame.new(marker.Position + Vector3.yAxis * 3.05) * CFrame.Angles(0, math.atan2(-look.X, -look.Z), 0))
	local hp = hum.Health
	hum.HealthChanged:Connect(function(value)
		if value < hp and value > 0 then
			rig:SetAttribute("HitAt", workspace:GetServerTimeNow())
		end
		hp = value
	end)
	rig:AddTag("BastionDusk")
end

-- chance(distance, speed) — точность отряда (BastionSquad.hitChance).
function Watch.burst(rig, target, clear, chance)
	local shooter, victim = rig.Humanoid, target.Parent
	local human = victim and victim:FindFirstChildOfClass("Humanoid")
	if not human then return end
	local stamp = workspace:GetServerTimeNow()
	rig:SetAttribute("Point", target.Position)
	rig:SetAttribute("CueAt", stamp)
	-- Flash times extracted from the same KeyframeSequence as the client.
	local shots = rig:GetAttribute("BurstCount")
	local damage = rig:GetAttribute("ShotDamage") / shots
	for i = 1, shots do
		task.delay(rig:GetAttribute("Flash"..i), function()
			if not rig:IsDescendantOf(workspace) or shooter.Health <= 0 or rig:GetAttribute("OnFire")
				or not rig:GetAttribute("Detected") or rig:GetAttribute("CueAt") ~= stamp
				or target.Parent ~= victim or human.Health <= 0 then return end
			local origin = rig.Head.Position
			local distance = (target.Position - origin).Magnitude
			local speed = (target.AssemblyLinearVelocity * Vector3.new(1,0,1)).Magnitude
			if distance <= 64 and math.random() < chance(distance, speed) and clear(origin, target.Position) then
				human:TakeDamage(damage)
			end
		end)
	end
end

return Watch
