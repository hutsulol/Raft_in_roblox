--[[
	ПИРАТ ЯДОВИТОГО ОСТРОВА: скрытность, тревога, бой и освобождение пленного.

	Состояние пирата живёт в атрибутах модели (PirateState и время смены), клиенты по
	нему ставят позы и звуки.

	Пока пират в сцене, его корень заякорен и сервер каждый кадр ставит его туда же, где
	его рисуют клиенты. Вне сцены пират — обычный физический гуманоид: ходит через
	Humanoid:MoveTo, упирается в стены и камни, а его детали на сервере стоят там же,
	где их видит игрок. Поэтому пули и топор попадают туда, куда целились.

	Скрытно: любой удар по ничего не подозревающему пирату убивает сразу.
	Заметил игрока (клиент заполнил шкалу) — рация, бой; подошли во время звонка —
	бежит и зовёт подмогу на бегу. Тревога урезает награду миссии вдвое.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")
local Workspace = game:GetService("Workspace")

local Scene = require(ReplicatedStorage:WaitForChild("StartCoveCaptiveScene"))

local ISLAND_NAME = "StartIsle_SCENE"
local QUEST = "poisoncove_pirate"
local RADIO_TIME = 4.4         -- испуг, поиск рации по карманам, звонок (тайминг поз у клиента)
local STARTLE_TIME, STARTLE_BACK = 0.35, 1.7 -- заметив игрока, отскакивает назад
local FLEE_TIME = 3.8          -- бег с рацией, если к нему подошли во время звонка
local FLEE_TRIGGER = 9         -- ближе этого во время звонка — убегает
local CHASE_SPEED, FLEE_SPEED, WALK_SPEED, SEARCH_SPEED = 15, 16, 7, 10
local STOP_DIST = 2.6          -- ближе к цели не лезет, чтобы не толкать игрока
local ATTACK_RANGE, HIT_RANGE = 6, 7
local ATTACK_COOLDOWN, ATTACK_DAMAGE = 1.15, 12
local HIT_DELAY = 0.3          -- удар доходит до цели на этой доле замаха (как у клиента)
local ATTACK_KINDS = 3         -- рубящий сверху, горизонтальный, колющий
local LOSE_TARGET = 95         -- дальше — пират перестаёт преследовать
local RETURN_TIMEOUT = 20      -- не дошёл до сцены — ставим на место
local FREE_TIME = 5.2          -- длина освобождения пленного
-- Здоровье пирата считает этот скрипт: Humanoid держим с огромным запасом, чтобы
-- чужой урон (пушечное ядро бьёт на 100) не убивал его в обход правил ниже.
local PIRATE_HP = 100
local BODY_SHOT = 30           -- пуля в тело: 4 попадания (3 с улучшенным оружием)
local REVOLVER_MULT = 1 / 5    -- базовый множитель пули револьвера (RevolverServer)
local HUM_RESERVE = 1e4

local remote = Instance.new("RemoteEvent")
remote.Name = "PoisonCovePirate"
remote.Parent = ReplicatedStorage

local current

local function missionPlayers()
	local list = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr:GetAttribute("PoisonCoveMissionActive") then table.insert(list, plr) end
	end
	return list
end

local function credit(eventType)
	if typeof(_G.OnQuestEvent) ~= "function" then return end
	for _, plr in ipairs(missionPlayers()) do pcall(_G.OnQuestEvent, plr, eventType, 1) end
end

local function aliveRoot(plr)
	if not plr or plr.Parent ~= Players then return nil end
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hum and hrp and hum.Health > 0 then return hrp, hum end
	return nil
end

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

local BODY = { Head = true, Torso = true, ["Left Arm"] = true, ["Right Arm"] = true, ["Left Leg"] = true, ["Right Leg"] = true }

local function bind(island)
	local folder = island:WaitForChild("StartCoveActors", 60)
	local pm = folder and folder:WaitForChild("Pirate_StationKeeper", 60)
	local cm = folder and folder:WaitForChild("Captive_Prisoner", 60)
	if not (pm and cm) then return end
	while island.Parent and island:GetAttribute("CaptiveSceneStartedAt") == nil do task.wait(0.2) end
	if not island.Parent then return end

	local hum, root = pm:FindFirstChildOfClass("Humanoid"), pm:WaitForChild("HumanoidRootPart")
	local captiveHum = cm:FindFirstChildOfClass("Humanoid")
	hum.BreakJointsOnDeath = false
	hum.MaxHealth, hum.Health = HUM_RESERVE, HUM_RESERVE
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	local hp = PIRATE_HP
	pm:SetAttribute("HP", hp)
	hum.AutoRotate = true
	hum.HipHeight = 0
	-- Без PrimaryPart точка модели (GetPivot) стоит там, где пирата поставили в Studio:
	-- топор мерил конус до неё и промахивался по живому пирату.
	pm.PrimaryPart = root
	-- Тело ловит пули и удары. Со стенами и камнями сталкивается только корневая
	-- коробка: у этого рига она шире туловища, а туловище и голова, оставаясь
	-- твёрдыми, цеплялись за трубы и землю, и пират вставал намертво.
	for _, part in ipairs(pm:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanQuery, part.CanTouch = true, true
			if part ~= root then part.Anchored = false end
			if BODY[part.Name] and part.Parent == pm then
				part.CanCollide, part.Massless = false, false
			elseif part ~= root then
				part.CanCollide, part.Massless = false, true
			end
		end
	end
	root.CanCollide = true
	-- Пленного не бьют ни пули, ни мачете.
	cm:SetAttribute("RaftFriendly", true)
	if captiveHum then
		captiveHum.BreakJointsOnDeath = false
		captiveHum.HealthChanged:Connect(function()
			if captiveHum.Health < captiveHum.MaxHealth then captiveHum.Health = captiveHum.MaxHealth end
		end)
	end

	local scene = Scene.new(pm, cm, island)
	local startedAt = island:GetAttribute("CaptiveSceneStartedAt")
	local env = RaycastParams.new()
	env.FilterType = Enum.RaycastFilterType.Include
	local ground = {}
	for _, name in ipairs({ "Ground", "Shore", "Interior", "Rocks" }) do
		local f = island:FindFirstChild(name)
		if f then table.insert(ground, f) end
	end
	env.FilterDescendantsInstances = ground

	local function sceneRoot(now)
		return scene:evaluate((now - startedAt) % Scene.Length).root
	end

	-- Физика: в сцене и в мёртвом виде корень заякорен, в бою пират ходит сам.
	local physical = nil
	local function setPhysical(on)
		if physical == on then return end
		physical = on
		root.Anchored = not on
		if on then
			pcall(function() root:SetNetworkOwner(nil) end)
			hum:ChangeState(Enum.HumanoidStateType.Running)
		else
			root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
		end
	end

	local state, stateAt = nil, 0
	local target, lastAttack, attackCount = nil, 0, 0
	local align -- поворот лицом к цели (см. setFacing)
	local SPEEDS = { Flee = FLEE_SPEED, Return = WALK_SPEED, Search = SEARCH_SPEED }
	local function setState(name)
		state, stateAt = name, Workspace:GetServerTimeNow()
		setPhysical(name == "Combat" or name == "Flee" or name == "Return" or name == "Search")
		if not physical then
			hum:MoveTo(root.Position)
			if align then align.Enabled = false end
			hum.AutoRotate = true
		end
		hum.WalkSpeed = SPEEDS[name] or CHASE_SPEED
		pm:SetAttribute("PirateState", name)
		pm:SetAttribute("PirateStateAt", stateAt)
		pm:SetAttribute("PirateCF", root.CFrame)
	end
	if Workspace:GetAttribute("CoveCaptiveFreed") then cm:SetAttribute("Freed", true) end
	local dead = Workspace:GetAttribute("CovePirateDead") or pm:GetAttribute("PirateState") == "Dead" or cm:GetAttribute("Freed")
	setState(dead and "Dead" or "Scene")

	local function groundAt(pos)
		local hit = Workspace:Raycast(Vector3.new(pos.X, root.Position.Y + 12, pos.Z), Vector3.new(0, -40, 0), env)
		return hit and hit.Position.Y or nil
	end
	-- чемодан, с которым пленный потом придёт на плот (EarlyStart)
	if require(ReplicatedStorage:WaitForChild("EarlyStart")).ENABLED then
		require(ReplicatedStorage:WaitForChild("CaptiveSuitcase")).placeNear(island, cm, groundAt)
	end

	-- ПОВОРОТ. Пока пират ходит сам, его не крутим через CFrame (это и давало рывки
	-- и «телепорты»): лицом к цели его плавно разворачивает AlignOrientation.
	local faceAtt = Instance.new("Attachment")
	faceAtt.Name = "PirateFaceAttachment"
	faceAtt.Parent = root
	align = Instance.new("AlignOrientation")
	align.Name = "PirateFacing"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = faceAtt
	align.MaxTorque, align.Responsiveness = 1e6, 22
	align.Enabled = false
	align.Parent = root
	local function setFacing(dir)
		local d = dir and flat(dir)
		if d and d.Magnitude > 0.05 then
			align.CFrame = CFrame.lookAt(Vector3.zero, d.Unit)
			align.Enabled = true
			hum.AutoRotate = false
		else
			align.Enabled = false
			hum.AutoRotate = true
		end
	end

	-- НАВИГАЦИЯ. Цель видно напрямую — идёт прямо; иначе по пути PathfindingService.
	-- Шаг, который уводит с суши (вода, обрыв), не делает никогда.
	local path = PathfindingService:CreatePath({ AgentRadius = 1.6, AgentHeight = 5.5, AgentCanJump = true, WaypointSpacing = 3 })
	local route = { points = nil, index = 0, goal = nil, at = 0, failedAt = nil }
	local sight = RaycastParams.new()
	sight.FilterType = Enum.RaycastFilterType.Exclude
	sight.RespectCanCollide = true
	local function setSightFilter()
		local list = { pm, island:FindFirstChild("Ground"), island:FindFirstChild("Shore") }
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.Character then table.insert(list, plr.Character) end
		end
		sight.FilterDescendantsInstances = list
	end
	local function clearLine(goal)
		setSightFilter()
		-- Лучи на уровне пояса, колен и щиколоток: низкая труба тоже преграда.
		for _, h in ipairs({ 0, -1.5, -2.5 }) do
			local from = root.Position + Vector3.new(0, h, 0)
			local to = Vector3.new(goal.X, from.Y, goal.Z)
			if Workspace:Raycast(from, to - from, sight) then return false end
		end
		return math.abs(goal.Y - root.Position.Y) < 4
	end
	-- Видит ли пират игрока глазами (от головы до головы).
	local function canSee(hrp)
		setSightFilter()
		local eye = (pm:FindFirstChild("Head") or root).Position
		local to = hrp.Position + Vector3.new(0, 1.5, 0)
		return Workspace:Raycast(eye, to - eye, sight) == nil
	end
	local function safeStep(dir, len)
		return groundAt(root.Position + dir.Unit * math.min(len or 3, dir.Magnitude)) ~= nil
	end
	local function stop()
		hum:MoveTo(root.Position)
	end
	-- Возвращает "direct", "path", "wait" (путь считается), "nopath" или "edge".
	local function navTo(goal)
		local dir = flat(goal - root.Position)
		if dir.Magnitude < 0.6 then
			stop()
			return "direct"
		end
		if clearLine(goal) then
			route.points = nil
			if not safeStep(dir, 3.5) then
				stop()
				return "edge"
			end
			hum:MoveTo(goal)
			return "direct"
		end
		local now = os.clock()
		-- Путь считается в отдельной задаче: ComputeAsync ждёт, а Heartbeat ждать не должен.
		if not route.busy and (not route.points or now - route.at > 0.7 or (route.goal - goal).Magnitude > 4) then
			route.busy, route.at, route.goal = true, now, goal
			task.spawn(function()
				local ok = pcall(function() path:ComputeAsync(root.Position, goal) end)
				if ok and path.Status == Enum.PathStatus.Success then
					route.points, route.index, route.failedAt = path:GetWaypoints(), 2, nil
				else
					route.points = nil
					route.failedAt = route.failedAt or os.clock()
				end
				route.busy = false
			end)
		end
		local pts = route.points
		if not pts then
			stop()
			return route.failedAt and "nopath" or "wait"
		end
		while route.index < #pts and flat(pts[route.index].Position - root.Position).Magnitude < 1.8 do
			route.index += 1
		end
		local wp = pts[math.min(route.index, #pts)]
		if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
		local step = flat(wp.Position - root.Position)
		if step.Magnitude > 0.3 and not safeStep(step, 2.5) then
			stop()
			return "edge"
		end
		hum:MoveTo(wp.Position)
		return "path"
	end
	local function faceToward(pos)
		local look = flat(pos - root.Position)
		if look.Magnitude > 0.01 then root.CFrame = CFrame.lookAt(root.Position, root.Position + look.Unit) end
	end
	local function nearestPlayer(range)
		local best, bestD
		for _, plr in ipairs(Players:GetPlayers()) do
			local hrp = aliveRoot(plr)
			if hrp then
				local d = (hrp.Position - root.Position).Magnitude
				if d < range and (not bestD or d < bestD) then best, bestD = plr, d end
			end
		end
		return best, bestD
	end
	-- Точка бегства: прочь от игрока, а если там вода — вбок.
	local function fleePoint(from)
		local away = flat(root.Position - from)
		away = away.Magnitude > 0.1 and away.Unit or root.CFrame.LookVector
		for _, turn in ipairs({ 0, 0.7, -0.7, 1.4, -1.4, 2.1, -2.1 }) do
			local p = root.Position + (CFrame.Angles(0, turn, 0) * away) * 10
			if groundAt(p) and groundAt(root.Position + (CFrame.Angles(0, turn, 0) * away) * 4) then return p end
		end
		return root.Position
	end

	local function enableFree()
		if cm:GetAttribute("Freed") or cm:FindFirstChild("FreeCaptivePrompt", true) then return end
		local att = Instance.new("Attachment")
		att.Name = "FreeCaptiveAttachment"
		att.Parent = cm:FindFirstChild("Torso") or cm.PrimaryPart
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "FreeCaptivePrompt"
		prompt.ActionText, prompt.ObjectText = "Развязать", "Пленный"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance, prompt.HoldDuration = 10, 0
		prompt.RequiresLineOfSight = false
		prompt.Parent = att
	end
	if dead then
		pm:SetAttribute("HP", 0)
		hum.Health = 0
		enableFree()
	end

	local function die()
		if state == "Dead" then return end
		local silent = state == "Scene"
		pm:SetAttribute("HP", 0)
		setState("Dead")
		if _G.NightSummary then _G.NightSummary:kill(pm) end
		island:SetAttribute("PirateKilledSilently", silent)
		Workspace:SetAttribute("CovePirateDead", true)
		credit("kill:CovePirate")
		-- Сабля выпадает из руки и падает на землю рядом.
		local grip = pm:FindFirstChild("RightGrip", true)
		local blade = grip and grip.Part1
		if blade and blade:IsDescendantOf(pm) then
			local holder = blade
			while holder.Parent ~= pm do holder = holder.Parent end
			grip:Destroy()
			holder.Parent = island
			for _, part in ipairs(holder:IsA("BasePart") and { holder } or holder:GetDescendants()) do
				if part:IsA("BasePart") then
					part.Anchored, part.Massless = false, false
					part.CanCollide = part == blade
					part.CanTouch, part.CanQuery = false, false
				end
			end
			pcall(function() blade:SetNetworkOwner(nil) end)
			blade.AssemblyLinearVelocity = root.CFrame.RightVector * 7 + Vector3.new(0, 6, 0)
			blade.AssemblyAngularVelocity = root.CFrame.LookVector * 9
			-- Улёгшуюся саблю замораживаем: дальше её не толкает ни игрок, ни волна.
			task.delay(4, function()
				if blade.Parent then blade.Anchored = true end
			end)
		end
		enableFree()
		print(("[Ядовитый остров] пират убит %s"):format(silent and "тихо" or "в бою"))
	end

	-- В бою пуля в голову убивает сразу, в тело наносит BODY_SHOT.
	-- Касание пули о пирата ловить нельзя: ShipCombat уничтожает пулю в её собственном
	-- Touched, и сигнал от детали пирата часто не приходит. Поэтому сервер сам следит
	-- за летящими пулями и помнит, где каждая была в последнем кадре.
	local headPart = pm:FindFirstChild("Head")
	local bullets = {}
	local function trackBullet(part)
		if part.Name ~= "Bullet_Cannon" or not part:IsA("BasePart") then return end
		task.defer(function()
			if not part.Parent or not part:GetAttribute("NoExplode") then return end
			local creator = part:FindFirstChild("creator")
			bullets[part] = { pos = part.Position, at = os.clock(), mult = part:GetAttribute("DmgMult") or REVOLVER_MULT,
				shooter = creator and creator.Value }
		end)
	end
	local bulletConn = Workspace.ChildAdded:Connect(trackBullet)
	local bulletBeat = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for part, b in pairs(bullets) do
			if part.Parent then
				b.pos, b.at = part.Position, now
			elseif now - b.at > 0.5 then
				bullets[part] = nil
			end
		end
	end)
	pm.Destroying:Connect(function()
		bulletConn:Disconnect()
		bulletBeat:Disconnect()
	end)
	-- Пуля, которая только что исчезла рядом с пиратом, — та, что попала.
	local function bulletThatHit()
		local best, bestD
		local now = os.clock()
		for part, b in pairs(bullets) do
			if not part.Parent and now - b.at < 0.3 then
				local d = (b.pos - root.Position).Magnitude
				if d < 10 and (not bestD or d < bestD) then best, bestD = b, d end
			end
		end
		if best then
			for part, b in pairs(bullets) do if b == best then bullets[part] = nil end end
			-- Голова: выше нижнего края головы (пуля летит почти горизонтально).
			best.head = headPart ~= nil and best.pos.Y > headPart.Position.Y - headPart.Size.Y * 0.5 - 0.15
		end
		return best
	end
	local adjusting = false
	local function resolveHit(dmg)
		if state == "Dead" then return end
		local bullet = bulletThatHit()
		if bullet then
			if bullet.head then
				hp = 0
			else
				hp -= BODY_SHOT * math.max(1, bullet.mult / REVOLVER_MULT)
			end
		else
			hp -= dmg
		end
		pm:SetAttribute("HP", math.max(0, hp))
		if hp > 0 then
			pm:SetAttribute("HurtAt", Workspace:GetServerTimeNow())
			-- Ранили, пока он искал игрока или шёл назад: снова в бой.
			if state == "Search" or state == "Return" then
				local shooter = bullet and bullet.shooter
				target = (typeof(shooter) == "Instance" and shooter:IsA("Player") and shooter) or nearestPlayer(80) or target
				if target then setState("Combat") end
			end
		end
		if hp <= 0 then
			die()
			adjusting = true
			hum.Health = 0
			adjusting = false
		end
	end
	hum.HealthChanged:Connect(function(health)
		if adjusting or state == "Dead" then return end
		-- В сцене любое попадание смертельно. До следующего кадра не ждём:
		-- за это время может прийти сигнал тревоги.
		if health <= 0 or (health < HUM_RESERVE and state == "Scene") then
			die()
			if health > 0 then hum.Health = 0 end
			return
		end
		local dmg = HUM_RESERVE - health
		if dmg <= 0 then return end
		-- Урон вернули сразу, а засчитаем его кадром позже: касание пули о голову
		-- в этом же шаге физики может прийти и после самого урона.
		adjusting = true
		hum.Health = HUM_RESERVE
		adjusting = false
		task.spawn(function()
			RunService.Heartbeat:Wait()
			resolveHit(dmg)
		end)
	end)
	hum.Died:Connect(die)

	local radioFrom
	local function alarmBy(plr)
		if state ~= "Scene" then return end
		target = plr
		-- Второй раз по рации не звонит: тревога уже поднята, сразу в бой.
		if pm:GetAttribute("AlarmBy") then
			setState("Combat")
			return
		end
		for _, p in ipairs(missionPlayers()) do
			p:SetAttribute("PoisonCoveMissionFailed", true)
			p:SetAttribute("QuestRewardHalf_" .. QUEST, true)
		end
		pm:SetAttribute("AlarmBy", plr.UserId)
		radioFrom = root.CFrame
		setState("Radio")
		print(("[Ядовитый остров] %s замечен — тревога, награда вдвое меньше"):format(plr.Name))
	end
	current = {
		island = island, pm = pm, cm = cm, root = root,
		state = function() return state end,
		alarm = alarmBy,
	}

	-- Тест в Studio: вернуть пирата в сцену или убить его.
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("PoisonCovePirateTest"):Connect(function()
			local cmd = Workspace:GetAttribute("PoisonCovePirateTest")
			Workspace:SetAttribute("PoisonCovePirateTest", nil)
			if cmd == "reset" and state ~= "Dead" then
				target = nil
				setState("Scene")
			elseif cmd == "kill" then
				hum.Health = 0
			end
		end)
	end

	local function tryAttack(now, dist)
		if dist > ATTACK_RANGE or now - lastAttack < ATTACK_COOLDOWN then return false end
		lastAttack = now
		attackCount += 1
		-- Вид удара по кругу: клиенты играют разные замахи, ноги при этом бегут дальше.
		pm:SetAttribute("AttackKind", (attackCount - 1) % ATTACK_KINDS + 1)
		pm:SetAttribute("AttackAt", now)
		local victim = target
		task.delay(HIT_DELAY, function()
			local h, vh = aliveRoot(victim)
			if state == "Combat" and h and (h.Position - root.Position).Magnitude <= HIT_RANGE and canSee(h) then
				vh:TakeDamage(ATTACK_DAMAGE)
			end
		end)
		return true
	end

	-- ПАМЯТЬ БОЯ: где последний раз видел игрока, с какой стороны обходит, когда отступает.
	local brain = {
		seenAt = 0, seenPos = nil, side = 1, sideAt = 0, backUntil = 0, holdSince = nil,
		lookAround = nil, safePos = root.Position, wetSince = nil, recoverFrom = nil, recoverTo = nil, resume = "Combat",
	}
	local SIGHT_LOST = 4           -- столько секунд не видит игрока — идёт туда, где видел
	local SEARCH_LOOK = 3.5        -- на месте осматривается столько секунд
	local HOLD_GIVEUP = 8          -- игрок недоступен (на вышке и т.п.) — столько ждёт внизу
	local CLOSE = 9                -- ближе — бой лицом к игроку, с обходом сбоку
	local RECOVER_TIME = 1.0       -- выбирается из воды на берег

	-- Последняя точка на суше: туда пират выбирается, если оказался в воде.
	local function trackSafety(now)
		local gy = groundAt(root.Position)
		local grounded = gy and root.Position.Y - gy < 4.5 and hum.FloorMaterial ~= Enum.Material.Air
			and hum.FloorMaterial ~= Enum.Material.Water and hum:GetState() ~= Enum.HumanoidStateType.Swimming
		if grounded then
			brain.wetSince = nil
			brain.safePos = root.Position
			return false
		end
		brain.wetSince = brain.wetSince or now
		return now - brain.wetSince > 0.6
	end
	local function startRecover()
		brain.resume = state == "Flee" and "Combat" or state
		brain.recoverFrom = root.CFrame
		local to = brain.safePos
		local gy = groundAt(to)
		brain.recoverTo = Vector3.new(to.X, (gy or to.Y - 3.24) + 3.24, to.Z)
		setState("Recover")
	end

	local accum, moveAccum, sightAccum = 0, 0, 0
	local visible = false
	local connection
	connection = RunService.Heartbeat:Connect(function(dt)
		if not (island.Parent and pm.Parent) then
			connection:Disconnect()
			if current and current.island == island then current = nil end
			return
		end
		local now = Workspace:GetServerTimeNow()
		local since = now - stateAt
		if state == "Scene" then
			-- Каждый кадр: заякоренный корень стоит ровно там, где клиенты рисуют пирата.
			root.CFrame = sceneRoot(now)
			return
		end
		if state == "Dead" then return end
		accum += dt
		if accum >= 0.05 then
			accum = 0
			pm:SetAttribute("PirateCF", root.CFrame)
		end
		moveAccum += dt
		local steer = moveAccum >= 0.1
		if steer then moveAccum = 0 end

		if physical and steer and state ~= "Recover" and trackSafety(now) then
			startRecover()
			return
		end

		if state == "Radio" then
			local hrp = target and aliveRoot(target)
			-- Испуг: отскок назад от игрока, если позади суша.
			if radioFrom and since < STARTLE_TIME + 0.05 then
				local k = math.clamp(since / STARTLE_TIME, 0, 1)
				k = 1 - (1 - k) ^ 2
				local away = hrp and flat(radioFrom.Position - hrp.Position) or -flat(radioFrom.LookVector)
				away = away.Magnitude > 0.01 and away.Unit or Vector3.zero
				local to = radioFrom.Position + away * STARTLE_BACK
				if groundAt(to) then
					local pos = radioFrom.Position:Lerp(to, k) + Vector3.new(0, math.sin(math.pi * k) * 0.45, 0)
					root.CFrame = CFrame.new(pos) * root.CFrame.Rotation
				end
			end
			if hrp then faceToward(hrp.Position) end
			local near = nearestPlayer(FLEE_TRIGGER)
			if near and since > STARTLE_TIME and since < RADIO_TIME - 0.4 then
				target = near
				setState("Flee")
			elseif since >= RADIO_TIME then
				setState("Combat")
			end
		elseif state == "Recover" then
			-- Выбирается на берег: дугой вверх и вперёд к последней точке на суше.
			local k = math.clamp(since / RECOVER_TIME, 0, 1)
			local e = k * k * (3 - 2 * k)
			local from, to = brain.recoverFrom.Position, brain.recoverTo
			local pos = from:Lerp(to, e) + Vector3.new(0, math.sin(math.pi * k) * 1.6, 0)
			local look = flat(to - from)
			root.CFrame = look.Magnitude > 0.05 and CFrame.lookAt(pos, pos + look.Unit) or CFrame.new(pos) * root.CFrame.Rotation
			if k >= 1 then
				brain.wetSince = nil
				setState(brain.resume == "Recover" and "Combat" or brain.resume)
			end
		elseif state == "Flee" then
			local near = nearestPlayer(60) or target
			local hrp = near and aliveRoot(near)
			setFacing(nil)
			if steer and hrp then navTo(fleePoint(hrp.Position)) end
			if since >= FLEE_TIME then setState("Combat") end
		elseif state == "Combat" then
			-- Только что вступил в бой: считаем, что игрока видит.
			if brain.combatAt ~= stateAt then
				brain.combatAt, brain.seenAt, visible = stateAt, now, true
			end
			local hrp = target and aliveRoot(target)
			if not hrp or (hrp.Position - root.Position).Magnitude > LOSE_TARGET then
				target = nearestPlayer(LOSE_TARGET)
				hrp = target and aliveRoot(target)
			end
			if not hrp then
				setFacing(nil)
				stop()
				if brain.seenPos then
					brain.lookAround = nil
					setState("Search")
				else
					setState("Return")
				end
				return
			end
			sightAccum += dt
			if sightAccum >= 0.25 then
				sightAccum = 0
				visible = canSee(hrp)
			end
			local offset = hrp.Position - root.Position
			local dist = flat(offset).Magnitude
			if visible or dist < 6 then
				brain.seenAt, brain.seenPos = now, hrp.Position
			elseif now - brain.seenAt > SIGHT_LOST and brain.seenPos then
				-- Потерял из виду: идёт туда, где видел в последний раз.
				brain.lookAround = nil
				setState("Search")
				return
			end
			-- Вблизи держится лицом к игроку и обходит его то слева, то справа.
			if dist < CLOSE then setFacing(offset) else setFacing(nil) end
			if now - brain.sideAt > 2.6 then
				brain.sideAt, brain.side = now, (math.random() < 0.5) and -1 or 1
			end
			if tryAttack(now, dist) and math.random() < 0.35 then
				-- После удара иногда отходит на шаг, чтобы не прилипать к игроку.
				brain.backUntil = now + HIT_DELAY + 0.45
			end
			if not steer then return end
			if now < brain.backUntil and now - lastAttack > HIT_DELAY then
				local back = -flat(offset)
				if back.Magnitude > 0.05 and safeStep(back, 2.5) then
					navTo(root.Position + back.Unit * 4)
				else
					stop()
				end
				return
			end
			local goal = hrp.Position + flat(hrp.AssemblyLinearVelocity) * 0.2
			if dist < CLOSE and dist > ATTACK_RANGE * 0.7 then
				local perp = flat(offset).Unit:Cross(Vector3.yAxis) * brain.side
				goal += perp * 2
			end
			if dist <= STOP_DIST then
				stop()
				brain.holdSince = nil
				return
			end
			local status = navTo(goal)
			if RunService:IsStudio() then -- отладка навигации, в игре не шлём
				pm:SetAttribute("PirateNav", status .. (route.points and (" " .. route.index .. "/" .. #route.points) or ""))
			end
			if status == "nopath" or status == "edge" then
				-- Игрок там, куда не дойти (вышка, лодка, вода): ждём внизу лицом к нему.
				brain.holdSince = brain.holdSince or now
				setFacing(offset)
				if now - brain.holdSince > HOLD_GIVEUP then
					brain.holdSince = nil
					setState("Return")
				end
			else
				brain.holdSince = nil
			end
		elseif state == "Search" then
			setFacing(nil)
			if not brain.seenPos then setState("Return") return end
			local near = nearestPlayer(30)
			local nhrp = near and aliveRoot(near)
			if nhrp and canSee(nhrp) then
				target = near
				brain.seenAt, brain.seenPos = now, nhrp.Position
				setState("Combat")
				return
			end
			if not brain.lookAround then
				if steer then
					local status = navTo(brain.seenPos)
					if flat(brain.seenPos - root.Position).Magnitude < 2.5 or status == "nopath" or status == "edge" or since > 12 then
						stop()
						brain.lookAround = now
					end
				end
			elseif now - brain.lookAround > SEARCH_LOOK then
				setState("Return")
			end
		elseif state == "Return" then
			-- Шагом обратно к пленному; дошёл — сцена продолжается с того места, где он сейчас по сюжету.
			setFacing(nil)
			local goal = sceneRoot(now + 0.5).Position
			if flat(goal - root.Position).Magnitude < 1.5 or since > RETURN_TIMEOUT then
				setState("Scene")
			elseif steer then
				navTo(goal)
			end
			local near = nearestPlayer(18)
			local nhrp = near and aliveRoot(near)
			if nhrp and since > 1 and canSee(nhrp) then
				target = near
				brain.seenAt, brain.seenPos = now, nhrp.Position
				setState("Combat")
			end
		end
	end)
end

remote.OnServerEvent:Connect(function(player, action)
	local c = current
	if not c or typeof(action) ~= "string" then return end
	local hrp = aliveRoot(player)
	if not hrp then return end
	if action == "alarm" then
		if not player:GetAttribute("PoisonCoveMissionActive") then return end
		if (hrp.Position - c.root.Position).Magnitude > 80 then return end
		c.alarm(player)
	elseif action == "freeStart" then
		local cm = c.cm
		if c.state() ~= "Dead" or cm:GetAttribute("Freed") or cm:GetAttribute("FreeBy") then return end
		local torso = cm:FindFirstChild("Torso")
		if not torso or (hrp.Position - torso.Position).Magnitude > 14 then return end
		cm:SetAttribute("FreeBy", player.UserId)
		cm:SetAttribute("FreeAt", Workspace:GetServerTimeNow())
		local prompt = cm:FindFirstChild("FreeCaptivePrompt", true)
		if prompt then prompt.Enabled = false end
		task.delay(FREE_TIME, function()
			if not cm.Parent then return end
			cm:SetAttribute("Freed", true)
			Workspace:SetAttribute("CoveCaptiveFreedBy", player.UserId)
			Workspace:SetAttribute("CoveCaptiveFreed", true)
			if typeof(_G.StartDialogue) == "function" then pcall(_G.StartDialogue, player, "CaptiveFollows") end
			credit("freed:CoveCaptive")
			for _, p in ipairs(missionPlayers()) do p:SetAttribute("PoisonCoveMissionActive", false) end
			print(("[Ядовитый остров] %s освободил пленного"):format(player.Name))
		end)
	end
end)

Workspace.ChildAdded:Connect(function(child)
	if child.Name == ISLAND_NAME and child:IsA("Model") then task.spawn(bind, child) end
end)
for _, child in ipairs(Workspace:GetChildren()) do
	if child.Name == ISLAND_NAME and child:IsA("Model") then task.spawn(bind, child) end
end
