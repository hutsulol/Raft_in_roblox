-- Один и тот же серверный цикл до и после правки. Плоскость с ящиком сбоку.
local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, CF = R.Vector3, R.CFrame
local folder = "src/ServerScriptService/"
local defs = luau.load(fs.readFile("src/ReplicatedStorage/PirateIslandDefs.lua"))()
local function obj(name)
	local t = { Name = name, children = {}, attrs = {} }
	function t:GetChildren() return self.children end
	function t:IsA(k) return k == "Model" end
	function t:WaitForChild(k) return k end
	function t:FindFirstChild(k) return self[k] end
	function t:FindFirstChildWhichIsA(k) return self[k] end
	function t:IsDescendantOf(parent)
		return self.Parent == parent or (self.Parent and self.Parent:IsDescendantOf(parent))
	end
	function t:GetAttribute(k) return self.attrs[k] end
	function t:SetAttribute(k, v) self.attrs[k] = v end
	return t
end
local world, island, enemies = obj("Workspace"), obj(defs.ISLAND_NAME), obj("Enemies")
world.children, island.Enemies, enemies.Parent = {island}, enemies, island
island.Parent = world
local rays, blocks, blocked, wall, water = 0, 0, false, false, false
local clock, loop, box, cliff = 0, nil, false, false
function world:GetServerTimeNow() return clock end
function world:Raycast(a, d)
	rays += 1
	if wall and a.Z < 1 and a.Z + d.Z > 1 then return {} end
	if d.Y < -4 and d.X == 0 and d.Z == 0 then
		if cliff and a.Z > 1 then return nil end
		if water and a.Z > 1 then return {Material = "water"} end
		return { Position = V.new(a.X, 0, a.Z), Normal = V.new(0, 1, 0), Material = "stone" }
	end
	if box and d.Z ~= 0 then
		local t = (7 - a.Z) / d.Z
		if t > 0 and t < 1 and math.abs(a.X + t * d.X) >= 3 then return {} end
	end
end
function world:Blockcast(cf, _, d)
	blocks += 1
	if blocked then return {} end
	rays -= 1
	return self:Raycast(cf.Position, d)
end
local paths = 0
function world:CreatePath()
	return { ComputeAsync = function() paths += 1 end, Status = false }
end
local players = {list = {}}
function players:GetPlayers() return self.list end
local function actor(x, z, weapon, alert)
	local m, h = obj("rig"), obj("hum")
	local r = {Position = V.new(x, 3, z), CFrame = CF.new(x,3,z), Parent = m, AssemblyLinearVelocity = V.zero}
	h.Health, h.MaxHealth, h.RootPart, h.Parent = 100, 100, r, m
	function h:MoveTo(p) self.goal = p end
	function h:TakeDamage(amount) self.Health -= amount end
	function h:GetState() return "running" end
	h.HealthChanged = {Connect = function() end}
	function m:GetAttributeChangedSignal() return h.HealthChanged end
	m.Humanoid, m.HumanoidRootPart = h, r
	if weapon then
		m.attrs = { WeaponKind = weapon, HomeX = x, HomeZ = z, Detected = alert }
		m.Parent = enemies
		table.insert(enemies.children, m)
	else
		m.Parent = world
		table.insert(players.list, { Character = m, UserId = #players.list + 1 })
	end
	return m, h, r
end
local function reset()
	enemies.children, players.list, box, cliff, wall = {}, {}, false, false, false
	clock += 50
end
local garrison = luau.load(fs.readFile(folder .. "IslandGarrison.lua"))()
local brain = luau.load(fs.readFile(folder .. "PirateIslandBrain.lua"))()
local tactics = luau.load(fs.readFile(folder .. "PirateTactics.lua"))()
local clips = luau.load(fs.readFile("src/ReplicatedStorage/PirateCrewClips.lua"),
	{environment = {CFrame = CF, script = {Parent = world}}})()
local env = {
	game = {GetService = function(_, k) return k == "Players" and players or world end},
	workspace = world, script = {Parent = world}, Vector3 = V, CFrame = CF,
	Enum = { RaycastFilterType = {Exclude = 1, Include = 2}, Material = {Water = "water"},
		OrientationAlignmentMode = {OneAttachment = 1}, HumanoidStateType = {Dead = "dead"}, PathStatus = {Success = true} },
	RaycastParams = {new = function() return {} end}, Instance = {new = function() return {} end},
	task = {spawn = function(f) if loop then f() else loop = coroutine.create(f) end end,
		defer = function(f, ...) f(...) end, wait = coroutine.yield},
	os = {clock = function() return clock end}, warn = error, _G = {},
	require = function(k)
		if k == "IslandGarrison" then return garrison end
		if k == "PirateIslandBrain" then return brain end
		if k == "PirateTactics" then return tactics end
		if k == "PirateIslandDefs" then return defs end
		if k == "PirateCrewClips" then return clips end
		if k == "BastionCrew" then return {owns = function() return false end} end
		return {has = function() return true end, clips = {}, burst = function() end, play = function() end}
	end,
}
luau.load(fs.readFile(folder .. "PirateIslandAI.server.lua"), {environment = env})()
local function tick()
	clock += .2
	local ok, err = coroutine.resume(loop)
	assert(ok, err)
end
tick()
local hits = 0
for n = 2, 4 do
	reset()
	for i = 1, n do
		actor(-i * 3, 0, "ranged", true)
		actor(i * 3, 37)
	end
	for _ = 1, 4 do tick() end      -- выстрелу предшествует прицеливание (C.aimTime)
	local hit = 0
	for _, p in players.list do if p.Character.Humanoid.Health < 100 then hit += 1 end end
	print(("целей под огнём %d/%d"):format(hit, n))
	hits += hit
end
reset()
actor(0, 40)
local _, sword = actor(0, 0, "melee", true)
tick()
local side = math.abs(sword.goal.X)
reset()
box = true
actor(0, 40)
local _, gun = actor(0, 0, "ranged", true)
tick()
tick()
assert(gun.goal.X == 0, "ушёл до спуска")
tick()
tick()
local cover = math.abs(gun.goal.X)
reset()
actor(0, 40)
actor(0, 0, "ranged", true)
local second = actor(10, 0, "melee", false)
local delay = 0
repeat tick() delay += .2 until second.attrs.Detected or delay > 3
reset()
local _, guard = actor(0, 0, "melee", false)
local _, corpse = actor(0, 12, "melee", false)
corpse.Health = 0
tick()
local body = guard.goal and guard.goal.Z or 0
print(("боковой шаг сабли %.1f, к укрытию %.1f, крик через %.1f с, шаг к телу %.1f"):format(side, cover, delay - .2, body))
assert(hits == 9 and side > 0 and cover > 0 and delay > .2 and delay <= 3 and body > 0)

-- Луч видит игрока за обрывом. Ногам идти туда нельзя даже при сбое поиска пути.
reset()
cliff = true
actor(0, 40)
local _, shore = actor(0, 0, "melee", true)
tick()
assert(paths > 0 and shore.goal.Z <= 1)
water, cliff = true, false
for _ = 1, 10 do tick() assert(shore.goal.Z <= 1) end
water = false
-- Свой на линии огня невидим для луча заглушки и временно не управляется ИИ.
reset()
local _, victim = actor(0, 40)
actor(0, 0, "ranged", true)
local ally = actor(0, 17, "melee", true)
ally.attrs.OnFire = true
for _ = 1, 4 do tick() end
assert(victim.Health == 100 and not ally.Humanoid.goal)
print("обрыв и свой в створе: OK")

local errors = {}
local function check(ok, msg) if not ok then table.insert(errors, msg) end end
for _, event in {"замах", "выход", "стена", "смерть", "спасение", "респавн"} do
	reset()
	local char, hp, root = actor(0, 3)
	local npc = actor(0, 0, "melee", true)
	tick()
	local clip = npc.attrs.ClipOverlay
	assert(clip and clip:match("^Sabre") and hp.Health == 100)
	if event == "замах" then char.attrs.HarpoonOut = true
	elseif event == "выход" then players.list = {}
	elseif event == "стена" then wall = true
	elseif event == "смерть" then hp.Health = 0
	elseif event == "спасение" then char.attrs.RescueState = "land"
	elseif event == "респавн" then players.list[1].Character = actor(0, 3) table.remove(players.list) end
	local before = hp.Health
	tick()
	if event == "замах" then check(npc.attrs.ClipOverlay == clip, "сигнал скрывает замах") end
	for _ = 1, 4 do tick() end
	if event == "замах" then assert(hp.Health < before)
	else check(hp.Health == before, "удар после события " .. event) end
end
reset()
actor(0, 40).attrs.HarpoonOut = true
local pushing = actor(0, 0, "ranged", true)
tick()
check(not pushing.attrs.ClipOverlay, "сигнал скрывает прицеливание")
for _, event in { "выход", "респавн", "смерть", "спасение", "вне дальности", "свой", "смерть стрелка", "стена" } do
	reset()
	local char, hp, root = actor(0, 40)
	local npc, shooter = actor(0, 0, "ranged", true)
	tick()
	assert(hp.Health == 100)
	if event == "выход" then players.list = {}
	elseif event == "респавн" then players.list[1].Character = actor(20, 40) table.remove(players.list)
	elseif event == "смерть" then hp.Health = 0
	elseif event == "спасение" then char.attrs.RescueState = "carried"
	elseif event == "вне дальности" then root.Position = V.new(0, 3, 70)
	elseif event == "свой" then actor(0, 17, "melee", true).attrs.OnFire = true
	elseif event == "смерть стрелка" then shooter.Health = 0
	elseif event == "стена" then box = true root.Position = V.new(24, 3, 40) end
	local before = hp.Health
	for _ = 1, 4 do tick() end
	check(hp.Health == before, "выстрел после события " .. event)
end

reset()
local aiming, hp = actor(0, 40)
aiming.attrs.HarpoonAim = true
local dodger, dodgeHp = actor(0, 0, "ranged", true)
dodger.Name = "Pirate_Bosun"
for _ = 1, 3 do tick() end
check((dodger.attrs.ClipOnce or ""):match("^Dodge") and hp.Health == 100, "выстрел перебил уклонение")
dodgeHp.Health = 0
for _ = 1, 5 do tick() end
check(hp.Health == 100, "убитый при уклонении выстрелил")

reset()
box = true
local _, exposed = actor(0, 40)
local marksman, walker, feet = actor(0, 0, "ranged", true)
for i = 1, 30 do
	tick()
	if i == 1 then check(marksman.attrs.Clip == "Aim_Pistol", "нет прицеливания перед уходом в укрытие") end
	local delta = walker.goal - feet.Position
	if delta.Magnitude > .01 then
		feet.Position += delta.Unit * math.min(delta.Magnitude, walker.WalkSpeed * defs.COMBAT.tick)
	end
end
check(exposed.Health < 100, "стрелок каждый раз прячется до спуска")

for _, scenario in {"вдали", "ходьба", "на месте", "блокировка"} do
	reset()
	math.randomseed(7)
	blocked = scenario == "блокировка"
	for i = 1, 12 do actor((i - 6) * 4, 0, i % 3 == 0 and "ranged" or "melee", scenario ~= "вдали") end
	for i = 1, 4 do
		local _, hp = actor(i * 6 - 15, scenario == "вдали" and 2000 or 40)
		hp.MaxHealth, hp.Health = 100000, 100000
	end
	rays, blocks, paths = 0, 0, 0
	for _ = 1, 50 do
		tick()
		if scenario == "ходьба" then
			for _, m in enemies.children do
				local h, r = m.Humanoid, m.HumanoidRootPart
				local delta = h.goal - r.Position
				if delta.Magnitude > .01 then
					r.Position += delta.Unit * math.min(delta.Magnitude, h.WalkSpeed * defs.COMBAT.tick)
				end
			end
		end
	end
	print(("12 NPC, 4 игрока, %s, 10 с: %.1f лучей/с, %.1f габаритов/с, %.1f путей/с")
		:format(scenario, rays/10, blocks/10, paths/10))
	assert(paths <= 12 * math.ceil(10 / 1.2))
end
assert(#errors == 0, table.concat(errors, ", "))
