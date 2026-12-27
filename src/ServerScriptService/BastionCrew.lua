--[[
	ТЕЛО ОТРЯДА «ПИРАТСКОЙ БАЗЫ»: переводит мир в координаты для BastionSquad и
	исполняет его приказы. Решения — там, здесь только движение, поворот, выстрел.

	⚠️ ВОДИТЕЛЬ ОДИН. PirateIslandAI этих пиратов не ведёт (см. его общий цикл),
	маршруты IslandCrews им не выдаёт. Второй MoveTo снова дал бы рывки.
	Горящим (OnFire) распоряжается FlamethrowerSystem — его мы не трогаем.
]]

local Players    = game:GetService("Players")
local Workspace  = game:GetService("Workspace")

local Squad = require(script.Parent:WaitForChild("BastionSquad"))
local Watch = require(script.Parent:WaitForChild("DuskWatch"))

local Crew = {}
Crew.ISLAND = "BastionIsle_SCENE"

local TICK = .12
local REACH = 190          -- ближе этого к центру острова игрок считается пришедшим
-- Крики и модели резерва. Клонирует IslandCrews: сборка пирата остаётся в одном месте.
Crew.RESERVE = {
	Yard = { crew = "Veteran", dusk = 4, react = .7 },
	Ridge = { crew = "Watch", dusk = 2, react = .8 },
	Cove = { crew = "Scout", dusk = 1, react = .6 },
	Stores = { crew = "Watch", dusk = 2, react = .7 },
}
Crew.enlist = nil          -- (island, enemies, post, cfg, marker) — ставит IslandCrews
local FLOORS = { MainDeck = true, Stair = true, Footing = true }
local brains = setmetatable({}, { __mode = "k" })

local function groundParams(island)
	local list = { island.Ground, island.Rocks, island.Shore }
	for _, p in island.Blockhouse:GetChildren() do
		if FLOORS[p.Name] and p:IsA("BasePart") and p.CanCollide then table.insert(list, p) end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = list
	params.IgnoreWater = true
	return params
end

local function groundAt(frame, params, x, z)
	local hit = Workspace:Raycast(frame * Vector3.new(x, 80, z), Vector3.new(0, -100, 0), params)
	return hit and frame:PointToObjectSpace(hit.Position).Y or nil
end

-- Где пират стоит с первой секунды: на своём участке, а не общей кучей у дома.
function Crew.start(island, post, marker)
	local plan = Squad.DUTIES[post]
	if not plan then return marker end
	local frame = island:GetPivot()
	local stop = plan.stops[1]
	local y = groundAt(frame, groundParams(island), stop[1], stop[2])
	if not y or y < 1 then return marker end
	local at = frame * Vector3.new(stop[1], y, stop[2])
	local look = frame * Vector3.new(stop[3], y, stop[4])
	return { Position = at, CFrame = CFrame.lookAt(at, look) }
end

local function characters()
	local list = {}
	for _, plr in Players:GetPlayers() do
		if plr.Character then table.insert(list, plr.Character) end
	end
	return list
end

local function makeEnv(island, enemies)
	local frame = island:GetPivot()
	local ground = groundParams(island)
	local solid = OverlapParams.new()
	solid.FilterType = Enum.RaycastFilterType.Include
	solid.FilterDescendantsInstances = { island.Blockhouse, island.Interior, island.Vegetation }
	solid.RespectCanCollide = true
	local sight = RaycastParams.new()
	sight.FilterType = Enum.RaycastFilterType.Exclude
	sight.IgnoreWater = true
	sight.RespectCanCollide = true

	local env = { frame = frame, pause = task.wait }
	function env.random(a, b)
		if not a then return math.random() elseif b then return math.random(a, b) end
		return math.random(a)
	end
	function env.ground(x, z) return groundAt(frame, ground, x, z) end
	function env.obstacle(x, y, z)
		local top
		local box = frame * CFrame.new(x, y + 3.2, z)
		for _, p in Workspace:GetPartBoundsInBox(box, Vector3.new(2.8, 3.6, 2.8), solid) do
			if not FLOORS[p.Name] then
				local cf, s = p.CFrame, p.Size
				local half = (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z) / 2
				top = math.max(top or -math.huge, frame:PointToObjectSpace(p.Position).Y + half)
			end
		end
		return top
	end
	function env.refresh()
		local skip = characters()
		table.insert(skip, enemies)
		sight.FilterDescendantsInstances = skip
	end
	function env.los(ax, ay, az, bx, by, bz)
		local a = frame * Vector3.new(ax, ay, az)
		return Workspace:Raycast(a, frame * Vector3.new(bx, by, bz) - a, sight) == nil
	end
	function env.clear(from, to) return Workspace:Raycast(from, to - from, sight) == nil end
	return env
end

local function body(rig)
	local hum = rig:FindFirstChildOfClass("Humanoid")
	local root = rig:FindFirstChild("HumanoidRootPart")
	if not hum or not root then return nil end
	-- Плавный поворот отдельно от ног: пират может пятиться и идти боком, не
	-- отводя ствол. Прямая запись CFrame дёргала бы его каждый такт.
	local pin = Instance.new("Attachment")
	pin.Name, pin.Parent = "SquadPin", root
	local turn = Instance.new("AlignOrientation")
	turn.Name = "SquadTurn"
	turn.Mode = Enum.OrientationAlignmentMode.OneAttachment
	turn.Attachment0 = pin
	turn.MaxTorque, turn.Responsiveness = 60000, 16
	turn.Enabled, turn.Parent = false, root
	return {
		rig = rig, hum = hum, root = root, turn = turn, hp = hum.Health / hum.MaxHealth * 100,
		id = rig, post = rig:GetAttribute("IslandPost"),
		react = rig:GetAttribute("ReactDelay") or .6, boss = rig:GetAttribute("IslandBoss") == true,
	}
end

local function set(rig, name, value)
	if rig:GetAttribute(name) ~= value then rig:SetAttribute(name, value) end
end

local function obey(state, s, now)
	local frame, order, hum = state.env.frame, s.order, s.hum
	if s.disabled then
		s.turn.Enabled = false
		hum.AutoRotate = true
		return
	end
	if order.fx then
		local goal = frame * Vector3.new(order.fx, 0, order.fz)
		local flat = (goal - s.root.Position) * Vector3.new(1, 0, 1)
		if flat.Magnitude > .5 then s.turn.CFrame = CFrame.lookAlong(Vector3.zero, flat.Unit) end
		hum.AutoRotate, s.turn.Enabled = false, true
	else
		hum.AutoRotate, s.turn.Enabled = true, false
	end
	if order.x then
		hum.WalkSpeed = order.speed or 8
		hum:MoveTo(frame * Vector3.new(order.x, s.y - 3, order.z))
		s.walking = true
	elseif s.walking then
		s.walking = false
		hum:MoveTo(s.root.Position)
	end
	if order.jump then hum.Jump = true end

	local rig, clock = s.rig, Workspace:GetServerTimeNow()
	set(rig, "Pose", order.pose or "Guard")
	set(rig, "SquadRole", s.aware and s.role or nil)
	if order.cry then
		rig:SetAttribute("Caller", order.cry == "call")
		rig:SetAttribute("CryAt", clock)
		set(rig, "Detected", true)
	end
	if order.say then
		rig:SetAttribute("Say", order.say)
		rig:SetAttribute("SayAt", clock)
	end
	if order.standDown then set(rig, "Detected", false) end
	if order.fire then
		local p = order.fire
		if p.root.Parent then
			Watch.burst(rig, p.root, state.env.clear, state.chance)
		end
	end
end

-- Кто попал: стрелявший помечен creator (револьвер, турели); нет метки — последний
-- слышный выстрел, и лишь потом ближайший. Втроём «ближайший» — часто не тот.
local function attacker(state, s, players)
	local tag = s.hum:FindFirstChild("creator")
	local who = tag and tag:IsA("ObjectValue") and tag.Value
	if who and who:IsA("Model") then who = Players:GetPlayerFromCharacter(who) end
	local shot = state.lastShot
	local id = who and who:IsA("Player") and who.UserId or shot and os.clock() - shot.t < 1 and shot.id
	local best, bestD
	for _, p in players do
		if p.id == id then return p end
		local d = (p.root.Position - s.root.Position).Magnitude
		if not bestD or d < bestD then best, bestD = p, d end
	end
	return best
end

-- Пополнение выходит там, где его никто не видит: не из воздуха на глазах у игрока.
local function hiddenSpot(state, players, post)
	local brain, env = state.brain, state.env
	local function free(x, z)
		local cell = brain:nearestWalk(x, z, true)
		if not cell then return nil end
		local cx, cz = Squad.pos(cell)
		local y = brain.y[cell]
		for _, p in players do
			local d = math.sqrt((p.x - cx) ^ 2 + (p.z - cz) ^ 2)
			if d < 34 or d < 150 and env.los(p.x, p.y + 1.5, p.z, cx, y + 3, cz) then return nil end
		end
		for _, s in state.bodies do
			if s.x and math.sqrt((s.x - cx) ^ 2 + (s.z - cz) ^ 2) < 6 then return nil end
		end
		return env.frame * Vector3.new(cx, y, cz)
	end
	local stop = Squad.DUTIES[post].stops[1]
	local spot = free(stop[1], stop[2])
	for _ = 1, 10 do
		if spot then break end
		spot = free(math.random(-30, 30), math.random(-32, 2))      -- за домом
	end
	return spot
end

-- Игроков больше — отряд сильнее: здоровье, темп огня и новые бойцы (Squad.POWER).
local function grow(state, soldiers, players, now)
	if state.brain:setLevel(#players) then
		local power = state.brain.power
		state.chance = function(d, v) return Squad.hitChance(d, v, power.aim) end
		state.island:SetAttribute("SquadLevel", state.brain.level)
		print(("[Пиратская база] игроков %d: сила отряда %d"):format(#players, state.brain.level))
	end
	local power = state.brain.power
	for _, s in soldiers do
		if s.hum.MaxHealth < power.hp then
			local share = s.hum.Health / s.hum.MaxHealth
			s.hum.MaxHealth = power.hp
			s.hum.Health = share * power.hp
		end
	end
	-- добитому отряду подмогу не шлём: бой, который почти выигран, не начинается заново
	if (state.joined or 0) >= power.extra or #soldiers < 4 or not Crew.enlist or now < (state.nextJoin or 0) then return end
	state.nextJoin = now + 1.5
	local post = Squad.RESERVE[(state.joined or 0) + 1]
	local at = hiddenSpot(state, players, post)
	if at and Crew.enlist(state.island, state.enemies, post, Crew.RESERVE[post], { Position = at, CFrame = CFrame.new(at) }) then
		state.joined = (state.joined or 0) + 1
	end
end

local function sample(state)
	local frame = state.env.frame
	local players, soldiers = {}, {}
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 then
			local at = frame:PointToObjectSpace(root.Position)
			if Vector2.new(at.X, at.Z).Magnitude < REACH then
				local v = frame:VectorToObjectSpace(root.AssemblyLinearVelocity)
				table.insert(players, { id = plr.UserId, root = root, x = at.X, y = at.Y, z = at.Z, vx = v.X, vz = v.Z })
			end
		end
	end
	for _, rig in state.enemies:GetChildren() do
		local s = state.bodies[rig]
		if not s and rig:IsA("Model") and rig:GetAttribute("DuskIndex") then
			s = body(rig)
			state.bodies[rig] = s
		end
		if not s then continue end
		if s.hum.Health <= 0 or not s.root.Parent then
			s.turn.Enabled = false
			continue
		end
		local at = frame:PointToObjectSpace(s.root.Position)
		local look = frame:VectorToObjectSpace(s.root.CFrame.LookVector)
		s.x, s.y, s.z, s.lx, s.lz = at.X, at.Y, at.Z, look.X, look.Z
		s.disabled = rig:GetAttribute("OnFire") == true
		s.detected = rig:GetAttribute("Detected") == true
		local hp = s.hum.Health / s.hum.MaxHealth * 100      -- мозг считает в процентах
		if hp < s.hp - .01 then
			local who = attacker(state, s, players)
			s.hurtFrom, s.detected = who, who ~= nil or s.detected
		end
		s.hp = hp
		table.insert(soldiers, s)
	end
	return soldiers, players
end

local function run(island, enemies)
	local env = makeEnv(island, enemies)
	local brain = Squad.new(env)
	local state = { island = island, chance = Squad.hitChance, env = env, brain = brain, enemies = enemies, bodies = {} }
	if not brain:build() then
		warn("[Пиратская база] сетка острова не построилась — отряд стоит на постах")
		return
	end
	brains[island] = state
	print(("[Пиратская база] отряд готов: клеток %d"):format(#brain.cells))
	while island.Parent and enemies.Parent do
		local now = os.clock()
		env.refresh()
		local soldiers, players = sample(state)
		if #soldiers == 0 and next(state.bodies) then break end
		if #soldiers > 0 then
			local ok, err = pcall(function()
				-- насторожился (полшкалы): идёт смотреть сам, сосед только повернётся
				for _, s in soldiers do
					local rig = s.rig
					if not s.aware and (rig:GetAttribute("Track") or 0) >= .5 and rig:GetAttribute("SeenX")
						and now - (s.suspectT or -99) > 6 then
						s.suspectT = now
						local at = env.frame:PointToObjectSpace(Vector3.new(rig:GetAttribute("SeenX"), s.root.Position.Y, rig:GetAttribute("SeenZ")))
						brain:suspicion(at.X, at.Z, 24, s)
					end
				end
				island:SetAttribute("SquadPhase", brain:step(now, soldiers, players))
				for _, s in soldiers do obey(state, s, now) end
				grow(state, soldiers, players, now)
			end)
			if not ok then warn("[Пиратская база] ИИ: " .. tostring(err)) task.wait(1) end
		end
		task.wait(TICK)
	end
	brains[island] = {}        -- перебиты: второй раз отряд не собираем
end

function Crew.owns(island)
	return island.Name == Crew.ISLAND
end

function Crew.adopt(island)
	if brains[island] then return end
	local enemies = island:FindFirstChild("Enemies")
	if not enemies then return end
	brains[island] = {}
	task.spawn(run, island, enemies)
end

-- Выстрел игрока: слышен, пока отряд спокоен. В бою место и так известно.
function Crew.heard(island, position, radius)
	local state = brains[island]
	if not state or not state.brain then return end
	-- запоминаем, КТО стрелял: по нему раненый пират и ответит
	local id, near
	for _, plr in Players:GetPlayers() do
		local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		local d = root and (root.Position - position).Magnitude
		if d and d < 14 and (not near or d < near) then id, near = plr.UserId, d end
	end
	state.lastShot = { id = id, t = os.clock() }
	local at = state.env.frame:PointToObjectSpace(position)
	state.brain:suspicion(at.X, at.Z, radius)
end

return Crew
