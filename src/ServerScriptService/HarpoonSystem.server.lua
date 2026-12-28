--[[
	ОСТРОГА — первое самодельное оружие (решение владельца 26.12.2026).
	Клик — укол, зажать и отпустить — бросок. При MaxHealth до 500 включительно
	бросок убивает сразу. Острога на верёвке и сама возвращается в руку.

	Куда целится игрок, присылает клиент; полёт, попадание и урон считает сервер.
]]
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Flight = require(RS:WaitForChild("HarpoonFlight"))
local Model = require(RS:WaitForChild("HarpoonModel"))
local Motion = require(RS:WaitForChild("WeaponMotion"))
local Targets = require(RS:WaitForChild("CombatTargets"))
local State = require(script.Parent:WaitForChild("HarpoonState"))
local WeaponUse = require(script.Parent:WaitForChild("WeaponUse"))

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

local last = {}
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
	local mult = _G.RebirthDamage and _G.RebirthDamage(player) or 1
	if damage then hum:TakeDamage(damage * mult) return end
	-- Сюда попадает только бросок. Проверяем модель до разборки трупа.
	-- HostilePirate ставят и заражённым военным. У пловца, экипажа
	-- катера и гарнизона свои имена, у абордажника — NpcType.
	local pirate = model.Name == "Swimming_Hero" or model.Name:match("^Pirate_")
		or model:GetAttribute("NpcType") == "Pirate lvl1"
	if hum.MaxHealth <= Flight.KILL_UNDER then hum.Health = 0 else hum:TakeDamage(Flight.HEAVY_DAMAGE * mult) end
	if pirate and hum.Health <= 0 and _G.OnQuestEvent then
		pcall(_G.OnQuestEvent, player, "kill:ThrownHarpoonPirate", 1)
	end
end
local function finite(v)
	return typeof(v) == "Vector3" and v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e6
end

local function stopAim(s)
	s.char:SetAttribute("HarpoonAim", nil)
	s.char:SetAttribute("HarpoonPitch", nil)
end

local function finish(s)
	if not State.finish(s) then return end
	s.removed:Disconnect()
	stopAim(s)
	s.char:SetAttribute("HarpoonOut", nil)
	if s.from then fx:FireAllClients("clear", s.player) end
	if s.finishUse then s.finishUse() end
end

local function comeBack(s)
	s.phase = "back"
	task.wait(s.hit and 0.35 or 0.15)
	if not State.current(s) then return end
	fx:FireAllClients("back", s.player)
	task.wait(Flight.RETURN)
	finish(s)
end

local function throw(player, point, target)
	local tool, root, char = holder(player)
	local s = State.active[player]
	if not tool or not finite(point) then return end
	local now = os.clock()
	local remaining = State.release(s, char, tool, now, Flight.DRAW, player:GetNetworkPing())
	if not remaining then return end
	stopAim(s)
	remaining = math.max(remaining, (last[player] or -1) + 0.35 - now)
	if remaining > 0 then task.wait(remaining) end
	if not State.current(s) then return end
	if holder(player) ~= tool then finish(s) return end
	s.finishUse = WeaponUse.accept(tool)
	if not s.finishUse then finish(s) return end
	last[player] = os.clock()
	tell(player, "SpearThrow")
	task.wait(Motion.RELEASE)
	if not State.current(s) then return end
	if holder(player) ~= tool or root.Parent ~= char then finish(s) return end
	local from = root.CFrame * Vector3.new(.78, 1.42, -1.18)
	-- У самой стены кисть может оказаться уже за преградой.
	if workspace:Raycast(root.Position, from - root.Position, Targets.meleeRay(char)) then
		from = root.Position
	end
	-- цель шла, пока сигнал был в пути: берём её место сейчас и упреждение
	if typeof(target) == "Instance" and target:IsA("BasePart") and target:IsDescendantOf(workspace)
		and Targets.hostile(target) and (target.Position - point).Magnitude < 10 then
		point = Flight.lead(from, target.Position, target.AssemblyLinearVelocity)
	end
	local d = point - from
	if d.Magnitude > Flight.RANGE then point = from + d.Unit * Flight.RANGE end
	s.from, s.vel, s.t, s.pos = from, Flight.launch(from, point), 0, from
	s.char:SetAttribute("HarpoonOut", true)
	fx:FireAllClients("fly", player, from, s.vel, workspace:GetServerTimeNow())
	s.phase = "fly"
end

Run.Heartbeat:Connect(function(dt)
	for player, s in State.active do
		if player.Character ~= s.char or holder(player) ~= s.tool then finish(s) continue end
		if s.phase ~= "fly" then continue end
		s.t += dt
		local to = Flight.at(s.from, s.vel, s.t)
		local ignore = {}
		for _, p in Players:GetPlayers() do if p.Character then table.insert(ignore, p.Character) end end
		local rp = RaycastParams.new()
		rp.FilterType, rp.FilterDescendantsInstances, rp.IgnoreWater = Enum.RaycastFilterType.Exclude, ignore, true
		local step = to - s.pos
		if step.Magnitude < 1e-5 then continue end
		-- Тонкий луч ищет преграду, толстый путь — пирата. Не Spherecast: он не видит
		-- того, кто уже вплотную, и цепляет борт плота раньше пловца за ним.
		local hit = workspace:Raycast(s.pos, step, rp)
		local length = hit and hit.Distance or step.Magnitude
		if _G.BoatHarpoonPass then _G.BoatHarpoonPass(s.pos, hit and hit.Position or to) end
		local wide = OverlapParams.new()
		wide.FilterType, wide.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, ignore
		local part, at, hum, model = nil, nil, nil, nil
		local n = math.max(1, math.ceil(length / Flight.RADIUS))
		for i = 0, n do
			at = s.pos + step.Unit * (length * i / n)
			for _, p in workspace:GetPartBoundsInRadius(at, Flight.RADIUS, wide) do
				local h, m = Targets.hostile(p)
				if h and (not hit or hit.Instance:IsDescendantOf(m) or (p.Position - hit.Position):Dot(hit.Normal) >= 0)
					and Targets.visible(s.pos, p, m, rp) then
					part, hum, model = p, h, m
					break
				end
			end
			if hum then break end
		end
		if not part and hit then
			part, at = hit.Instance, hit.Position
			hum, model = Targets.hostile(part)
		end
		if part then
			s.hit = true
			local pose = CFrame.lookAt(at, at + step)
			fx:FireAllClients("stick", player, pose, part, part.CFrame:ToObjectSpace(pose), hum ~= nil)
			if hum then hurt(player, hum, model) end
			task.spawn(comeBack, s)
			continue
		end
		s.pos = to
		local sea = workspace:GetAttribute("WaterY")
		if (type(sea) == "number" and to.Y < sea - 5) or (to - s.from).Magnitude > Flight.RANGE + 8 or s.t > 3 then
			fx:FireAllClients("stick", player, CFrame.lookAt(to, to + step))
			task.spawn(comeBack, s)
		end
	end
end)

local function stab(player)
	local tool = holder(player)
	if not tool or State.active[player] or os.clock() - (last[player] or -1) < 0.55 then return end
	local finishUse = WeaponUse.accept(tool)
	if not finishUse then return end
	last[player] = os.clock()
	tell(player, "SpearStab")
	task.wait(Motion.STAB_HIT)
	local now, root, char = holder(player)
	if now ~= tool then finishUse() return end
	local params = OverlapParams.new()
	params.FilterType, params.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, { char }
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local ray = Targets.meleeRay(char)
	local best, bestModel, near
	for _, p in workspace:GetPartBoundsInRadius(root.Position + look * 4, Flight.STAB_RANGE - 3, params) do
		local hum, model = Targets.hostile(p)
		if hum then
			local flat = (p.Position - root.Position) * Vector3.new(1, 0, 1)
			local d = flat.Magnitude
			if (d < 2 or flat.Unit:Dot(look.Unit) > .75) and d <= Flight.STAB_RANGE and (not near or d < near)
				and Targets.visible(root.Position, p, model, ray) then
				best, bestModel, near = hum, model, d
			end
		end
	end
	if best then hurt(player, best, bestModel, Flight.STAB_DAMAGE) end
	finishUse()
end

action.OnServerEvent:Connect(function(player, what, a, b)
	if what == "throw" then throw(player, a, b)
	elseif what == "stab" then stab(player)
	elseif what == "draw" then
		local tool, _, char = holder(player)
		if not tool then return end
		local s = State.begin(player, char, tool, os.clock())
		if not s then return end
		s.removed = char.ChildRemoved:Connect(function(child)
			if child == tool then finish(s) end
		end)
	elseif what == "aim" then
		local s = State.active[player]
		if not s or s.phase ~= "draw" then return end
		if a ~= true then finish(s) return end
		if holder(player) ~= s.tool or os.clock() - (s.aimAt or -1) < 0.05 then return end
		s.aimAt = os.clock()
		s.char:SetAttribute("HarpoonAim", true)
		if type(b) == "number" and b == b then s.char:SetAttribute("HarpoonPitch", math.clamp(b, -60, 60)) end
	end
end)
Players.PlayerRemoving:Connect(function(p)
	finish(State.active[p])
	last[p] = nil
end)
print("[Острога] готова")
