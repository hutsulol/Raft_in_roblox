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
	function t:GetAttribute(k) return self.attrs[k] end
	function t:SetAttribute(k, v) self.attrs[k] = v end
	return t
end
local world, island, enemies = obj("Workspace"), obj(defs.ISLAND_NAME), obj("Enemies")
world.children, island.Enemies, enemies.Parent = {island}, enemies, island
local clock, loop, box, cliff = 0, nil, false, false
function world:GetServerTimeNow() return clock end
function world:Raycast(a, d)
	if d.Y < -4 and d.X == 0 and d.Z == 0 then
		if cliff and a.Z > 1 then return nil end
		return { Position = V.new(a.X, 0, a.Z), Normal = V.new(0, 1, 0), Material = "stone" }
	end
	if box and d.Z ~= 0 then
		local t = (7 - a.Z) / d.Z
		if t > 0 and t < 1 and math.abs(a.X + t * d.X) >= 3 then return {} end
	end
end
function world:Blockcast(cf, _, d) return self:Raycast(cf.Position, d) end
local paths = 0
function world:CreatePath()
	paths += 1
	return { ComputeAsync = function() end, Status = false }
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
		table.insert(players.list, { Character = m, UserId = #players.list + 1 })
	end
	return m, h, r
end
local function reset()
	enemies.children, players.list, box, cliff = {}, {}, false, false
	clock += 50
end
local garrison = luau.load(fs.readFile(folder .. "IslandGarrison.lua"))()
local brain = luau.load(fs.readFile(folder .. "PirateIslandBrain.lua"))()
local tactics = luau.load(fs.readFile(folder .. "PirateTactics.lua"))()
local env = {
	game = {GetService = function(_, k) return k == "Players" and players or world end},
	workspace = world, script = {Parent = world}, Vector3 = V, CFrame = CF,
	Enum = { RaycastFilterType = {Exclude = 1, Include = 2}, Material = {Water = "water"},
		OrientationAlignmentMode = {OneAttachment = 1}, HumanoidStateType = {Dead = "dead"}, PathStatus = {Success = true} },
	RaycastParams = {new = function() return {} end}, Instance = {new = function() return {} end},
	task = {spawn = function(f) if loop then f() else loop = coroutine.create(f) end end, wait = coroutine.yield},
	os = {clock = function() return clock end}, warn = error, _G = {},
	require = function(k)
		if k == "IslandGarrison" then return garrison end
		if k == "PirateIslandBrain" then return brain end
		if k == "PirateTactics" then return tactics end
		if k == "PirateIslandDefs" then return defs end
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
-- Свой на линии огня невидим для луча заглушки и временно не управляется ИИ.
reset()
local _, victim = actor(0, 40)
actor(0, 0, "ranged", true)
local ally = actor(0, 17, "melee", true)
ally.attrs.OnFire = true
for _ = 1, 4 do tick() end
assert(victim.Health == 100 and not ally.Humanoid.goal)
print("обрыв и свой в створе: OK")
