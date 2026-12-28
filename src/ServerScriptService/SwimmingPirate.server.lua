-- SwimmingPirate.server.lua
-- Пловцы и охранники с катеров. В воде и на дуге ведём корень, на палубе — Humanoid.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local EnemyHealthBar    = require(ReplicatedStorage:WaitForChild("EnemyHealthBar"))
local WaterSpawn        = require(ReplicatedStorage:WaitForChild("WaterSpawn"))
local AssetFind         = require(ReplicatedStorage:WaitForChild("AssetFind"))
local HarpoonFlight     = require(ReplicatedStorage:WaitForChild("HarpoonFlight"))
local MarineCrew        = require(ReplicatedStorage:WaitForChild("MarineCrew"))
local CrewClips         = require(ReplicatedStorage:WaitForChild("CrewClips"))
local MuzzleFX          = require(ReplicatedStorage:WaitForChild("MuzzleFX"))
local CombatSounds      = require(ReplicatedStorage:WaitForChild("CombatSounds"))

local Brain = require(script.Parent:WaitForChild("BoarderBrain"))
local Fire = require(script.Parent:WaitForChild("MarineFire"))
local Combat = require(script.Parent:WaitForChild("CombatBoat"))
local damageWithSource = require(script.Parent:WaitForChild("DamageWithSource"))

local TEMPLATE          = "Swimming_Hero"
local SPAWN_INTERVAL    = 30     -- seconds between spawn attempts
local MAX_ACTIVE        = 1      -- max swimmers at once
local SPAWN_MARGIN      = 100    -- how far BEYOND the raft's edge they surface (было 40 — слишком близко, атаковали сразу)
                                --  — при скорости 11 и ночи в 30с пират просто НЕ УСПЕВАЛ доплыть
                                --  до уплывающего плота; 40 = виден издали, но гарантированно доплывает
local SUBMERGE_DEPTH    = 7      -- spawn this far UNDER the water, then rise
local EMERGE_TIME       = 1.3    -- seconds to rise from underwater to the surface
local SWIM_Y_OFFSET     = 1      -- swim with the head/shoulders above water (so it's visible)
local SWIM_SPEED        = Brain.SWIM_SPEED
local BOARD_TIME        = Brain.BOARD_TIME
local SPRINT_SPEED      = 15
local WALK_SPEED        = Brain.WALK_SPEED
local ATTACK_DAMAGE     = 12
local OBSTACLE_HP       = 120    -- HP on first hit; at ATTACK_DAMAGE (12) that's ~10 hits to destroy
local OBSTACLE_REACH    = 3.5    -- a wall/building this close in its path gets smashed instead of blocking it
local PIRATE_HP         = 100
local GIB_SPEED         = 32     -- on death the corpse parts fly this fast, away from the attacker
local GIB_UP            = 16     -- + an upward kick
local PIRATE_DROP       = 2      -- Pirate coins dropped on death
-- На рассвете отзываем и пловцов, и бывших охранников. По одному состоянию
-- на модель, в том числе после повторного захода из воды.
local active, serial, dawn = {}, 0, 0
local grace = Fire.grace
local function watchPlayer(player)
	local function protect(char)
		grace[char] = os.clock() + Brain.GRACE
		char:GetAttributeChangedSignal("RescueState"):Connect(function()
			if not char:GetAttribute("RescueState") then grace[char] = os.clock() + Brain.GRACE end
		end)
	end
	player.CharacterAdded:Connect(protect)
	if player.Character then protect(player.Character) end
end
Players.PlayerAdded:Connect(watchPlayer)
for _, player in Players:GetPlayers() do watchPlayer(player) end

-- Защита после возрождения нужна и стрелкам катеров. Ниже только десант.
if not require(script.Parent:WaitForChild("RaidRules")).BOARDING then return end

_G.DismissSwimmingPirates = function()
	dawn += 1
	for model in active do model:SetAttribute("Retreat", true) end
end

local function raftParams(raft)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { raft }
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

-- Луч по настоящему настилу, включая модели клеток. Ящики, мачты и
-- надстройки не расширяют палубу до габаритной коробки всего плота.
local function floorAt(raft, params, pos, depth)
	if not raft then return nil end
	local hit = workspace:Raycast(pos, -Vector3.yAxis * depth, params)
	if not hit then return nil end
	local root = Fire.deckPart(raft, hit.Instance)
	if root then return root, hit.Position end
	return nil
end

local function candidates(raft, params, now, swimming)
	local list = {}
	local function add(char, sentry)
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = root and char:FindFirstChildOfClass("Humanoid")
		if not hum or not char:IsDescendantOf(workspace) then return end
		local tool = char:GetAttribute("HarpoonAim") and char:FindFirstChild("Harpoon")
		local aiming = tool and tool:IsA("Tool") and not char:GetAttribute("HarpoonOut")
		if swimming and not aiming then return end
		table.insert(list, {
			id = char, hum = hum, root = root, pos = root.Position, hp = hum.Health, sentry = sentry,
			rescue = char:GetAttribute("RescueState"),
			protected = now < (grace[char] or 0) or char:FindFirstChildOfClass("ForceField") ~= nil,
			aiming = aiming, look = root.CFrame.LookVector,
			deck = not swimming and hum:GetState() ~= Enum.HumanoidStateType.Swimming
				and floorAt(raft, params, root.Position, 7) ~= nil,
		})
	end
	for _, player in Players:GetPlayers() do add(player.Character, false) end
	if not swimming then
		local watch = workspace:FindFirstChild("RaftWatch")
		local sentries = watch and watch:FindFirstChild("Rebels")
		if sentries then
			for _, ally in sentries:GetChildren() do add(ally, true) end
		end
	end
	return list
end

-- Поза рук считается на клиенте. Дуло ставим на проверенном отрезке.
local function rifleFire(state, now, pirate, target, rp, sight)
	local chest = state.pos + Vector3.yAxis * .9
	local action, distance = Fire.step(state, now, target, function()
		sight.FilterDescendantsInstances = { pirate, target.id }
		return not workspace:Raycast(chest, target.pos - chest, sight)
	end)
	if action == "shot" then
		local v = target.root.AssemblyLinearVelocity - rp:GetVelocityAtPosition(target.pos)
		if math.random() < Fire.chance(distance, Vector3.new(v.X, 0, v.Z).Magnitude) then
			damageWithSource(target.hum, Fire.DAMAGE * (state.power or 1), "морпех на плоту")
		end
		local dir = (target.pos - chest).Unit
		local origin = chest + dir * 2.4
		MuzzleFX.burst(origin, dir, { scale = .3, smoke = false })
		CombatSounds.play("mgShot", origin)
	end
	return action
end

-- Предупреждение видно и у моделей без загруженного клипа удара.
local function warning(hrp)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Замах"
	gui.Size = UDim2.fromOffset(40, 44)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 5, 0)
	gui.AlwaysOnTop, gui.Enabled = true, false
	local mark = Instance.new("TextLabel")
	mark.Size = UDim2.fromScale(1, 1)
	mark.BackgroundTransparency = 1
	mark.Text, mark.Font, mark.TextScaled = "!", Enum.Font.GothamBlack, true
	mark.TextColor3, mark.TextStrokeTransparency = Color3.fromRGB(255, 164, 40), 0
	mark.Parent, gui.Parent = gui, hrp
	return gui
end

local function lerp(a, b, t) return a + (b - a) * t end

-- ── rig helpers (same shape ShipCombat uses for drowning pirates) ──
local function findRig(model)
	if model:FindFirstChild("Torso") or model:FindFirstChild("Head") then return model end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Model") and (d:FindFirstChild("Torso") or d:FindFirstChild("Head")) then return d end
	end
	return model
end

local function ensureHumanoid(model)
	local hum = model:FindFirstChildWhichIsA("Humanoid", true)
	local rig = findRig(model)
	if not hum then
		local torso = rig:FindFirstChild("Torso") or rig:FindFirstChild("UpperTorso") or rig:FindFirstChildWhichIsA("BasePart")
		if not torso then return nil, nil end
		if not rig:FindFirstChild("HumanoidRootPart") then
			local hrp = Instance.new("Part")
			hrp.Name = "HumanoidRootPart"
			hrp.Size = Vector3.new(2, 2, 1)
			hrp.Transparency = 1
			hrp.CFrame = torso.CFrame
			hrp.Parent = rig
		end
		hum = Instance.new("Humanoid")
		hum.Parent = rig
	end
	-- ⚠️ ЗДОРОВЬЕ ВЫСТАВЛЯЕМ ТОЛЬКО ОДИН РАЗ ЗА ЖИЗНЬ.
	-- Конвейер перезапускается, когда пират сваливается за борт и плывёт назад —
	-- и на каждом перезапуске он лечился до полного. Из-за этого горящий уходил
	-- тушиться в море и возвращался как новенький, обнулив весь нанесённый урон.
	if not model:GetAttribute("HpInit") then
		model:SetAttribute("HpInit", true)
		hum.MaxHealth = math.min(model:GetAttribute("BoarderHP") or PIRATE_HP, HarpoonFlight.KILL_UNDER)
			* (model:GetAttribute("EnemyPower") or 1)
		hum.Health = hum.MaxHealth
	end
	hum.BreakJointsOnDeath = false
	local hrp = rig:FindFirstChild("HumanoidRootPart") or hum.RootPart
	return hum, hrp
end

local function waterSurfaceAt(x, z, fallbackY, ignore)
	local params = RaycastParams.new()
	params.IgnoreWater = false
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or {}
	local res = workspace:Raycast(Vector3.new(x, fallbackY + 100, z), Vector3.new(0, -500, 0), params)
	if res and res.Material == Enum.Material.Water then return res.Position.Y end
	return fallbackY
end

local function nearestPlayer(pos)
	local best, bestD = nil, math.huge
	for _, plr in ipairs(Players:GetPlayers()) do
		local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		-- упавшего (RescueSystem) не добиваем: ищем того, кто ещё на ногах
		local hum = hrp and plr.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			local d = (hrp.Position - pos).Magnitude
			if d < bestD then best, bestD = plr, d end
		end
	end
	return best
end

-- load the model's phase animations by name → { swim, jump, walk, attack }
local function loadTracks(hum, model)
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	for _, t in ipairs(animator:GetPlayingAnimationTracks()) do t:Stop(0) end -- no competing pose
	local KEYS = { swim = { "swim" }, jump = { "jump" }, walk = { "walk", "run" }, attack = { "attack", "atk" } }
	local tracks = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Animation") and d.AnimationId ~= "" then
			local ln = d.Name:lower()
			for key, pats in pairs(KEYS) do
				if not tracks[key] then
					for _, p in ipairs(pats) do
						if ln:find(p) then
							local ok, tr = pcall(function() return animator:LoadAnimation(d) end)
							if ok and tr then tr.Priority = Enum.AnimationPriority.Action; tracks[key] = tr end
							break
						end
					end
				end
			end
		end
	end
	return tracks
end

-- small HP bar above the pirate's head, tracking its Humanoid health
local function setupHealthBar(pirate, hum, hrp)
	local head = pirate:FindFirstChild("Head", true) or hrp
	if not head then return end
	-- второй раз не вешаем: конвейер перезапускается, когда пират сваливается за
	-- борт и плывёт обратно, а полос над головой должна остаться одна
	if pirate:FindFirstChild("PirateHP", true) then return end
	local hb = EnemyHealthBar.new({
		name = "ПИРАТ",
		maxHp = math.max(hum.MaxHealth, 1),
		cur = hum.Health,
		difficulty = 1,
		surface = true, -- SurfaceGui: масштабируется с расстоянием (не раздувается издалека)
	})
	-- gib()/eject ищут бар по имени "PirateHP" (FindFirstChild ..., true) — задаём его в attach
	hb.attach(head, 2.4, "PirateHP")
	local function upd() hb.setHP(hum.Health, hum.MaxHealth) end
	hum.HealthChanged:Connect(upd)
	upd()
end

-- Охранник может погибнуть ещё в прыжке, до первого запуска плавания.
local function wireDeath(pirate, hum, hrp, drop)
	if pirate:GetAttribute("DeathWired") then return end
	pirate:SetAttribute("DeathWired", true)
	local gibbed = false
	local function gib()
		if gibbed or hum.Health > 0 then return end
		gibbed = true
		active[pirate] = nil
		if pirate:GetAttribute("Retreat") then pirate:Destroy() return end
		if _G.NightSummary then _G.NightSummary:kill(pirate) end
		local pos = hrp.Position
		-- монеты тому, кто добил; ближайшему только если автора нет
		local plr = Players:GetPlayerByUserId(tonumber(pirate:GetAttribute("LastHitBy")) or 0) or nearestPlayer(pos)
		-- fling away from the attacker (damage from the front → gibs fly backward)
		local away = Vector3.new(math.random(-10, 10) / 10, 0, math.random(-10, 10) / 10)
		local php = plr and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		if php then
			local d = Vector3.new(pos.X - php.Position.X, 0, pos.Z - php.Position.Z)
			if d.Magnitude > 0.1 then away = d.Unit end
		end
		away = (away.Magnitude > 0.1) and away.Unit or Vector3.new(0, 0, 1)
		local bar = pirate:FindFirstChild("PirateHP", true)
		if bar then bar:Destroy() end
		local mark = hrp:FindFirstChild("Замах")
		if mark then mark:Destroy() end
		-- break the rig into gibs that fly off + spin, then clean up
		for _, j in ipairs(pirate:GetDescendants()) do
			if j:IsA("Motor6D") or j:IsA("Weld") or j:IsA("WeldConstraint") then j:Destroy() end
		end
		for _, d in ipairs(pirate:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = false
				d.CanCollide = true -- gibs are solid → they land/tumble on the deck
				d.Massless = false
				local spread = Vector3.new(math.random(-35, 35) / 100, math.random(0, 25) / 100, math.random(-35, 35) / 100)
				d.AssemblyLinearVelocity = (away + spread).Unit * GIB_SPEED + Vector3.new(0, GIB_UP, 0)
				d.AssemblyAngularVelocity = Vector3.new(math.random(-20, 20), math.random(-20, 20), math.random(-20, 20))
			end
		end
		if _G.SpawnPirateCoins and plr then _G.SpawnPirateCoins(pos, plr, drop) end
		if pirate:GetAttribute("AmmoCarrier") and _G.SpawnAmmoCase then
			_G.SpawnAmmoCase(CFrame.new(pos + Vector3.new(0, 1, 0)), "sea")
		end
		game:GetService("Debris"):AddItem(pirate, 3)
	end
	-- При выключенном EvaluateStateMachine событие Died может не прийти.
	hum.HealthChanged:Connect(function(h) if h <= 0 then gib() end end)
	hum.Died:Connect(gib)
end

-- rig for kinematic movement + animation: anchor only the root, free the rest so the
-- Motor6D-driven swim pose shows; nothing collides (we move it by hand).
local function setupPirate(pirate)
	local hum, hrp = ensureHumanoid(pirate)
	if not hum or not hrp then return nil, nil end
	hrp = hum.RootPart or hrp
	wireDeath(pirate, hum, hrp, PIRATE_DROP)
	-- NOTHING is anchored: anchored parts ignore Motor6D poses, which is why most of the
	-- rig stood still. We keep the pirate in place by driving the root's CFrame (+ zeroing
	-- its velocity) each frame instead, so the swim animation poses the WHOLE rig.
	for _, d in ipairs(pirate:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.Massless = (d ~= hrp) -- light limbs follow the kinematic root cleanly
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d.Disabled = true -- kill any default Animate/AI baked into the model
		end
	end
	pcall(function() pirate.PrimaryPart = hrp end)
	if hrp:CanSetNetworkOwnership() then hrp:SetNetworkOwner(nil) end
	hum.EvaluateStateMachine = false -- stop the Humanoid's default states fighting our tracks
	hum.AutoRotate = false
	-- never flip into water/swim physics — on/near the deck it must walk like on land
	pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Swimming, false) end)
	local tracks = loadTracks(hum, pirate)
	setupHealthBar(pirate, hum, hrp)
	MarineCrew.wire(pirate, hum, "Angry")
	return hum, hrp, tracks
end

-- aim the root horizontally along `dir` while keeping height `y`
local function faceMove(hrp, x, y, z, dir)
	local p = Vector3.new(x, y, z)
	dir = Vector3.new(dir.X, 0, dir.Z)
	if dir.Magnitude > 0.01 then
		hrp.CFrame = CFrame.lookAt(p, p + dir.Unit)
	else
		hrp.CFrame = CFrame.new(p) * (hrp.CFrame - hrp.CFrame.Position)
	end
	hrp.AssemblyLinearVelocity = Vector3.zero  -- kinematic root: hold position now that it's unanchored
	hrp.AssemblyAngularVelocity = Vector3.zero
end

-- a smashed building: bind ALL its parts into ONE rigid body (so parts held only by anchoring,
-- like a pillar's bark around its core, stay attached), cut only the welds tying it to the raft,
-- then unanchor it so gravity drops the whole piece. Cleared a few seconds later.
local function breakBuilding(root)
	root:SetAttribute("Broken", true) -- so pirates stop targeting it while it falls
	local bar = root:FindFirstChild("ObstacleHPBar")
	if bar then bar:Destroy() end -- the broken/falling piece shows no HP bar
	local parts = {}
	if root:IsA("BasePart") then table.insert(parts, root) end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(parts, d) end
	end
	if #parts == 0 then root:Destroy() return end
	-- 1) weld every part to one hub so the model is a SINGLE rigid body and drops as one piece.
	-- This only ADDS welds (existing internal welds are left intact); it catches parts that were
	-- only anchored with no weld to their neighbours.
	local hub = (root:IsA("Model") and root.PrimaryPart) or parts[1]
	for _, p in ipairs(parts) do
		if p ~= hub then
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = hub, p
			w.Parent = hub
		end
	end
	-- 2) cut ONLY welds with EXACTLY ONE end inside the model — those tie it to the raft. Welds
	-- with both ends inside (its own parts, including the ones just added) are kept.
	local inModel = {}
	for _, p in ipairs(parts) do inModel[p] = true end
	local raftModel = workspace:FindFirstChild("Raft") or root
	for _, d in ipairs(raftModel:GetDescendants()) do
		if d:IsA("WeldConstraint") or d:IsA("Weld") or d:IsA("Motor6D") or d:IsA("Snap") then
			local ai = d.Part0 and inModel[d.Part0]
			local bi = d.Part1 and inModel[d.Part1]
			if (ai or bi) and not (ai and bi) then d:Destroy() end
		end
	end
	-- 3) unanchor + give weight so gravity drops the whole rigid model
	for _, p in ipairs(parts) do
		p.Anchored = false
		p.Massless = false
	end
	game:GetService("Debris"):AddItem(root, 4) -- falls for a few seconds, then vanishes
end

-- startOnDeck = его закинуло сразу на плот (горящий охранник удачно прыгнул).
-- Тогда «вынырнуть», «доплыть» и «запрыгнуть» пропускаются целиком: иначе
-- выныривание стащило бы его с палубы обратно под воду, а прыжок — за борт.
local function runPirate(pirate, waterY, startOnDeck, launch)
	local hum, hrp, tracks = setupPirate(pirate)
	if not hum or not hrp then pirate:Destroy(); return end
	local swimY = waterY + SWIM_Y_OFFSET

	local state = active[pirate]
	if not state then
		serial += 1
		state = { id = serial, power = pirate:GetAttribute("EnemyPower") or 1 }
		active[pirate] = state
		pirate.Destroying:Once(function() active[pirate] = nil end)
	end
	state.phase, state.pos, state.near = "swim", hrp.Position, 0
	Fire.cancel(state)
	state.pending, state.target = nil, nil

	task.spawn(function()
		local function raft() return workspace:FindFirstChild("Raft") end
		local function raftPart() local r = raft(); return r and r.PrimaryPart end
		local function raftCenter() return (_G.GetRaftCenter and _G.GetRaftCenter()) or (raftPart() and raftPart().Position) end
		local params = raftParams(raft())
		local function nearestRaftPoint(pos)
			-- ShipCombat учитывает модели Raft_part и отсекает отломанные детали.
			if _G.GetRaftNearestPoint then
				local p = _G.GetRaftNearestPoint(pos)
				if p then return p end
			end
			-- Пока кэш кораблей не готов, не выбираем курс под центр плота.
			local r = raft()
			local nearest, distance = nil, math.huge
			local function consider(tile)
				local cf, size
				if tile:IsA("BasePart") then cf, size = tile.CFrame, tile.Size
				elseif tile:IsA("Model") then cf, size = tile:GetBoundingBox()
				else return end
				local q, h = cf:PointToObjectSpace(pos), size * .5
				local p = cf:PointToWorldSpace(Vector3.new(math.clamp(q.X, -h.X, h.X),
					math.clamp(q.Y, -h.Y, h.Y), math.clamp(q.Z, -h.Z, h.Z)))
				local d = (p-pos).Magnitude
				if d < distance then nearest, distance = p, d end
			end
			for _, tile in r:GetChildren() do
				if tile.Name:lower() == "raft_part" then consider(tile) end
			end
			if not nearest then consider(r.PrimaryPart) end
			return nearest
		end
		local function context(rp, now, swimming)
			state.pos = hrp.Position
			return {
				players = candidates(rp.Parent, params, now, swimming),
				others = active, now = now, frame = rp.CFrame,
				roll = pirate:GetAttribute("Tutorial") and 1 or math.random(), signRoll = math.random(),
			}
		end
		-- HP bar above a damaged building — only appears once it drops below full (buildings
		-- don't regen, so it stays until destroyed)
		local function showObstacleHP(model, hp, maxHP)
			local main, height
			if model:IsA("Model") then
				main = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
				local _, size = model:GetBoundingBox()
				height = size.Y
			else
				main, height = model, model.Size.Y
			end
			if not main then return end
			local bb = model:FindFirstChild("ObstacleHPBar")
			if not bb then
				bb = Instance.new("BillboardGui")
				bb.Name = "ObstacleHPBar"
				bb.Size = UDim2.fromOffset(100, 12)
				bb.AlwaysOnTop = true
				bb.StudsOffsetWorldSpace = Vector3.new(0, height * 0.5 + 1.5, 0)
				bb.Adornee = main
				local bg = Instance.new("Frame")
				bg.Size = UDim2.fromScale(1, 1)
				bg.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
				bg.BorderSizePixel = 0
				bg.Parent = bb
				local fl = Instance.new("Frame")
				fl.Name = "Fill"
				fl.BackgroundColor3 = Color3.fromRGB(225, 80, 60)
				fl.BorderSizePixel = 0
				fl.Parent = bg
				bb.Parent = model
			end
			local bg = bb:FindFirstChildWhichIsA("Frame")
			local fl = bg and bg:FindFirstChild("Fill")
			if fl then fl.Size = UDim2.fromScale(math.clamp(hp / maxHP, 0, 1), 1) end
		end
		-- the raft-mounted building a hit part belongs to, or nil if it's the floor, the
		-- community board (never breakable), or not mounted on the raft
		local function buildingRootOf(part)
			local raftModel = raft()
			local root = part
			while root.Parent and root.Parent ~= raftModel and root.Parent ~= workspace do
				root = root.Parent
			end
			if root.Parent ~= raftModel then return nil end
			local n = root.Name:lower()
			if root == raftModel.PrimaryPart or n == "raft_part" or n == "raft_floor_upper" or n == "net_part" then return nil end
			if n:find("board") or n:find("community") then return nil end -- protect the community board
			-- ⚠️ НЕПРИКАСАЕМЫЕ: топливный бак и ремонтная станция.
			-- Их ломать нельзя — без бака встают огнемёт и катера, без станции
			-- нечем чинить сам плот, и партия превращается в тупик.
			if n:find("oilbarrel") or n:find("oil_barrel") or n:find("oiltank")
				or n:find("repair") or n:find("ремонт") then return nil end
			if root:GetAttribute("Unbreakable") then return nil end       -- пометка из Studio
			if root:GetAttribute("Broken") then return nil end -- already smashed + falling
			return root
		end
		-- smash a building: gives it HP on the first hit, shows its bar, removes it at 0
		local function damageObstacle(root, dmg)
			local hp = (root:GetAttribute("ObstacleHP") or OBSTACLE_HP) - dmg
			if hp <= 0 then
				breakBuilding(root) -- detach from the raft, let it fall, then it's cleared
			else
				root:SetAttribute("ObstacleHP", hp)
				showObstacleHP(root, hp, OBSTACLE_HP)
			end
		end
		-- swap the active animation between phases (swim → jump → walk → attack)
		local current
		-- ⚠️ ЗАПАСНОЙ КАНАЛ АНИМАЦИИ — КЛИПЫ ИЗ ТАБЛИЦЫ.
		-- Морской пират несёт свои опубликованные анимации внутри модели, а вот
		-- охранник, спрыгнувший с горящего катера, — нет: его на катере
		-- анимировал серверный проигрыватель поз. Без этого канала он плыл,
		-- лез и дрался абсолютно неподвижным. Клип пишем атрибутом, позу считает
		-- клиент (см. PirateIslandAnim), имена — из PirateCrewClips.
		-- ⚠️ НИКАКИХ ТАБЛИЦ ПО ТРЕКАМ КАК КЛЮЧАМ.
		-- Первая версия строила соответствие «трек → имя клипа», и когда треков в
		-- модели не было (ровно наш случай), ключ оказывался nil — Lua падал
		-- прямо здесь, поток абордажа умирал, и пират тонул неуправляемым.
		-- Имя клипа теперь приходит третьим аргументом у каждого вызова play.
		local useClips = not (tracks.swim or tracks.walk or tracks.attack)
		pirate:SetAttribute("CrewAnim", useClips)

		local function play(track, looped, clipName)
			if useClips then
				local name = clipName or "MeleeIdle"
				if looped == false or pirate:GetAttribute("Clip") ~= name then
					pirate:SetAttribute("Clip", name)
					pirate:SetAttribute("ClipT", workspace:GetServerTimeNow())
				end
				return
			end
			if not track or (current == track and looped ~= false) then return end
			if current then current:Stop(0.15) end
			current = track
			track.Looped = looped ~= false
			track:Play(0.15)
			track:AdjustSpeed(1) -- default speed each switch; the approach overrides it per-frame
		end
		play(tracks.swim or tracks.walk, true, "MeleeRun") -- SWIM the whole approach; only walks once aboard

		local function retreat(jumping)
			local mark = hrp:FindFirstChild("Замах")
			if mark then mark.Enabled = false end
			-- На палубе убегает с обычными столкновениями, в воде отплывает.
			-- Удаление без смерти и наград, даже если борт закрыт стеной.
			if jumping then
				-- Не вести корень сквозь настил вниз при рассвете в середине дуги.
				for _, part in pirate:GetDescendants() do
					if part:IsA("BasePart") and part ~= hrp and not part:GetAttribute("Skin") then part.CanCollide = true end
				end
				hum.EvaluateStateMachine = true
			end
			local started = os.clock()
			while pirate.Parent and hrp.Parent and hum.Health > 0 do
				local dt = RunService.Heartbeat:Wait()
				if not pirate.Parent or not hrp.Parent or hum.Health <= 0 then break end
				local pos = hrp.Position
				if hum.EvaluateStateMachine and pos.Y < swimY and not floorAt(raft(), params, pos, 5) then
					hum.EvaluateStateMachine = false
					for _, part in pirate:GetDescendants() do
						if part:IsA("BasePart") then part.CanCollide = false end
					end
				end
				local action, away, p = Brain.withdraw(pos, raftCenter() or pos, swimY,
					os.clock() - started, dt, hum.EvaluateStateMachine)
				if action == "remove" then break end
				if action == "run" then
					play(tracks.walk, true, "MeleeRun")
					hum:Move(away)
				else
					play(tracks.swim, true, "MeleeRun")
					faceMove(hrp, p.X, p.Y, p.Z, away)
				end
			end
			if pirate.Parent and hum.Health > 0 then pirate:Destroy() end
			active[pirate] = nil
		end

		local function alive()
			if not pirate.Parent or not hrp.Parent or hum.Health <= 0 then
				Fire.cancel(state)
				active[pirate] = nil
				return false
			end
			local jumping = state.phase == "jump"
			if not Brain.retreat(pirate:GetAttribute("Retreat"), state) then return true end
			Fire.cancel(state)
			retreat(jumping)
			return false
		end

		-- Выныриваем постепенно. Если плот успел накрыть пловца, сначала
		-- выплываем за край, не поднимая корень сквозь настил.
		local t, startY = 0, hrp.Position.Y
		local function escape(pos, dt)
			local above = workspace:Raycast(pos, Vector3.yAxis * math.max(5, swimY-pos.Y+3), params)
			if not above then return false end
			local away = (pos - (raftCenter() or pos)) * Vector3.new(1, 0, 1)
			away = away.Magnitude > .1 and away.Unit or Vector3.zAxis
			local p = pos + away * (SPRINT_SPEED * dt)
			faceMove(hrp, p.X, pos.Y, p.Z, away)
			return true
		end
		if launch then
			play(tracks.jump, false, "Fire_Shake")
			while t < .75 do
				t += RunService.Heartbeat:Wait()
				if not alive() then return end
				local p = Combat.jump(launch, swimY, t)
				faceMove(hrp, p.X, p.Y, p.Z, launch.across)
			end
			play(tracks.swim or tracks.walk, true, "MeleeRun")
		end
		while t < EMERGE_TIME and not startOnDeck and not launch do
			local dt = RunService.Heartbeat:Wait()
			if not alive() then return end
			if not raftPart() then pirate:Destroy() return end
			local pos = hrp.Position
			if escape(pos, dt) then continue end
			t += dt
			local delta = ((nearestRaftPoint(pos) or pos) - pos) * Vector3.new(1, 0, 1)
			local dir = delta.Magnitude > .01 and delta.Unit or Vector3.zAxis
			local step = dir * math.clamp(delta.Magnitude - 2, 0, SWIM_SPEED * .4 * dt)
			faceMove(hrp, pos.X + step.X, lerp(startY, swimY, math.min(t / EMERGE_TIME, 1)), pos.Z + step.Z, dir)
		end

		-- Проверяем дугу до прыжка, затем каждый шаг в текущей системе плота.
		local body = Vector3.new(1.6, 4.6, 1.6)
		local function blocked(from, to)
			return (to-from).Magnitude > .001 and workspace:Blockcast(CFrame.new(from), body, to-from, params)
		end
		local function landing(rp, pos, edge)
			local aim = Brain.landing(pos, edge, raftCenter() or rp.Position, edge.Y)
			local tile, top = floorAt(rp.Parent, params, aim + Vector3.yAxis * 8, 14)
			if not tile then return nil end
			local land = top + Vector3.yAxis * 3.5
			if Brain.occupied(state, land, active, rp.CFrame) then return nil end
			local prev = pos
			for i = 1, 8 do
				local nextPos = Brain.jump(pos, land, BOARD_TIME * i/8)
				if blocked(prev, nextPos) then return nil end
				prev = nextPos
			end
			return land
		end

		local ctx
		while not startOnDeck do
			local dt = RunService.Heartbeat:Wait()
			if not alive() then return end
			local rp, pos = raftPart(), hrp.Position
			if not rp then pirate:Destroy() return end
			if escape(pos, dt) then continue end
			local near = nearestRaftPoint(pos)
			local delta = (near - pos) * Vector3.new(1, 0, 1)
			if not ctx or os.clock() - ctx.now >= .1 then ctx = context(rp, os.clock(), true) end
			state.pos = pos
			local step, speed = Brain.approach(state, dt, delta, rp.AssemblyLinearVelocity, function(dir)
				return WaterSpawn.steer(pos, dir, 16, { pirate, rp.Parent })
			end, ctx)
			if not step then
				local land = not pirate:GetAttribute("OnFire") and landing(rp, pos, near)
				if land then
					state.phase = "jump"
					play(tracks.jump, false, "Fire_Shake")
					local from, to = rp.CFrame:PointToObjectSpace(pos), rp.CFrame:PointToObjectSpace(land)
					state.landing = to
					local elapsed, previous = 0, from
					while elapsed < BOARD_TIME do
						local frame = RunService.Heartbeat:Wait()
						if not alive() then return end
						if rp ~= raftPart() then break end
						elapsed += frame
						local a, b = rp.CFrame:PointToWorldSpace(from), rp.CFrame:PointToWorldSpace(to)
						local p = Brain.jump(a, b, elapsed)
						if blocked(rp.CFrame:PointToWorldSpace(previous), p) then break end
						faceMove(hrp, p.X, p.Y, p.Z, b - a)
						previous = rp.CFrame:PointToObjectSpace(p)
					end
					break -- после прерывания дуги падает физически
				end
				-- У стены ищем свободную клетку вдоль борта, следуя за поворотом плота.
				step = Brain.alongEdge(delta, rp:GetVelocityAtPosition(near), dt)
				speed = SWIM_SPEED
			end
			local factor = pirate:GetAttribute("GunSpeed") or 1
			step *= factor
			if current then current:AdjustSpeed(speed * factor / SWIM_SPEED) end
			faceMove(hrp, pos.X + step.X, swimY, pos.Z + step.Z, step)
		end
		if not alive() then return end
		state.phase, state.pos, state.landing = "deck", hrp.Position, nil
		local deck = raftPart()
		if deck then hrp.AssemblyLinearVelocity = deck:GetVelocityAtPosition(hrp.Position) end
		-- once aboard, switch to REAL physics so it walks the deck, collides with walls,
		-- and rides the moving raft like the player (uncollide/kinematic was for the water only)
		for _, d in ipairs(pirate:GetDescendants()) do
			if d:IsA("BasePart") then
				-- облик (Skin) не сталкивается: твёрдые только сами детали R6
				d.Massless = d:GetAttribute("Skin") == true
				d.CanCollide = (d ~= hrp) and not d:GetAttribute("Skin") and (d:FindFirstAncestorWhichIsA("Tool") == nil)
			end
		end
		hum.EvaluateStateMachine = true
		hum.AutoRotate = true
		hum.WalkSpeed = WALK_SPEED

		-- ⚠️ ПАДАТЬ И ЛЕЖАТЬ ЕМУ НЕЛЬЗЯ.
		-- После жёсткой посадки Humanoid уходил в FallingDown и не поднимался
		-- обратно: пират валялся на боку до конца жизни. Эти состояния ему не
		-- нужны вовсе — он либо стоит и дерётся, либо плывёт.
		hum.PlatformStand = false
		pcall(function()
			hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end)

		-- ⚠️ ЧЕМ ОН БЬЁТ. Клип удара выбираем по тому, что у него в руках: с
		-- револьвером махать саблей — то, что и бросилось в глаза. Оружие ищем
		-- один раз: на палубе оно уже не поменяется.
		local hasGun, rifle = false, nil
		for _, d in ipairs(pirate:GetDescendants()) do
			local n = d.Name:lower()
			if Fire.isRifle(n) or d:GetAttribute("BoarderRifle") then
				if d:IsA("BasePart") then rifle = d
				elseif d:IsA("Tool") or d:IsA("Model") then rifle = d:FindFirstChildWhichIsA("BasePart", true) end
				if rifle then hasGun = true break end
			end
			if n:find("revolver") or n:find("pistol") or n:find("gun") or n:find("rifle") then
				hasGun = true
			end
		end
		-- В упор из револьвера не палят — бьют тем, что в руке: тычок стволом и
		-- удар прикладом, вперемешку. Сабельный замах остаётся тем, у кого сабля.
		local GUN_MELEE = { "Melee_Jab", "Melee_Bash" }
		local meleeIx = 0
		local function attackClip()
			if not hasGun then return "SabreSwing" end
			meleeIx = meleeIx % #GUN_MELEE + 1
			return GUN_MELEE[meleeIx]
		end
		local WALK_CLIP = hasGun and "PistolWalk" or "MeleeRun"
		local aimClip, shootClip, idleClip = "PistolAim", "PistolShoot", "PistolIdle"
		local reloadAt
		if rifle then
			if current then current:Stop(.15) end
			useClips = true
			pirate:SetAttribute("CrewAnim", true)
			if CrewClips.has("RifleWalk") then WALK_CLIP = "RifleWalk" end
			if CrewClips.has("Aim_Rifle") then aimClip = "Aim_Rifle" end
			if CrewClips.has("RifleShoot") then shootClip = "RifleShoot" end
			if CrewClips.has("RifleIdle") then idleClip = "RifleIdle" end
		end
		state.landed = nil
		local sight = RaycastParams.new()
		sight.FilterType = Enum.RaycastFilterType.Exclude
		sight.IgnoreWater = true

		local mark = hrp:FindFirstChild("Замах") or warning(hrp)
		local inWaterFor, elapsed = 0, 0
		while true do
			local dt = RunService.Heartbeat:Wait()
			if not alive() then return end
			elapsed += dt
			if elapsed < .08 then continue end
			local rp, pos = raftPart(), hrp.Position
			if not rp then pirate:Destroy() return end
			local floor = floorAt(rp.Parent, params, pos, 5)
			inWaterFor = not floor and pos.Y <= waterY + 1.5 and inWaterFor + elapsed or 0
			elapsed = 0
			if inWaterFor >= .8 then
				mark.Enabled = false
				local wy = waterSurfaceAt(pos.X, pos.Z, waterY, { pirate, rp.Parent })
				runPirate(pirate, wy, false)
				return
			end
			-- Горящего ведёт огнемёт. Замах сбрасывается также при падении в воду.
			if pirate:GetAttribute("OnFire") or not floor then
				Fire.cancel(state)
				if not floor then state.landed = nil end
				state.pending, state.target, mark.Enabled = nil, nil, false
				if not pirate:GetAttribute("OnFire") then
					-- Мог встать на ящик. Ближайшая доска прямо под ним, поэтому
					-- ищем свободный настил сбоку, иначе MoveTo велит стоять на месте.
					local goal = nearestRaftPoint(pos)
					if ((goal - pos) * Vector3.new(1, 0, 1)).Magnitude < 1 then
						goal = raftCenter() or rp.Position
						for i = 0, 7 do
							local angle = i * math.pi / 4
							local p = pos + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 4
							if floorAt(rp.Parent, params, p, 10) then goal = p break end
						end
					end
					play(tracks.walk, true, WALK_CLIP)
					hum:MoveTo(goal, rp)
				end
				continue
			end

			local now = os.clock()
			local world = context(rp, now, false)
			world.floor, world.deck = floor, true
			world.safe = function(p)
				return floorAt(rp.Parent, params, p, 5) ~= nil
					and floorAt(rp.Parent, params, pos:Lerp(p, .5), 5) ~= nil
					and not workspace:Raycast(pos, p-pos, params)
			end
			local target = Brain.choose(pos, world.players, state, world)
			state.target = target and target.id
			local grounded = hum.FloorMaterial ~= Enum.Material.Air and hum.FloorMaterial ~= Enum.Material.Water
			if grounded and not state.landed then state.landed = now end
			state.rifle = grounded and rifle and rifle:IsDescendantOf(pirate)
			local fire = rifle and rifleFire(state, now, pirate, target, rp, sight)
			if fire then
				hum:Move(Vector3.zero)
				hrp.CFrame = CFrame.lookAt(pos, Vector3.new(target.pos.X, pos.Y, target.pos.Z))
				mark.Enabled = fire == "aim"
				MarineCrew.mood(pirate, mark.Enabled and "Rage" or "Angry")
				play(nil, true, fire == "ready" and idleClip or aimClip)
				if fire == "shot" then
					pirate:SetAttribute("ClipOnce", shootClip)
					pirate:SetAttribute("ClipOnceT", workspace:GetServerTimeNow())
					reloadAt = now + .35
				end
				continue
			end
			if reloadAt and now >= reloadAt then
				if state.rifle and CrewClips.has("Reload_Rifle") then
					pirate:SetAttribute("ClipOverlay", "Reload_Rifle")
					pirate:SetAttribute("ClipOverlayT", workspace:GetServerTimeNow())
				end
				reloadAt = nil
			end
			local obstacle
			if target then
				local delta = target.pos - pos
				local hit = delta.Magnitude > .01 and workspace:Raycast(pos, delta.Unit * math.min(5, delta.Magnitude), params)
				if hit then
					world.blocked = hit.Distance <= OBSTACLE_REACH or delta.Magnitude <= 5
					if hit.Distance <= OBSTACLE_REACH then obstacle = buildingRootOf(hit.Instance) end
				end
			end
			local swing = tracks.attack and tracks.attack.Length or .7
			local action, value = Brain.fight(state, now, pos, target, obstacle, swing, world)
			mark.Enabled = state.pending ~= nil
			MarineCrew.mood(pirate, state.pending and "Rage" or "Angry")
			if action == "walk" or action == "dodge" then
				play(tracks.walk, true, WALK_CLIP)
				hum:MoveTo(value, rp)
			else
				hum:Move(Vector3.zero)
				if action == "warn" then
					play(tracks.attack, false, attackClip())
				elseif action == "hold" and state.rifle and not state.pending then
					play(nil, true, idleClip)
				elseif action == "hit" then
					local power = state.power
					if value == "wall" then
						damageObstacle(obstacle, ATTACK_DAMAGE * power)
					elseif value == "raft" then
						if _G.DamageRaft then _G.DamageRaft(2 * power) end
					else
						target.hum:TakeDamage(ATTACK_DAMAGE * power)
					end
				end
			end
		end
	end)
end

-- ── spawner ──
local function activeCount()
	local n = 0
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") and m.Name == TEMPLATE then n += 1 end
	end
	return n
end

-- a horizontal unit direction. With dirOverride → that side (plus a little angular jitter so a
-- multi-enemy wave fans out instead of stacking); without → a fully random side (old behaviour).
local function waveSideDir(dirOverride, spread)
	if dirOverride then
		local base = Vector3.new(dirOverride.X, 0, dirOverride.Z)
		if base.Magnitude > 0.05 then
			base = base.Unit
			local j = (math.random() - 0.5) * (spread or 0)
			local c, s = math.cos(j), math.sin(j)
			return Vector3.new(base.X * c - base.Z * s, 0, base.X * s + base.Z * c)
		end
	end
	local a = math.random() * math.pi * 2
	return Vector3.new(math.cos(a), 0, math.sin(a))
end

local warned = false
local function spawnPirate(dirOverride, hpMult, tutorial, ammoCarrier, launch)
	if activeCount() >= Brain.MAX_WAVE then return end
	local raft = workspace:FindFirstChild("Raft")
	local rp = raft and raft.PrimaryPart
	if not rp then return end
	local template = MarineCrew.pick(MarineCrew.Boarders) or AssetFind.find(TEMPLATE)
	if not template then
		if not warned then
			warned = true
			warn("[SwimmingPirate] no '" .. TEMPLATE .. "' model in ReplicatedStorage — can't spawn swimmers")
		end
		return
	end
	local center = (_G.GetRaftCenter and _G.GetRaftCenter()) or rp.Position
	-- radius of the REAL welded raft (ShipCombat filters out broken-off strays); the whole-model
	-- bounding box stretches over drifted-away pieces and put spawns further out than the ships
	local rad = _G.GetRaftRadius and _G.GetRaftRadius()
	if not rad then
		local _, rsize = raft:GetBoundingBox()
		rad = math.max(rsize.X, rsize.Z) * 0.5
	end
	local dir = waveSideDir(dirOverride, 0.6)
	-- НОРМИРУЕМ ВРЕМЯ ПОДХОДА: если плот плывёт НАВСТРЕЧУ точке спавна, скорость сближения =
	-- скорость плота + скорость пирата, и фиксированный отступ съедался за пару секунд.
	-- Отступ = скорость сближения × целевое время → подход занимает ~одинаково с любой стороны.
	local APPROACH_TIME = 14
	local vel = rp.AssemblyLinearVelocity or Vector3.zero
	local closing = SWIM_SPEED + Vector3.new(vel.X, 0, vel.Z):Dot(Vector3.new(dir.X, 0, dir.Z).Unit)
	closing = math.max(closing, 2)
	local spawnDist = rad + math.clamp(closing * APPROACH_TIME, 60, 280)
	-- НЕ спавним на суше острова: подбираем ближайший чистый угол над водой
	local xz = launch and launch.from or WaterSpawn.pick(center, dir, spawnDist, rp.Position.Y + 80, { raft })
	local waterY = launch and launch.waterY or waterSurfaceAt(xz.X, xz.Z, rp.Position.Y, { raft })
	print(("[WaveDebug] pirate: center=(%.0f, %.0f) rad=%.0f spawn=(%.0f, %.0f) dir=(%.2f, %.2f)"):format(
		center.X, center.Z, rad, xz.X, xz.Z, dir.X, dir.Z))

	local pirate = template:Clone()
	pirate.Name = TEMPLATE
	pirate:SetAttribute("BoarderHP", PIRATE_HP * (hpMult or 1))
	pirate:SetAttribute("EnemyPower", _G.RebirthEnemy and _G.RebirthEnemy() or 1)
	pirate:SetAttribute("Tutorial", tutorial)
	pirate:SetAttribute("AmmoCarrier", ammoCarrier)
	pirate:SetAttribute("WaterImmune", true) -- they live in the sea — ToxicWater must not hurt them
	if pirate:IsA("Model") and not pirate.PrimaryPart then
		pirate.WorldPivot = CFrame.new(pirate:GetBoundingBox().Position)
	end
	-- start UNDER the water, facing the raft, so it's seen rising out of the sea
	local startPos = launch and launch.from or Vector3.new(xz.X, waterY - SUBMERGE_DEPTH, xz.Z)
	pcall(function() pirate:PivotTo(CFrame.lookAt(startPos, Vector3.new(center.X, startPos.Y, center.Z))) end)
	pirate.Parent = workspace
	runPirate(pirate, waterY, false, launch)
	return pirate -- WaveDirector tracks wave participants until they're all dead
end

local SPAWN_ENABLED = false -- Старый автономный таймер. Даже при абордаже спавном управляет WaveDirector.
task.spawn(function()
	while true do
		task.wait(SPAWN_INTERVAL)
		if SPAWN_ENABLED and activeCount() < MAX_ACTIVE then
			spawnPirate()
		end
	end
end)

-- wave control: WaveDirector spawns a swimmer on demand from a chosen side (continuous loop above stays off)
_G.SpawnSwimmingPirate = spawnPirate

-- ЧУЖОЙ НПС СТАНОВИТСЯ АБОРДАЖНИКОМ.
-- Охранник с горящего катера прыгает в море — и дальше ему нужен ровно этот
-- конвейер: плыть к плоту, забраться, драться. Модель уже есть в мире, поэтому
-- спавн пропускаем и запускаем на ней тот же runPirate.
-- ⚠️ ЖДЁМ, ПОКА ОН РЕАЛЬНО УПАДЁТ В ВОДУ. Запустить плавание в воздухе значит
-- сразу задать ему высоту поверхности и оборвать прыжок на полпути — сперва
-- даём телу долететь, и только потом передаём управление.
_G.SwimBoarderFrom = function(model, drop)
	if typeof(model) ~= "Instance" or not model:IsA("Model") then return false end
	if model:GetAttribute("Boarding") then return false end
	local hum = model:FindFirstChildWhichIsA("Humanoid", true)
	local hrp = (hum and hum.RootPart) or model:FindFirstChild("HumanoidRootPart", true)
	if not (hum and hum.Health > 0 and hrp) then return false end
	local started = dawn
	model:SetAttribute("Boarding", true)
	model:SetAttribute("WaterImmune", true)
	model:SetAttribute("HpInit", true)
	wireDeath(model, hum, hrp, drop or PIRATE_DROP)

	task.defer(function()
		if not model.PrimaryPart then
			model.WorldPivot = CFrame.new(model:GetBoundingBox().Position)
		end
		if model.Parent ~= workspace then model.Parent = workspace end

		local rp = workspace:FindFirstChild("Raft")
		rp = rp and rp.PrimaryPart

		-- ждём касания воды, но не дольше полутора секунд: дуга прыжка короткая,
		-- а дольше ждать нельзя — тело всё это время падает физикой
		local deadline = os.clock() + 1.5
		local waterY
		repeat
			task.wait(0.05)
			if not (model.Parent and hum.Health > 0) then return end
			local y = waterSurfaceAt(hrp.Position.X, hrp.Position.Z,
				rp and rp.Position.Y or hrp.Position.Y, { model })
			if hrp.Position.Y <= y + 2 then waterY = y end
		until waterY or os.clock() > deadline

		waterY = waterY or waterSurfaceAt(hrp.Position.X, hrp.Position.Z,
			rp and rp.Position.Y or hrp.Position.Y, { model })

		-- ПОПАЛ ПРЯМО НА ПЛОТ? Тогда плыть некуда — сразу в бой.
		-- ⚠️ ПРОВЕРЯЕМ ДО ПОСТАНОВКИ НА ВОДУ, иначе сами же стащим его с палубы.
		local raft = workspace:FindFirstChild("Raft")
		local onDeck = raft and floorAt(raft, raftParams(raft), hrp.Position, 5) ~= nil
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.AssemblyLinearVelocity = Vector3.zero
				d.AssemblyAngularVelocity = Vector3.zero
			end
		end

		print(("[Абордаж] охранник %s (y=%.1f, поверхность %.1f)"):format(
			onDeck and "запрыгнул прямо на плот — сразу в бой" or "в воде — поплыл к плоту",
			hrp.Position.Y, waterY))
		if started ~= dawn then model:SetAttribute("Retreat", true) end
		runPirate(model, waterY, onDeck)
	end)
	return true
end

print("[SwimmingPirate] loaded")
