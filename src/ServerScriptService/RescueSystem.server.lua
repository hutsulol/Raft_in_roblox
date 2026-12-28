--[[
	СПАСЕНИЕ ИГРОКА ТОВАРИЩЕМ (решение владельца 26.12.2026).

	Когда здоровье кончилось, а рядом в игре есть живой товарищ, игрок не умирает,
	а падает: на суше лежит на спине, в воде плавает лицом вниз. Идти не может.
	Идёт кровотечение, BLEED секунд. Товарищ берёт его на руки — кровь
	остановлена, счётчик СТОИТ, сколько бы его ни несли. Положил — счётчик идёт
	дальше с того же числа. Донёс до кровати — игрок оживает, жизнь команды цела.
	Не успели — обычная смерть со всеми её обработчиками (Humanoid.Died).

	⚠️ ПОКА ИГРОК ОДИН, НИЧЕГО НЕ МЕНЯЕТСЯ. Состояние Dead запрещаем только когда
	на сервере двое и больше: спасать в одиночку некому.
	⚠️ DEAD ЗАПРЕЩАЮТ ОБЕ СТОРОНЫ. Состояния гуманоида считает клиент-владелец, а
	SetStateEnabled не реплицируется, поэтому сервер ставит атрибут RescueOn, и по
	нему то же самое делает RescueUI.client.
	⚠️ У УПАВШЕГО Health РОВНО 0. По нему пираты, голод и вода считают его мёртвым
	и не трогают. Лечение со стороны сбрасываем обратно в ноль.
]]
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Physics = game:GetService("PhysicsService")
local Debris = game:GetService("Debris")

local BLEED = 30          -- секунд на спасение
local REVIVE_HEALTH = 0.4 -- доля здоровья после кровати
local BED_TIME = 2.5      -- сколько лежит на кровати, пока приходит в себя
local BED_DIST = 7        -- донёс — это на столько студов от кровати
local PICK_DIST = 9
local CARRY_SPEED = 0.75
local DEAD = Enum.HumanoidStateType.Dead
local GROUP = "RescueBody"

local remote = RS:FindFirstChild("RescueAction") or Instance.new("RemoteEvent")
remote.Name = "RescueAction"
remote.Parent = RS

-- тело ни во что не упирается: иначе плот встал бы, наехав на плавающего
pcall(function() Physics:RegisterCollisionGroup(GROUP) end)
local function isolateGroup()
	for _, g in Physics:GetRegisteredCollisionGroups() do
		pcall(function() Physics:CollisionGroupSetCollidable(GROUP, g.name, false) end)
	end
end

local downed = {}    -- [player] = запись упавшего
local carrying = {}  -- [player] = запись того, кого он несёт
local final = setmetatable({}, { __mode = "k" }) -- [character] = умирает по-настоящему

local function parts(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return char, hum, root
end

local function healthy(player)
	local _, hum, root = parts(player)
	return hum ~= nil and root ~= nil and hum.Health > 0 and not downed[player]
end

local function anyRescuer()
	for _, p in Players:GetPlayers() do
		if healthy(p) then return true end
	end
	return false
end

local function refresh()
	local on = #Players:GetPlayers() >= 2
	for _, p in Players:GetPlayers() do
		local char, hum = parts(p)
		if hum and not final[char] and (hum.Health > 0 or downed[p]) then
			local want = on or downed[p] ~= nil
			hum:SetStateEnabled(DEAD, not want)
			char:SetAttribute("RescueOn", want)
		end
	end
end

local function detach(s)
	if s.weld then s.weld:Destroy() s.weld = nil end
	s.float = nil
	if s.root.Parent then s.root.Anchored = false end
end

local function current(s)
	local char, hum, root = parts(s.player)
	return downed[s.player] == s and char == s.char and char.Parent and hum == s.hum and root == s.root
end

-- Как в BedCrafting: до следующего шага корень ещё может двигать старую сборку.
local function separate(s)
	s.busy = true
	s.prompt.Enabled = false
	detach(s)
	task.wait()
	s.busy = false
	return current(s)
end

local function lying(pos, look, faceDown)
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = flat.Magnitude > 0.05 and flat.Unit or Vector3.zAxis
	return CFrame.lookAt(pos, pos + Vector3.new(0, faceDown and -1 or 1, 0), flat)
end

local function setState(s, state)
	s.state = state
	s.char:SetAttribute("RescueState", state)
	s.prompt.Enabled = state == "land" or state == "water"
end

-- Уложить там, где он сейчас: на палубу, на землю или на воду.
local function rest(s, from, look, brokenBed)
	s.root.Anchored = false
	local ignore = {}
	if brokenBed then table.insert(ignore, brokenBed) end
	for _, p in Players:GetPlayers() do
		if p.Character then table.insert(ignore, p.Character) end
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = ignore
	rp.IgnoreWater = true
	rp.RespectCanCollide = true
	local hit = workspace:Raycast(from + Vector3.new(0, 1.5, 0), Vector3.new(0, -60, 0), rp)
	local sea = workspace:GetAttribute("WaterY")
	if hit and (type(sea) ~= "number" or hit.Position.Y > sea - 1.5) then
		s.root.CFrame = lying(hit.Position + Vector3.new(0, 0.6, 0), look, false)
		if hit.Instance:IsA("Terrain") or hit.Instance.Anchored then
			s.root.Anchored = true
		else
			-- палуба едет: привариваемся, как спящий к кровати
			local w = Instance.new("WeldConstraint")
			w.Name = "RescueHold"
			w.Part0, w.Part1, w.Parent = hit.Instance, s.root, s.root
			s.weld = w
		end
		setState(s, "land")
	else
		local y = type(sea) == "number" and sea or from.Y
		local cf = lying(Vector3.new(from.X, y, from.Z), look, true)
		s.root.CFrame = cf
		s.root.Anchored = true
		s.float = cf
		setState(s, "water")
	end
end

local function armsUp(char, on)
	local torso = char:FindFirstChild("Torso")
	for name, sign in { ["Right Shoulder"] = 1, ["Left Shoulder"] = -1 } do
		local j = torso and torso:FindFirstChild(name)
		if j and j:IsA("Motor6D") then
			local base = j:GetAttribute("RescueC0")
			if on and not base then
				j:SetAttribute("RescueC0", j.C0)
				j.C0 *= CFrame.Angles(0, 0, sign * math.rad(75))
			elseif not on and base then
				j.C0 = base
				j:SetAttribute("RescueC0", nil)
			end
		end
	end
end

local function letGo(s)
	local c = s.carrier
	if not c then return end
	s.carrier = nil
	carrying[c.player] = nil
	c.conn:Disconnect()
	if c.char.Parent then
		c.char:SetAttribute("RescueCarrying", nil)
		armsUp(c.char, false)
		Debris:AddItem(c.tag, 4)
		if c.root.Parent then c.root.RootPriority = c.priority end
		if c.hum.Parent and c.hum.WalkSpeed == c.slow then c.hum.WalkSpeed = c.speed end
	end
end

local function pickUp(s, player)
	if s.busy or s.carrier or carrying[player] or player:GetAttribute("CarryingSoldier") or player == s.player or not healthy(player) then return end
	if s.state ~= "land" and s.state ~= "water" then return end
	local char, hum, root = parts(player)
	if (root.Position - s.root.Position).Magnitude > PICK_DIST + 5 then return end
	carrying[player] = s
	local ready = separate(s)
	carrying[player] = nil
	if not ready then return end
	local nowChar, nowHum, nowRoot = parts(player)
	if not player.Parent or not healthy(player) or nowChar ~= char or nowHum ~= hum or nowRoot ~= root
		or (root.Position - s.root.Position).Magnitude > PICK_DIST + 5 then
		rest(s, s.root.Position, s.root.CFrame.LookVector)
		return
	end
	hum:UnequipTools()
	-- метка кровати: иначе ночью спасатель сам лёг бы спать, коснувшись её
	local tag = Instance.new("StringValue")
	tag.Name = "BedCooldown"
	tag.Parent = char
	local c = { player = player, char = char, hum = hum, root = root, tag = tag,
		priority = root.RootPriority, speed = hum.WalkSpeed, slow = hum.WalkSpeed * CARRY_SPEED }
	c.conn = char.ChildAdded:Connect(function(ch)
		if ch:IsA("Tool") then
			task.defer(function() if hum.Parent then hum:UnequipTools() end end)
		end
	end)
	s.carrier, carrying[player] = c, s
	root.RootPriority = 100      -- сборкой правит несущий, а не лежащий
	hum.WalkSpeed = c.slow
	armsUp(char, true)
	-- на руках: поперёк груди, лицом вверх
	local at = Vector3.new(0, 0.35, -1.7)
	local rel = CFrame.lookAt(at, at + Vector3.yAxis, Vector3.xAxis)
	s.root.CFrame = root.CFrame * rel
	local w = Instance.new("Weld")
	w.Name = "RescueCarry"
	w.Part0, w.Part1, w.C0, w.Parent = root, s.root, rel, s.root
	s.weld = w
	pcall(function() root:SetNetworkOwner(player) end)
	char:SetAttribute("RescueCarrying", s.player.Name)
	setState(s, "carried")
	print(("[Спасение] %s несёт %s, осталось %.1f с"):format(player.Name, s.player.Name, s.left))
end

local function drop(s)
	local c = s.carrier
	if not c then return end
	letGo(s)
	task.spawn(function()
		if not separate(s) then return end
		if c.player.Character == c.char and c.root.Parent == c.char then
			local cf = c.root.CFrame
			rest(s, (cf * CFrame.new(0, 0, -2)).Position, cf.LookVector)
		else
			rest(s, s.root.Position, s.root.CFrame.LookVector)
		end
	end)
end

-- Снять с тела всё, что навесили при падении.
local function release(s)
	letGo(s)
	detach(s)
	s.prompt:Destroy()
	Debris:AddItem(s.tag, 6)   -- спасённый встаёт над кроватью: ночью она усыпила бы его сразу
	for _, c in s.conns do c:Disconnect() end
	for part, was in s.body do
		if part.Parent then part.Massless, part.CollisionGroup = was[1], was[2] end
	end
	downed[s.player] = nil
	if s.char.Parent then
		for _, a in { "RescueState", "RescueLeft" } do s.char:SetAttribute(a, nil) end
		s.char:SetAttribute("Sleeping", false)
		local animate = s.char:FindFirstChild("Animate")
		if animate then animate.Disabled = false end
	end
end

local function chargeLife(player, char)
	if _G.TeamDeath then _G.TeamDeath(player, char) end
end

local function respawn(player, char)
	if not player.Parent or player.Character ~= char then return end
	_G.SnapshotDeathTools(player, char)
	player:LoadCharacter()
end

local function die(s, why)
	if downed[s.player] ~= s then return end
	print(("[Спасение] %s погиб: %s"):format(s.player.Name, why))
	final[s.char] = true
	release(s)
	if not s.char.Parent then return end
	local gone = false
	s.hum.Died:Once(function() gone = true end)
	s.char:SetAttribute("RescueOn", false)
	s.hum:SetStateEnabled(DEAD, true)
	s.hum.PlatformStand = false
	s.hum.Health = 0
	s.hum:ChangeState(DEAD)
	task.delay(0.5, function()
		if gone or not s.char.Parent then return end
		s.char:BreakJoints()
		task.wait(1.5)
		if gone or s.player.Character ~= s.char or not s.player.Parent then return end
		warn("[Спасение] Died не пришёл, возрождаю сам: " .. s.player.Name)
		chargeLife(s.player, s.char)
		respawn(s.player, s.char)
	end)
end

local function bedSpot(bed)
	if bed:IsA("Model") then return bed:GetBoundingBox() end
	return bed.CFrame, bed.Size
end

local function bedSupport(bed)
	local raft = workspace:FindFirstChild("Raft")
	local deck = raft and raft.PrimaryPart
	if not deck or bed.Parent ~= raft or bed:GetAttribute("Broken") then return nil end
	local part = bed:IsA("BasePart") and bed or bed.PrimaryPart or bed:FindFirstChildWhichIsA("BasePart", true)
	if not part or part:GetAttribute("Broken") or not part.AssemblyRootPart
		or part.AssemblyRootPart ~= deck.AssemblyRootPart then return nil end
	return part
end

local function nearBed(pos)
	local raft = workspace:FindFirstChild("Raft")
	local best, bestDist
	for _, bed in raft and raft:GetChildren() or {} do
		if bed.Name == "Bed" and (bed:IsA("Model") or bed:IsA("BasePart")) and bedSupport(bed) then
			local cf, size = bedSpot(bed)
			local d = (cf.Position - pos).Magnitude
			if d <= BED_DIST + math.max(size.X, size.Z) / 2 and (not bestDist or d < bestDist) then
				best, bestDist = bed, d
			end
		end
	end
	return best
end

-- Общие правила поднятия и кровати. У бойца нет Player и таймера смерти.
_G.CrewRescueRules={nearBed=nearBed,healthy=healthy,pick=PICK_DIST,time=BED_TIME,fraction=REVIVE_HEALTH,slow=CARRY_SPEED,
	available=function(p) return healthy(p) and not carrying[p] end}

local function revive(s, bed)
	local c = s.carrier
	letGo(s)
	setState(s, "bed")
	if not separate(s) then return end
	local part = bedSupport(bed)
	if not part or not c.player.Parent or c.player.Character ~= c.char or c.root.Parent ~= c.char
		or c.hum.Parent ~= c.char or not healthy(c.player) then
		rest(s, s.root.Position, s.root.CFrame.LookVector, bed)
		return
	end
	local cf, size = bedSpot(bed)
	local along = size.X >= size.Z and cf.RightVector or cf.LookVector
	s.root.CFrame = lying(cf.Position + Vector3.new(0, 0.5, 0), -along, false)
	local w = Instance.new("WeldConstraint")
	w.Name = "RescueHold"
	w.Part0, w.Part1, w.Parent = part, s.root, s.root
	s.weld = w
	local untilTime = os.clock() + BED_TIME
	repeat
		task.wait()
		if not current(s) then return end
		if bedSupport(bed) ~= part or s.weld ~= w or w.Parent ~= s.root or not w.Enabled
			or w.Part0 ~= part or w.Part1 ~= s.root or s.root.AssemblyRootPart ~= part.AssemblyRootPart then
			if separate(s) then rest(s, s.root.Position, s.root.CFrame.LookVector, bed) end
			return
		end
	until os.clock() >= untilTime
	if not separate(s) then return end
	if bedSupport(bed) ~= part then
		rest(s, s.root.Position, s.root.CFrame.LookVector, bed)
		return
	end
	cf, size = bedSpot(bed)
	along = size.X >= size.Z and cf.RightVector or cf.LookVector
	release(s)
	s.hum.Health = s.hum.MaxHealth * REVIVE_HEALTH
	local pos = cf.Position + Vector3.new(0, size.Y / 2 + 3, 0)
	s.root.CFrame = CFrame.lookAt(pos, pos + Vector3.new(along.X, 0, along.Z))
	local raft = workspace:FindFirstChild("Raft")
	local deck = raft and raft.PrimaryPart
	s.root.AssemblyLinearVelocity = deck and deck.AssemblyLinearVelocity or Vector3.zero
	s.root.AssemblyAngularVelocity = Vector3.zero
	s.hum.PlatformStand = false
	s.hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	pcall(function() s.root:SetNetworkOwner(s.player) end)
	refresh()
	print(("[Спасение] %s спас %s, жизнь команды цела"):format(c.player.Name, s.player.Name))
end

local function fall(player, char, hum)
	local root = char:FindFirstChild("HumanoidRootPart")
	if downed[player] or final[char] or not root then return end
	local s = { player = player, char = char, hum = hum, root = root, left = BLEED, body = {}, conns = {} }
	-- помечаем сразу: ниже есть ожидание, второй вызов не должен пройти
	downed[player] = s
	local held = carrying[player]
	if held then drop(held) end

	s.tag = Instance.new("StringValue")
	s.tag.Name = "BedCooldown"
	s.tag.Parent = char
	s.prompt = Instance.new("ProximityPrompt")
	s.prompt.Name = "RescuePrompt"
	s.prompt.ObjectText = player.DisplayName
	s.prompt.ActionText = "Взять на руки"
	s.prompt.HoldDuration = 0.6
	s.prompt.MaxActivationDistance = PICK_DIST
	s.prompt.RequiresLineOfSight = false
	s.prompt.Enabled = false
	s.prompt.Parent = root
	table.insert(s.conns, s.prompt.Triggered:Connect(function(who)
		if downed[player] == s then pickUp(s, who) end
	end))
	table.insert(s.conns, char.ChildAdded:Connect(function(ch)
		if ch:IsA("Tool") then
			task.defer(function() if hum.Parent and downed[player] == s then hum:UnequipTools() end end)
		end
	end))

	if not anyRescuer() then die(s, "спасать некому") return end

	-- при запрещённом Dead сильный удар уводит здоровье в минус (в Roblox было -900)
	if hum.Health ~= 0 then hum.Health = 0 end
	hum.Sit = false
	if char:GetAttribute("Sleeping") then
		hum.Jump = true   -- кровать отпускает лежащего по прыжку
		task.wait(0.25)
	elseif held then
		task.wait()
	end
	if not current(s) then return end
	hum:UnequipTools()
	isolateGroup()
	for _, p in char:GetDescendants() do
		if p:IsA("BasePart") then
			s.body[p] = { p.Massless, p.CollisionGroup }
			p.Massless, p.CollisionGroup = true, GROUP
		end
	end
	hum.PlatformStand = true
	char:SetAttribute("Sleeping", true)  -- глушит анимации (SleepPose) и урон воды
	char:SetAttribute("RescueLeft", BLEED)
	rest(s, root.Position, root.CFrame.LookVector)
	print(("[Спасение] %s упал (%s), %d с на помощь"):format(player.Name, s.state, BLEED))
end

local function watch(player)
	local function onChar(char)
		local hum = char:WaitForChild("Humanoid", 10)
		if not hum then return end
		refresh()
		hum.HealthChanged:Connect(function(hp)
			local s = downed[player]
			if s and s.char == char then
				if hp > 0 then hum.Health = 0 end
			elseif hp <= 0 and char:GetAttribute("RescueOn") then
				fall(player, char, hum)
			end
		end)
	end
	player.CharacterAdded:Connect(onChar)
	if player.Character then task.spawn(onChar, player.Character) end
end

Players.PlayerAdded:Connect(function(p) watch(p) refresh() end)
for _, p in Players:GetPlayers() do watch(p) end

_G.FinishRescueOnExit = function(player)
	local held = carrying[player]
	if held then drop(held) end
	local s = downed[player]
	if s then
		final[s.char] = true
		release(s)
		-- выход не спасает от потери жизни
		chargeLife(player, s.char)
	end
end

Players.PlayerRemoving:Connect(function(player)
	_G.FinishRescueOnExit(player)
	task.defer(refresh)
end)

remote.OnServerEvent:Connect(function(player, what)
	if what == "drop" and carrying[player] then
		drop(carrying[player])
	elseif what == "giveup" then
		local s = downed[player]
		if s and s.state and s.state ~= "bed" then die(s, "сдался") end
	end
end)

local lost = {}
Run.Heartbeat:Connect(function(dt)
	local rescuer = anyRescuer()
	for player, s in table.clone(downed) do
		if not current(s) then
			-- тело пропало (упало под карту): обычного Died уже не будет
			final[s.char] = true
			release(s)
			if player.Parent and player.Character == s.char then
				chargeLife(player, s.char)
				task.delay(Players.RespawnTime, respawn, player, s.char)
			end
			continue
		end
		if not s.state or s.busy or s.state == "bed" then continue end
		if s.state == "carried" then
			local c = s.carrier
			if not healthy(c.player) or c.player.Character ~= c.char then
				drop(s)
			else
				local bed = nearBed(c.root.Position)
				if bed then task.spawn(revive, s, bed) end
			end
			continue    -- кровь зажата, счётчик стоит
		end
		if not rescuer then die(s, "спасать некому") continue end
		s.left -= dt
		if s.left <= 0 then die(s, "не успели") continue end
		local n = math.ceil(s.left)
		if s.char:GetAttribute("RescueLeft") ~= n then s.char:SetAttribute("RescueLeft", n) end
		if s.float then
			s.root.CFrame = s.float + Vector3.new(0, math.sin(os.clock() * 1.6) * 0.25, 0)
		end
	end
	-- с запрещённым Dead игрок, выпавший под карту, завис бы навсегда
	for _, p in Players:GetPlayers() do
		local char, hum, root = parts(p)
		if char and hum and not root and char:GetAttribute("RescueOn") and not downed[p] and not final[char] then
			lost[p] = (lost[p] or 0) + dt
			if lost[p] > 2 then
				lost[p] = nil
				final[char] = true
				chargeLife(p, char)
				respawn(p, char)
			end
		else
			lost[p] = nil
		end
	end
end)

print("[Спасение] готово")
