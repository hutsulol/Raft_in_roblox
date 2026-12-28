local RS = game:GetService("ReplicatedStorage")
local Defs = require(RS:WaitForChild("ArmDefs"))
if not (Defs.ARMS_ENABLED or Defs.studio) then return end

local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Targets = require(RS:WaitForChild("CombatTargets"))
local Motion = require(RS:WaitForChild("ArmMotion"))
local R15 = require(RS:WaitForChild("ArmR15"))
local Cues = require(RS:WaitForChild("ArmCues"))
local State = require(script.Parent:WaitForChild("ArmState"))
local ArmTool = require(script.Parent:WaitForChild("ArmTool"))
local remote = Instance.new("RemoteEvent")
remote.Name, remote.Parent = "ArmCommand", RS
local active, serial = {}, 0

local function publish(s)
	local tool, a = s.tool, s.state
	s.cfg.Ammo.Value, s.cfg.ReserveAmmo.Value = a.ammo, a.reserve
	tool:SetAttribute("ArmNextShot", a.nextShot)
	if a.reload then tool:SetAttribute("ArmCount", a.reload.count) end
	tool:SetAttribute("ArmReload", a.reload and a.reload.start)
end

local function release(player, tool)
	local s = active[player]
	if not s or s.tool ~= tool then return end
	active[player] = nil
	if tool:GetAttribute("ArmEpoch") == s.epoch then
		for _, k in { "ArmReload", "ArmAim", "ArmEpoch", "ArmInspect" } do tool:SetAttribute(k,nil) end
	end
end

local function held(player, s)
	local c = player.Character
	if c ~= s.char or not c.Parent or s.tool.Parent ~= c or c:FindFirstChildOfClass("Tool") ~= s.tool
		or s.tool:GetAttribute("ArmEpoch") ~= s.epoch or not s.tool.Enabled or s.hum.Health <= 0
		or c:GetAttribute("Sleeping") or c:GetAttribute("RescueState") or c:GetAttribute("RescueCarrying") then return nil end
	return c:FindFirstChild("HumanoidRootPart")
end

local function equip(player, char, tool)
	if char ~= player.Character or not tool:IsA("Tool") then return end
	local old = active[player]
	if old then release(player, old.tool) end
	local id = tool:GetAttribute("ArmId")
	local d = Defs.byId[id]
	if not d then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local cfg = tool:FindFirstChild("Configs")
	local model = ArmTool.model(id)
	if not model or not hum or not cfg
		or not cfg:FindFirstChild("Ammo") or not cfg:FindFirstChild("ReserveAmmo") then return end
	local rig
	if hum.RigType == Enum.HumanoidRigType.R15 then
		rig = R15.read(char)
		if not rig then return end
	elseif hum.RigType ~= Enum.HumanoidRigType.R6 then return end
	serial += 1
	local a = State.new(d, cfg.Ammo.Value, cfg.ReserveAmmo.Value, tool:GetAttribute("ArmNextShot"))
	local s = { char=char, hum=hum, tool=tool, cfg=cfg, state=a, model=model, epoch=serial, nextAim=0, nextInput=0 }
	s.r15 = rig
	active[player] = s
	-- Клон после смерти может содержать метки старого клипа. Продолжения нет.
	publish(s)
	tool:SetAttribute("ArmAim",nil)
	tool:SetAttribute("ArmInspect",nil)
	tool:SetAttribute("ArmEpoch",serial)
end

local function watch(player)
	local function character(c)
		local old = active[player]
		if old then release(player, old.tool) end
		c.ChildAdded:Connect(function(tool) equip(player,c,tool) end)
		c.ChildRemoved:Connect(function(tool)
			local s = active[player]
			if s and s.char == c then release(player,tool) end
		end)
		for _, tool in c:GetChildren() do equip(player,c,tool) end
	end
	player.CharacterAdded:Connect(character)
	if player.Character then character(player.Character) end
end
Players.PlayerAdded:Connect(watch)
for _, player in Players:GetPlayers() do watch(player) end
Players.PlayerRemoving:Connect(function(player) active[player] = nil end)

Run.Heartbeat:Connect(function()
	local now = workspace:GetServerTimeNow()
	for player, s in active do
		if not held(player,s) then
			if s.hum.Health <= 0 or s.tool.Parent ~= player.Character then
				release(player,s.tool)
			elseif s.state.reload then
				s.state.reload = nil
				publish(s)
			end
		elseif s.state.reload then
			local before = s.state.ammo
			s.state:advance(now)
			if not s.state.reload or before ~= s.state.ammo then publish(s) end
		end
	end
end)

-- Точка дула из серверной модели. Проверяем и короткий отрезок до дула:
-- даже длинная винтовка, упёртая в стену, не должна стрелять сквозь неё.
local function surface(hit)
	local part = hit.Instance
	local kind = hit.Material
	if kind == Enum.Material.Water or part:GetAttribute("ArmWater") then return "water" end
	if kind == Enum.Material.Sand or kind == Enum.Material.Ground then return "sand" end
	if kind == Enum.Material.Wood or kind == Enum.Material.WoodPlanks then return "wood" end
	if kind == Enum.Material.Metal or kind == Enum.Material.DiamondPlate or kind == Enum.Material.CorrodedMetal then return "metal" end
	return "dust"
end
local function shoot(player,s,root,dir,now)
	local d = s.state.def
	local pose = { speed=0, phase=0, clock=now, dir=dir, aim=1, ammo=s.state.ammo }
	local frame = s.r15 and R15.sample(s.r15,d,s.model,pose) or Motion.sample(d,s.model,pose)
	local k = s.r15 and s.r15.k or s.char.Torso.Size.Y / 2
	local origin = root.CFrame * ((frame.gun * s.model.Muzzle)*k)
	local eye = root.CFrame * Vector3.new(0,1.35*k,0)
	local ray = Targets.meleeRay(s.char)
	ray.IgnoreWater = false
	local wall = workspace:Raycast(eye,origin-eye,ray)
	local count = Cues.effect(d.id,false).pellets
	local hits, damage = {}, {}
	local demo = Defs.studio and s.tool:GetAttribute("ArmCheckOnly")
	local aim = root.CFrame * CFrame.lookAt(Vector3.zero,dir)
	for i=1,count do
		local spread = math.rad(d.spread) * math.sqrt(math.random())
		local theta = math.random()*math.pi*2
		local shot = (aim * CFrame.Angles(spread*math.cos(theta),spread*math.sin(theta),0)).LookVector
		local hit = wall or workspace:Raycast(origin,shot*450,ray)
		local record = { pos=origin+shot*450 }
		if hit then
			local hum, model = Targets.hostile(hit.Instance)
			record.pos, record.normal = hit.Position, hit.Normal
			record.kind = hum and "cloth" or surface(hit)
			if hum and not demo then
				model:SetAttribute("LastHitBy",player.UserId)
				damage[hum] = (damage[hum] or 0) + d.damage/count
			end
		end
		hits[i] = record
	end
	if not demo then
		for hum, amount in damage do hum:TakeDamage(amount) end
		if _G.PirateIslandShot then pcall(_G.PirateIslandShot,origin) end
	end
	return {origin=origin,hits=hits,id=d.id}
end

-- Только текущий Tool, поколение надевания, действие и единичное направление.
-- Ни время, ни патроны, ни точка попадания по сети не принимаются.
local function command(player, tool, epoch, action, dir, ...)
	local s = active[player]
	if not s or s.tool ~= tool or s.epoch ~= epoch or select("#",...) ~= 0 then return end
	local root = held(player,s)
	if not root then return end
	local now = workspace:GetServerTimeNow()
	if action == "fire" or action == "aim" then
		if typeof(dir) ~= "Vector3" or not (math.abs(dir.Magnitude-1) < .001) then return end
		dir = root.CFrame:VectorToObjectSpace(dir.Unit)
		local pitch, yaw = Motion.angles(dir)
		if not (math.abs(pitch) <= 52 and math.abs(yaw) <= 55) then return end
	elseif dir ~= nil then return end
	if action == "aim" or action == "lower" then
		if action == "aim" and now < s.nextAim then return end
		s.nextAim = now + .075
		tool:SetAttribute("ArmAim",dir)
		return
	end
	if now < s.nextInput then return end
	local a = s.state
	local before, reload = a.ammo, a.reload
	local event = a:command(now,action)
	if event or before ~= a.ammo or reload ~= a.reload then publish(s) end
	if not event then return end
	s.nextInput = now + .025
	tool:SetAttribute("ArmInspect", event == "inspect" and now or nil)
	if event == "fire" or event == "click" then
		local trace = event == "fire" and shoot(player,s,root,dir,now) or nil
		remote:FireAllClients(tool,epoch,event,now,dir,a.ammo,trace)
	end
	return event
end
remote.OnServerEvent:Connect(command)
-- Стенд в Studio вызывает тот же обработчик без второго сетевого входа.
if Run:IsStudio() then
	local check = Instance.new("BindableFunction")
	check.Name, check.OnInvoke, check.Parent = "ArmCheck", command, script
end
