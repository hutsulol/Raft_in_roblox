-- ./bin/lune.exe run tests/boat_civilians.luau
-- Настоящие спецификации, риг и обработчики катера. Лучи и сигналы задаёт стенд.
local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, CF, I = rb.Vector3, rb.CFrame, rb.Instance
local server, shared = "src/ServerScriptService/", "src/ReplicatedStorage/"
local boat = fs.readFile(server .. "PiratePatrolBoat.server.lua")
local function section(s, first, last)
	local a = assert(s:find(first, 1, true), first)
	return s:sub(a, assert(s:find(last, a, true), last)-1)
end
local now, blocked, shouts, corpses = 0, false, 0, 0
local storage, world = I.new("Folder"), { GetServerTimeNow = function() return now end }
function world:Raycast() return blocked end
local player = {UserId = 42, Character = I.new("Model"), IsA = function(_, k) return k == "Player" end}
local function child(class, name, parent)
	local obj = I.new(class)
	obj.Name, obj.Parent = name, parent
	if class == "Part" then obj.Position = V.zero end
	return obj
end
local shooter = child("Part", "HumanoidRootPart", player.Character)
shooter.CFrame = CF.new(0, 4, -30)
shooter.Position = shooter.CFrame.Position
local env = {
	Vector3 = V, CFrame = CF, Instance = I, Enum = rb.Enum, UDim2 = rb.UDim2, Color3 = rb.Color3,
	ReplicatedStorage = storage, Workspace = world, workspace = world, AGGRO_SHOT_RANGE = 300,
	Players = { GetPlayerByUserId = function(_, id) return id == 42 and player end },
	os = {clock = function() return now end}, RaycastParams = {new = function() return {} end},
	_G = {OnQuestEvent = error, SpawnPirateCoins = error, NightSummary = {kill = error}},
	Debris = { AddItem = function(_, obj, t)
		if obj:IsA("BillboardGui") then shouts += 1 else assert(t == 6) corpses += 1 end
	end },
}
local function run(code)
	return luau.load(code, { environment = env, injectGlobals = true })()
end
local signals = {}
rb.implementProperty("Humanoid", "HealthChanged", function(h)
	signals[h] = signals[h] or {}
	return {Connect = function(_, fn) table.insert(signals[h], fn) end}
end)
local function damage(h, dmg)
	h.Health = math.max(0, h.Health - dmg)
	for _, fn in signals[h] do fn(h.Health) end
end
rb.implementMethod("Humanoid", "TakeDamage", damage)
local face = run(fs.readFile(shared .. "CharacterFace.lua"))
env.game = {GetService = function() return {WaitForChild = function() end} end}
env.require = function() return face end
env.task = {delay = function(_, fn) env.resume = fn end}
env.MarineCrew = run(fs.readFile(shared .. "MarineCrew.lua"))
env.Logic = run(fs.readFile(server .. "PatrolLogic.lua"))
env.script = {Parent = {WaitForChild = function(_, name) return name end}}
env.require = function(key) return assert(env[key], key) end
for _, name in {"WorkerClips","WorkerMotion","WorkerDeck","WorkerBrain","WorkerRescue"} do
	env[name] = run(fs.readFile(server .. name .. ".lua"))
end
local observer = child("Model", "Observer", storage)
child("Part","HumanoidRootPart",observer).Position = V.new(0,0,-100)
child("Humanoid","Humanoid",observer).Health = 100
env.Players.GetPlayers = function() return {{Character = observer}} end
for _, name in {"PromptButtonHoldBegan","PromptButtonHoldEnded","Triggered"} do
	rb.implementProperty("ProximityPrompt", name, function() return {Connect = function() end} end)
end
env.Civilian = run(fs.readFile(server .. "BoatCivilian.lua"))
local specs, Boat = run(section(boat, "local CARGO_POSTS", "local MARINES")
	.. section(boat, "local BODY =", "local warned")
	.. section(boat, "local Rig =", "local Pirate =")
	.. section(boat, "local Boat =", "local function readMarkers")
	.. "return TYPES, Boat")
local std = run("return " .. fs.readFile(shared .. "CrewClips.lua"):match("local STD_R6 = (%b{})"))
local function template(folder, name, prop, hand)
	local m = child("Model", name, folder)
	child("Folder", "FaceTextures", m)
	local root = child("Part", "HumanoidRootPart", m)
	root.CFrame = CF.identity
	local torso = child("Part", "Torso", m)
	for i, limb in {"Torso","Head","Left Arm","Right Arm","Left Leg","Right Leg"} do
		local motor = ({"RootJoint","Neck","Left Shoulder","Right Shoulder","Left Hip","Right Hip"})[i]
		local j = child("Motor6D", motor, torso)
		j.Part0, j.Part1 = i == 1 and root or torso, i == 1 and torso or child("Part", limb, m)
		j.Part1.Size = i == 1 and V.new(2,2,1) or i == 2 and V.new(2,1,1) or V.new(1,2,1)
		j.C0, j.C1 = table.unpack(std[motor])
		j.Part1.CFrame = j.Part0.CFrame * j.C0 * j.C1:Inverse()
		j.Part1.Position = j.Part1.CFrame.Position
	end
	-- Нарочно ближе к торсу, чем к руке.
	local item = child("Part", prop, m)
	item.Size = prop == "Crate" and V.new(1.25,1.27,1.28) or V.new(.18,.46,2.02)
	item.CFrame = CF.new(0, 0, -.5)
	local weld = child("WeldConstraint", "Grip", item)
	weld.Part0, weld.Part1 = item, m[hand]
end
local function makeBoat(id)
	local spec = specs[id]
	local folder, parts, posts = I.new("Model"), {}, {}
	folder.Parent = I.new("Folder")
	local hull = child("Part", "Hull", folder)
	hull.Size, folder.PrimaryPart = V.new(9,4,spec.lenM*3), hull
	if id == "RaiderL0" then
		local src = rb.deserializeModel(fs.readFile("src/ServerStorage/PirateRaiderAssets.rbxmx"))[1]
		local raider = src:FindFirstChild("PirateRaiderL0", true)
		raider.Parent = folder
		folder.PrimaryPart = raider.PrimaryPart
		for _, p in raider:GetDescendants() do
			if p:IsA("BasePart") then table.insert(parts,{part=p,rel=raider.PrimaryPart.CFrame:ToObjectSpace(p.CFrame)}) end
		end
	else
		parts[1] = {part=hull, rel=CF.new(-spec.hullToOrigin*3)}
	end
	for _, post in spec.posts do table.insert(posts, env.Logic.post(post,3)) end
	return setmetatable({folder=folder, spec=spec, parts=parts, posts=posts, scale=3, age=0,
		originCF=CF.identity, heading=-V.zAxis, side=1, phase="APPROACH", crew={{state="WATCH",mirrorTo=function() end}},
		center=function() end, log=function() end, abandoned=function(b) b.abandonedOnce=true end}, Boat)
end
local function position(b)
	return env.Civilian.position(b.spec.civilian, 3, b.posts, b.parts, b.folder.PrimaryPart)
end
local cargo = makeBoat("Cargo")
cargo:spawnCivilian()
assert(not cargo.civilian)
local models = child("Folder", "MarineModels", storage)
cargo:spawnCivilian()
assert(not cargo.civilian and #cargo.crew == 1)
local goal = position(cargo)
local box = child("Part", "Cargo_Crate_A", cargo.folder)
box.Size = V.new(2, 3, 2)
cargo.parts[2] = {part=box,rel=CF.new(goal+V.yAxis)}
local free, faceDir = position(cargo)
assert((free-goal):Dot(faceDir) >= 1.75 and (free-cargo.posts[1].standV).Magnitude >= 3.5)
box.Size = V.new(20, 8, 24)
assert(not position(cargo))

template(models, "Crew_loader", "Crate", "Left Arm")
template(models, "Crew_mechanic", "Wrench", "Right Arm")
local raider = fs.readFile(shared .. "RaiderCombat.lua")
env.boats, env.W = {}, I.new("Folder")
local combat, flyBy = run("local M, burst, chips = {}, function() end, function() end\n"
	.. section(raider, "local function hurt", "local function chips")
	.. section(raider, "function M.bulletImpact", "function M.flood")
	.. section(raider, "local function flyBy", "RS.Heartbeat:Connect") .. "return M, flyBy")
local hitPerson = run("local shooterId, HUMANOID_DAMAGE, dmgMult = 42, 100, .2\n"
	.. section(fs.readFile(server .. "ShipCombat.server.lua"), "local function hitPerson", "-- area blast")
	.. "return hitPerson")
local harpoon = run("local Flight = {KILL_UNDER=500}\n"
	.. section(fs.readFile(server .. "HarpoonSystem.server.lua"), "local function hurt", "local function finite")
	.. "return hurt")
for _, id in {"Cargo", "Patrol", "RaiderL0"} do
	local b = makeBoat(id)
	local loader = id == "Cargo"
	local hand, item = loader and "Left Arm" or "Right Arm", loader and "Crate" or "Wrench"
	now, blocked = 0, false
	b:spawnCivilian()
	local c = assert(b.civilian)
	assert(#b.crew == 1 and b:aliveCrew() == 1 and not c.target and not c.shoot and not b.aggro)
	assert(c.model.Name == (loader and "Crew_loader" or "Crew_mechanic"))
	assert(c.model.Head.CanTouch and c.model.Head.CanQuery and not c.model.Head.CanCollide)
	local grip = c.model[hand].CFrame:ToObjectSpace(c.model[item].CFrame)
	local at = c.model[item].CFrame.Position
	now = .5
	b:updateCivilian(.5)
	local travel = (c.model[item].CFrame.Position-at).Magnitude
	assert(travel > .2 and ((c.model[hand].CFrame*grip).Position-c.model[item].CFrame.Position).Magnitude < .001)
	assert(c.model:GetAttribute("FaceEmotion") == "Focused")
	now = 5
	b:updateCivilian(.5)
	assert(c.model:GetAttribute("FaceEmotion") == "Idle" and not b.aggro)
	local before = shouts
	blocked = true
	if id == "RaiderL0" then
		assert(not combat.bulletImpact(b, {}, {Instance=c.model.Head}, .2, player))
	else
		hitPerson(c.hum, c.model)
	end
	assert(c.hum.Health == b.spec.hp-20 and shouts == before and not b.aggro)
	assert(c.model:GetAttribute("LastHitBy") == 42)
	assert(c.model:GetAttribute("FaceEmotion") == "Hit")
	now = 6
	b:updateCivilian(.5)
	env.resume()
	assert(c.model:GetAttribute("FaceEmotion") == "Scared" and c.model.Head.CFrame.Y < c.localPos.Y+3.7)
	now, blocked = 11, false
	b:updateCivilian(.5)
	assert(c.state == "Work")
	env.boats[1] = b
	flyBy(-V.xAxis*50,V.xAxis*50)
	b:updateCivilian(.5)
	assert(c.state == "Cower" and not b.aggro and shouts == before)
	now = 17
	b.crew[1].lastShotAt = now
	b:updateCivilian(.5)
	assert(c.state == "Cower" and not b.aggro)
	local victim = {model=I.new("Model"),rig=c.rig}
	b:witnessHit(victim)
	assert(shouts == before)
	victim.model:SetAttribute("LastHitBy", player.UserId)
	b:witnessHit(victim)
	assert(shouts == before+1 and b.aggro and b.crew[1].target == shooter and not c.target)
	b.crew[1].dead = true
	b:course(.05,V.new(0,0,-100),-V.zAxis,20)
	b:updateCivilian(.5)
	assert(b.phase=="DERELICT" and b.abandonedOnce and b:aliveCrew()==0 and c.model:GetAttribute("FaceEmotion")=="Sad")
	for _, arm in {"Left Arm","Right Arm"} do
		assert((c.model[arm].CFrame * -V.yAxis).Y > c.model.Head.CFrame.Y)
	end
	if id == "RaiderL0" then
		b.onAttacked = function() end
		combat.impact(b, c.model.Head, c.rig.hrp.Position, 1, player)
		assert(c.hum.Health == 45 and shouts == before+1)
	end
	local old = corpses
	harpoon(player,c.hum,c.model)
	damage(c.hum,0)
	assert(c.dead and not b.civilian and corpses == old+1 and not b.aggro and c.model:GetAttribute("FaceEmotion")=="Dead")
	b.folder:Destroy()
	assert(not c.model.Parent)
	print(("%s: %.2f %.2f %.2f, ход предмета %.2f"):format(id,c.localPos.X,c.localPos.Y,c.localPos.Z,travel))
end
local guarded = makeBoat("Cargo")
guarded:spawnCivilian()
local passenger = guarded.civilian
harpoon(player, passenger.hum, passenger.model)
damage(passenger.hum,0)
guarded:course(.05,V.new(0,0,-100),-V.zAxis,20)
assert(guarded:aliveCrew() == 1 and not guarded.abandonedOnce and not guarded.aggro)
assert(shouts == 3 and corpses == 4)
print("OK", shouts, "крика,", corpses, "смерти без наград")
