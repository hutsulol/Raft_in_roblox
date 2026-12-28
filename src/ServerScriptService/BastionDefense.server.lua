-- One captured base trains a shared watch for the crew, including on saved voyages.
local rs = game:GetService("ReplicatedStorage")
local players = game:GetService("Players")
local tags = game:GetService("CollectionService")
local debris = game:GetService("Debris")
local fixPlate = require(script.Parent:WaitForChild("RebelRig"))
local sounds = require(rs:WaitForChild("CombatSounds"))
local STATION = "BastionIsle_SCENE"
local FIRST, INTERVAL = 8, 120
local ROSTER = {"Rebel_Bram", "Rebel_Mara", "Rebel_Diego"}
local CAP = #ROSTER
local RANGE, DAMAGE, RELOAD = 48, 14, 1.65
local teal = Color3.fromRGB(20, 148, 143)

local function notify(title, body)
	if not _G.NotifyPlayer then return end
	for _, player in players:GetPlayers() do
		_G.NotifyPlayer(player, {type="success", icon="ok", title=title, body=body})
	end
end

local function liberate(base)
	base:SetAttribute("MapName", "Логово повстанцев")
	for _, p in base.Blockhouse:GetChildren() do
		if p.Name == "Skull" then p.Transparency = 1
		elseif p.Name == "Insignia" then p.Transparency = 0
		elseif p.Name == "Standard" or p.Name == "Colours" then p.Color = teal
		elseif p.Name == "Lantern" then
			p.Color = Color3.fromRGB(137, 255, 222)
			p.Beacon.Color = p.Color
		end
	end
end

-- Pick actual walkable perimeter tiles. Neither nets nor the press can host a rifleman.
local function berths(raft, deck)
	local result = {}
	local query = RaycastParams.new()
	query.FilterType = Enum.RaycastFilterType.Include
	query.FilterDescendantsInstances = {raft}
	query.RespectCanCollide = true
	local up = deck.CFrame.UpVector
	for _, tile in raft:GetChildren() do
		if tile.Name ~= "Raft_part" or tile:GetAttribute("Sinking") then continue end
		local floor = if tile:IsA("Model") then tile:FindFirstChild("raft_floor", true) or tile.PrimaryPart else tile
		if not floor or not floor:IsA("BasePart") then continue end
		local offset = deck.CFrame:PointToObjectSpace(floor.Position) * Vector3.new(1,0,1)
		if offset.Magnitude < 4 then continue end
		local top = deck.CFrame * (offset + Vector3.new(0,6.6,0))
		local hit = workspace:Blockcast(CFrame.new(top)*deck.CFrame.Rotation, Vector3.new(3,.1,3), -up*9, query)
		if hit and (hit.Instance == tile or hit.Instance:IsDescendantOf(tile)) then
			local ground = (hit.Position - deck.Position):Dot(up)
			if math.abs(ground) < 2 then
				table.insert(result, {point=offset+Vector3.new(0,ground+3,0), tile=tile, outward=offset.Unit})
			end
		end
	end
	table.sort(result, function(a,b)
		if math.round(a.point.Z) == math.round(b.point.Z) then return a.point.X < b.point.X end
		return a.point.Z < b.point.Z
	end)
	return result
end

local function post(deck, slot, soldier)
	local pos = slot.point
	local rest = CFrame.lookAt(pos, pos+slot.outward)
	if soldier.tile ~= slot.tile or not soldier.link or soldier.link.Part0 ~= deck then
		local model = soldier.model
		model:PivotTo(deck.CFrame * rest)
		local link = soldier.link or Instance.new("Weld")
		link.Name = "WatchPost"
		link.C0, link.Part0, link.Part1 = rest, deck, model.HumanoidRootPart
		link.Parent = model.HumanoidRootPart
		soldier.tile, soldier.link, soldier.rest = slot.tile, link, rest
	end
end

local function recruit(index, deck, slot, folder)
	local model = rs[ROSTER[index]]:Clone()
	model:SetAttribute("Friendly", true)
	model:SetAttribute("WaterImmune", true)
	model:SetAttribute("Clip", "RebelIdleAlert")
	model:SetAttribute("ClipT", workspace:GetServerTimeNow())
	local hum = model:FindFirstChildOfClass("Humanoid")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.AutoRotate, hum.EvaluateStateMachine, hum.BreakJointsOnDeath = false, false, false
	hum.MaxHealth, hum.Health = 100, 100
	model.PrimaryPart = model.HumanoidRootPart
	fixPlate(model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.Massless, d.CanCollide, d.CanTouch, d.CanQuery = false, true, false, false, false
			d.EnableFluidForces = false
		elseif d:IsA("BaseScript") then d.Enabled = false end
	end
	local soldier = {model=model, hum=hum, nextShot=0}
	post(deck, slot, soldier)
	model.Parent = folder
	return soldier
end

-- Candidates are limited to actual raiders. Players and island patrols are never auto-targeted.
local function attackers()
	local hostiles = {}
	local function consider(m)
		if not m:IsA("Model") or m:GetAttribute("Friendly") or players:GetPlayerFromCharacter(m) then return end
		local h = m:FindFirstChildOfClass("Humanoid")
		local root = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
		if root and h and h.Health > 0 then hostiles[m] = {root=root, hum=h} end
	end
	for _, m in workspace:GetChildren() do
		if m.Name == "Swimming_Hero" or m:GetAttribute("Boarding") then consider(m) end
	end
	for _, m in tags:GetTagged("HostilePirate") do
		if m:IsDescendantOf(workspace) and not m:FindFirstAncestor("Enemies") then consider(m) end
	end
	return hostiles
end

local sight = RaycastParams.new()
sight.IgnoreWater, sight.RespectCanCollide = true, true
local function defend(soldier, enemies, now)
	local link, model = soldier.link, soldier.model
	if not link or not link.Part0 or not link.Part1 then return end
	local origin = link.Part1.Position + Vector3.yAxis
	local target, distance = nil, RANGE
	for m, enemy in enemies do
		local ray = enemy.root.Position - origin
		if enemy.hum.Health <= 0 or ray.Magnitude >= distance then continue end
		local hit = workspace:Raycast(origin, ray, sight)
		if not hit or hit.Instance:IsDescendantOf(m) then target, distance = enemy, ray.Magnitude end
	end
	if not target then
		if model:GetAttribute("Clip") ~= "RebelIdleAlert" then
			link.C0 = soldier.rest
			model:SetAttribute("Clip","RebelIdleAlert")
		end
		return
	end
	local aim = target.root.Position
	local dir = link.Part0.CFrame:VectorToObjectSpace(aim-origin) * Vector3.new(1,0,1)
	if dir.Magnitude > .1 then link.C0 = CFrame.lookAlong(soldier.rest.Position, dir.Unit) end
	if model:GetAttribute("Clip") ~= "RebelAim" then
		model:SetAttribute("Clip","RebelAim")
		soldier.nextShot = math.max(now+.35, soldier.nextShot)
	end
	if now < soldier.nextShot then return end
	soldier.nextShot = now + RELOAD
	model:SetAttribute("ClipOnce","RebelFire")
	model:SetAttribute("ClipOnceT",workspace:GetServerTimeNow())
	target.hum:TakeDamage(DAMAGE)
	if distance > 3 then
		local tracer = Instance.new("Part")
		tracer.Name = "RebelShot"
		tracer.Anchored, tracer.CanCollide, tracer.CanTouch, tracer.CanQuery = true,false,false,false
		tracer.Material, tracer.Color = Enum.Material.Neon, Color3.fromRGB(255,209,111)
		tracer.Size = Vector3.new(.045,.045,distance-2)
		tracer.CFrame = CFrame.lookAt(origin, aim)*CFrame.new(0,0,-distance*.5-1)
		tracer.Parent = workspace
		debris:AddItem(tracer,.075)
	end
	sounds.play("pistolShot",origin)
end

local function watch(base)
	liberate(base)
	local count = math.clamp(math.floor(base:GetAttribute("BastionGuards") or 0), 0, CAP)
	local seconds = math.clamp(base:GetAttribute("BastionNext") or FIRST, 0, INTERVAL)
	local group = Instance.new("Model")
	group.Name = "RaftWatch"
	local folder = Instance.new("Folder")
	folder.Name, folder.Parent = "Rebels", group
	group.Parent = workspace
	local active, lastTime, refresh = {}, time(), 0
	local announced = count > 0
	-- Посты защиты и обычный дозор делят одни и те же места.
	local function posted(index)
		return _G.DefenseRebel and _G.DefenseRebel(ROSTER[index])
	end
	local function release(index)
		local soldier=active[index]
		if soldier then soldier.model:Destroy() active[index]=nil end
		refresh=0
	end
	_G.RebelRoster=function(take)
		local list={}
		for i,name in ROSTER do
			if posted(i) then table.insert(list,name) end
		end
		for i,name in ROSTER do
			if #list>=count then break end
			if not posted(i) then table.insert(list,name) end
		end
		if take and table.find(list,take) then release(table.find(ROSTER,take)) end
		return list
	end
	while base.Parent == workspace and base:GetAttribute("Cleared") do
		local now = time()
		local raft = workspace:FindFirstChild("Raft")
		local deck = raft and raft:FindFirstChild("OceanDeck")
		for index, soldier in active do
			if soldier.hum.Health <= 0 or not soldier.model.Parent then
				soldier.model:Destroy()
				active[index] = nil
				count -= 1
				refresh = 0
			end
		end
		if count < CAP then
			seconds -= now-lastTime
			if seconds <= 0 then
				count += 1
				seconds, refresh = INTERVAL, 0
				notify("Логово повстанцев", if announced
					then ("Подкрепление для плота · Бойцы %d/%d"):format(count,CAP)
					else "Первый стрелок прибыл! Новый боец каждые 2 мин, до трёх на плот.")
				announced = true
			end
		end
		lastTime = now
		base:SetAttribute("BastionGuards",count)
		base:SetAttribute("BastionNext",math.ceil(seconds))
		if now >= refresh and (count > 0 or next(active)) then
			refresh = now+3
			local available = if deck then berths(raft,deck) else {}
			local stationed,away = 0,0
			for i=1,CAP do
				if posted(i) then away+=1 release(i) end
			end
			refresh=now+3
			for i, soldier in active do
				if _G.DefenseRebel and (stationed>=count-away or not table.find(_G.RebelRoster(),ROSTER[i])) then
					release(i)
					continue
				end
				local found = false
				for j, slot in available do
					if soldier.tile == slot.tile then found=true; table.remove(available,j); break end
				end
				if found then stationed += 1 else soldier.model:Destroy(); active[i]=nil end
			end
			for index = 1, CAP do
				if stationed >= count-away or #available == 0 then break end
				if posted(index) then continue end
				if active[index] then continue end
				local pick, best = 1, -math.huge
				for j, slot in available do
					local score = slot.point.Magnitude
					for _, ally in active do
						score += math.min((slot.point-ally.rest.Position).Magnitude,32)
					end
					if score > best then best, pick = score, j end
				end
				active[index] = recruit(index,deck,table.remove(available,pick),folder)
				stationed += 1
			end
			base:SetAttribute("BastionOnDeck",stationed)
			local reserve = {}
			for index, name in ROSTER do
				if #reserve >= count-stationed-away then break end
				if posted(index) then continue end
				if not active[index] then table.insert(reserve, name) end
			end
			base:SetAttribute("BoatReserve", table.concat(reserve, ","))
		end
		if next(active) then
			local enemies = attackers()
			for _, soldier in active do defend(soldier,enemies,now) end
		end
		task.wait(.35)
	end
	group:Destroy()
end

local registered = setmetatable({}, {__mode="k"})
local function register(base)
	if base.Name ~= STATION or not base:IsA("Model") or registered[base] then return end
	registered[base] = true
	if base:GetAttribute("Cleared") then watch(base); return end
	base:GetAttributeChangedSignal("Cleared"):Once(function()
		if base.Parent == workspace and base:GetAttribute("Cleared") then watch(base) end
	end)
end
workspace.ChildAdded:Connect(register)
for _,base in workspace:GetChildren() do task.spawn(register,base) end
