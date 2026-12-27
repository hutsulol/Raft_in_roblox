-- Пороховая бомба: выкуривает того, кто засел на одном месте.
-- Летит по дуге, лежит и горит, вокруг красный круг. Урон считает сервер один раз.
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bomb = {}
local RELEASE, FLIGHT = .89, 1.1

function Bomb.damage(distance, C)
	if distance > C.bombRadius then return 0 end
	return C.bombDamage * (1 - .6 * distance / C.bombRadius)
end

local function sound(name, at)
	pcall(function() require(ReplicatedStorage:WaitForChild("CombatSounds", 2)).play(name, at) end)
end

local function warning(at, radius)
	local ring = Instance.new("Part")
	ring.Name, ring.Shape = "PirateBombZone", Enum.PartType.Cylinder
	ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch = true, false, false, false
	ring.Size = Vector3.new(.12, radius * 2, radius * 2)
	ring.CFrame = CFrame.new(at + Vector3.new(0, .1, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Material, ring.Color, ring.Transparency = Enum.Material.Neon, Color3.fromRGB(255, 70, 40), .65
	ring.Parent = Workspace
	return ring
end

local function blast(at, C)
	local boom = Instance.new("Explosion")
	boom.BlastPressure, boom.DestroyJointRadiusPercent, boom.BlastRadius = 0, 0, C.bombRadius
	boom.Position, boom.Parent = at, Workspace
	sound("cannon", at)
	local chars = {}
	for _, plr in Players:GetPlayers() do if plr.Character then table.insert(chars, plr.Character) end end
	local params = RaycastParams.new()
	params.FilterType, params.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, chars
	params.RespectCanCollide = true
	local from = at + Vector3.new(0, 1.2, 0)
	for _, char in chars do
		local root, hum = char:FindFirstChild("HumanoidRootPart"), char:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then continue end
		local amount = Bomb.damage((root.Position - at).Magnitude, C)
		-- за камнем или стеной взрыв не достаёт
		if amount > 0 and not Workspace:Raycast(from, root.Position - from, params) then hum:TakeDamage(amount) end
	end
end

function Bomb.throw(model, hum, root, spot, C)
	task.delay(RELEASE, function()
		-- убил порохового до броска — бомбы не будет
		if not root.Parent or hum.Health <= 0 or model:GetAttribute("OnFire") then return end
		local down = RaycastParams.new()
		down.FilterType, down.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, { model }
		local hit = Workspace:Raycast(spot + Vector3.new(0, 2, 0), Vector3.new(0, -14, 0), down)
		local to = hit and hit.Position or spot - Vector3.new(0, 3, 0)

		local ball = Instance.new("Part")
		ball.Name, ball.Shape, ball.Size = "PirateBomb", Enum.PartType.Ball, Vector3.new(1.1, 1.1, 1.1)
		ball.Color, ball.Material = Color3.fromRGB(28, 26, 30), Enum.Material.Metal
		ball.Anchored, ball.CanCollide, ball.CanQuery, ball.CanTouch = true, false, false, false
		local fire = Instance.new("Fire")
		fire.Size, fire.Heat, fire.Parent = 2, 3, ball
		local from = root.CFrame:PointToWorldSpace(Vector3.new(-1.2, 2.4, -.8))
		ball.CFrame = CFrame.new(from)
		ball.Parent = Workspace
		Debris:AddItem(ball, FLIGHT + C.bombFuse + 2)
		local ring = warning(to, C.bombRadius)
		Debris:AddItem(ring, FLIGHT + C.bombFuse + 2)

		local started = os.clock()
		local land = to + Vector3.new(0, .55, 0)
		while true do
			local k = math.min(1, (os.clock() - started) / FLIGHT)
			ball.CFrame = CFrame.new(from:Lerp(land, k) + Vector3.new(0, 4 * 7 * k * (1 - k), 0))
			if k >= 1 then break end
			task.wait()
		end
		sound("hit", to)
		task.wait(C.bombFuse)
		ball:Destroy()
		ring:Destroy()
		blast(to, C)
	end)
end

return Bomb
