--[[
	ОСТРОГА — первое самодельное оружие (решение владельца 26.12.2026).
	Клик — укол, зажать и отпустить — бросок. Попадание броском убивает пирата
	сразу, сколько бы здоровья ему ни добавила поздняя ночь. Острога на верёвке и
	сама возвращается в руку.

	Куда целится игрок, присылает клиент; полёт, попадание и урон считает сервер.
]]
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Flight = require(RS:WaitForChild("HarpoonFlight"))
local Model = require(RS:WaitForChild("HarpoonModel"))
local Motion = require(RS:WaitForChild("WeaponMotion"))
local Targets = require(RS:WaitForChild("CombatTargets"))

local function remote(name)
	local r = RS:FindFirstChild(name) or Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = RS
	return r
end
local action, fx, motion = remote("HarpoonAction"), remote("HarpoonFX"), remote("WeaponMotionPlay")

-- шаблон для крафта, сохранения и иконки
if not RS:FindFirstChild(Model.NAME) then
	local tool = Instance.new("Tool")
	tool.Name, tool.ToolTip = Model.NAME, "Острога"
	tool.CanBeDropped, tool.ManualActivationOnly = false, true
	Model.simple(tool)
	tool.Parent = RS
end

local last, flying, aimAt = {}, {}, {}
local function holder(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local tool = char and char:FindFirstChild(Model.NAME)
	if not (hum and root and tool and tool:IsA("Tool")) or hum.Health <= 0 or hum.Sit then return nil end
	return tool, root, char
end
local function tell(player, clip)
	for _, p in Players:GetPlayers() do
		if p ~= player then motion:FireClient(p, player, clip) end
	end
end
local function hurt(player, hum, model, damage)
	model:SetAttribute("LastHitBy", player.UserId)
	if damage then hum:TakeDamage(damage) return end
	-- Сюда попадает только бросок. Проверяем модель до разборки трупа.
	-- HostilePirate ставят и заражённым военным. У пловца, экипажа
	-- катера и гарнизона свои имена, у абордажника — NpcType.
	local pirate = model.Name == "Swimming_Hero" or model.Name:match("^Pirate_")
		or model:GetAttribute("NpcType") == "Pirate lvl1"
	if hum.MaxHealth <= Flight.KILL_UNDER then hum.Health = 0 else hum:TakeDamage(Flight.HEAVY_DAMAGE) end
	if pirate and hum.Health <= 0 and _G.OnQuestEvent then
		pcall(_G.OnQuestEvent, player, "kill:ThrownHarpoonPirate", 1)
	end
end
local function finite(v)
	return typeof(v) == "Vector3" and v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e6
end

local function comeBack(s)
	if s.back then return end
	s.back = true
	task.wait(s.hit and 0.35 or 0.15)
	fx:FireAllClients("back", s.player)
	task.wait(Flight.RETURN)
	if s.tool.Parent then s.tool:SetAttribute("Out", nil) end
	if flying[s.player] == s then flying[s.player] = nil end
end

local function throw(player, point, target)
	local tool, root, char = holder(player)
	if not tool or not finite(point) or flying[player] or tool:GetAttribute("Out") then return end
	if os.clock() - (last[player] or 0) < 0.35 then return end
	last[player] = os.clock()
	local s = { player = player, tool = tool, char = char }
	flying[player] = s
	tell(player, "SpearThrow")
	task.wait(Motion.RELEASE)
	-- последний бросок ломает острогу, и тул уже удалён: этот бросок всё равно летит
	local hum = char:FindFirstChildOfClass("Humanoid")
	if player.Character ~= char or not root.Parent or not hum or hum.Health <= 0
		or (tool.Parent and holder(player) ~= tool) then
		flying[player] = nil
		return
	end
	local from = root.CFrame * Vector3.new(.78, 1.42, -1.18)
	-- цель шла, пока сигнал был в пути: берём её место сейчас и упреждение
	if typeof(target) == "Instance" and target:IsA("BasePart") and target:IsDescendantOf(workspace)
		and Targets.hostile(target) and (target.Position - point).Magnitude < 10 then
		point = Flight.lead(from, target.Position, target.AssemblyLinearVelocity)
	end
	local d = point - from
	if d.Magnitude > Flight.RANGE then point = from + d.Unit * Flight.RANGE end
	s.from, s.vel, s.t, s.pos = from, Flight.launch(from, point), 0, from
	tool:SetAttribute("Out", true)
	fx:FireAllClients("fly", player, from, s.vel, workspace:GetServerTimeNow())
	s.live = true
end

Run.Heartbeat:Connect(function(dt)
	for player, s in flying do
		if not s.live then continue end
		s.t += dt
		local to = Flight.at(s.from, s.vel, s.t)
		local ignore = {}
		for _, p in Players:GetPlayers() do if p.Character then table.insert(ignore, p.Character) end end
		local rp = RaycastParams.new()
		rp.FilterType, rp.FilterDescendantsInstances, rp.IgnoreWater = Enum.RaycastFilterType.Exclude, ignore, true
		local step = to - s.pos
		-- Тонкий луч ищет преграду, толстый путь — пирата. Не Spherecast: он не видит
		-- того, кто уже вплотную, и цепляет борт плота раньше пловца за ним.
		local hit = workspace:Raycast(s.pos, step, rp)
		local length = hit and hit.Distance or step.Magnitude
		local wide = OverlapParams.new()
		wide.FilterType, wide.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, ignore
		local part, at, hum, model = nil, nil, nil, nil
		local n = math.max(1, math.ceil(length / Flight.RADIUS))
		for i = 0, n do
			at = s.pos + step.Unit * (length * i / n)
			for _, p in workspace:GetPartBoundsInRadius(at, Flight.RADIUS, wide) do
				hum, model = Targets.hostile(p)
				if hum then part = p break end
			end
			if hum then break end
		end
		if not part and hit then part, at = hit.Instance, hit.Position end
		if part then
			s.live, s.hit = false, true
			local pose = CFrame.lookAt(at, at + step)
			fx:FireAllClients("stick", player, pose, part, part.CFrame:ToObjectSpace(pose), hum ~= nil)
			if hum then hurt(player, hum, model) end
			task.spawn(comeBack, s)
			continue
		end
		s.pos = to
		local sea = workspace:GetAttribute("WaterY")
		if (type(sea) == "number" and to.Y < sea - 5) or (to - s.from).Magnitude > Flight.RANGE + 8 or s.t > 3 then
			s.live = false
			fx:FireAllClients("stick", player, CFrame.lookAt(to, to + step))
			task.spawn(comeBack, s)
		end
	end
end)

local function stab(player)
	local tool = holder(player)
	if not tool or tool:GetAttribute("Out") or os.clock() - (last[player] or 0) < 0.55 then return end
	last[player] = os.clock()
	tell(player, "SpearStab")
	task.wait(Motion.STAB_HIT)
	local now, root, char = holder(player)
	if now ~= tool then return end
	local params = OverlapParams.new()
	params.FilterType, params.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, { char }
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local best, bestModel, near
	for _, p in workspace:GetPartBoundsInRadius(root.Position + look * 4, Flight.STAB_RANGE - 3, params) do
		local hum, model = Targets.hostile(p)
		if hum then
			local flat = (p.Position - root.Position) * Vector3.new(1, 0, 1)
			local d = flat.Magnitude
			if (d < 2 or flat.Unit:Dot(look.Unit) > .75) and d <= Flight.STAB_RANGE and (not near or d < near) then
				best, bestModel, near = hum, model, d
			end
		end
	end
	if best then hurt(player, best, bestModel, Flight.STAB_DAMAGE) end
end

action.OnServerEvent:Connect(function(player, what, a, b)
	if what == "throw" then throw(player, a, b)
	elseif what == "stab" then stab(player)
	elseif what == "aim" then
		local char = player.Character
		if not char or os.clock() - (aimAt[player] or 0) < 0.05 and a then return end
		aimAt[player] = os.clock()
		char:SetAttribute("HarpoonAim", a == true and holder(player) ~= nil or nil)
		if type(b) == "number" and b == b then char:SetAttribute("HarpoonPitch", math.clamp(b, -60, 60)) end
	end
end)
Players.PlayerRemoving:Connect(function(p) last[p], flying[p], aimAt[p] = nil, nil, nil end)
print("[Острога] готова")
