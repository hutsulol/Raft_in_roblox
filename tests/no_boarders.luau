-- Директор, спавнер, движение, урон и проверка кровати настоящие.
-- Берём стенд до включения старого режима. Лучи и часы заменены как в combat_boats.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local setup = fs.readFile("tests/combat_boats.luau")
local fixture = setup:sub(1, assert(setup:find("modules.RaidRules.BOARDING = true", 1, true))-1)
local run, modules, env, services, player, world, raft, boats, step, remove, stats, models, kill =
	luau.load(fixture .. [[
	return run, modules, env, services, player, world, raft, boats, step, remove,
		function() return damage, crates end, models, kill
]], {environment={require=function(name) return require(name) end}, injectGlobals=true})("assets/models/CombatBoats.rbxm")
local S, api = "src/ServerScriptService/", env._G
local rules = modules.RaidRules
assert(not rules.BOARDING)
math.randomseed(6828)
modules.BoarderBrain = run(fs.readFile(S.."BoarderBrain.lua"))
modules.AssetFind, modules.HarpoonFlight, modules.CrewClips = {}, {}, {}
services.Players.PlayerAdded = {Connect=function() end}
local team = {}
services.Players.GetPlayers = function() return team end
run(fs.readFile(S.."SwimmingPirate.server.lua"))
run(fs.readFile(S.."PirateSpawns.server.lua"))
assert(not api.SpawnSwimmingPirate and not api.SwimBoarderFrom)
local contacts, spawns, ammo, shots = 0, 0, 0, 0
api.SpawnSwimmingPirate = function() spawns+=1 end
api.SwimBoarderFrom = function() contacts+=1 return true end
api.SpawnAmmoCase = function(pos, mode)
	assert(mode=="sea" and pos.Magnitude > 30)
	ammo+=1
end
modules.MuzzleFX.burst = function() shots+=1 end
local day, lighting = {Value=1}, services.Lighting
services.ReplicatedStorage = {WaitForChild=function() return day end, FindFirstChild=function() return day end}
local bed = fs.readFile("src/ReplicatedStorage/Bed/Script.server.lua")
local blocked = luau.load(bed:sub(assert(bed:find("local function waveUncleared",1,true)),
	assert(bed:find("local function getSleepingCount",1,true))-1).."return waveUncleared",
	{environment={workspace=world, ReplicatedStorage=services.ReplicatedStorage}})()
local threads = {}
local function resume(t)
	local ok, err = coroutine.resume(t)
	assert(ok,tostring(err))
end
env.task = {wait=coroutine.yield, spawn=function(fn)
	local t = coroutine.create(fn)
	table.insert(threads, t)
	resume(t)
end}
local roll = .25
env.Random = {new=function() return {
	NextNumber=function() return roll end,
	NextInteger=function(_,lo,hi) return math.random(lo,hi) end,
} end}
lighting.ClockTime = 10
run(fs.readFile(S.."WaveDirector.server.lua"))
local poll, phase = threads[1], threads[2]
local expected = {[3]=1,[5]=1,[6]=1,[7]=1,[8]=2,[9]=3}
for n=1,4 do
	team[n] = {Character=n==1 and player or player:Clone()}
	team[n].Character.Parent = world
	roll = n%2==1 and .25 or .75
	for night=1,40 do
		day.Value, lighting.ClockTime = night, 19
		local before, rewards = stats()
		local cases, fired = ammo, shots
		resume(phase)
		local count = expected[night] or 0
		if night<5 then assert(not world:GetAttribute("WaveTelegraph")) end
		if count>0 then
			assert(blocked())
			local wave = threads[#threads]
			while coroutine.status(wave)~="dead" do
				resume(poll)
				assert(blocked())
				resume(wave)
			end
		end
		assert(#boats==count and spawns==0)
		for index,b in boats do
			assert(not b.raid.onBoarder and not modules.CombatBoat.launch(b,raft.PrimaryPart.Position))
			assert(b.folder:GetAttribute("CrateGiven") == (index>1 and true or nil))
			for _,p in b.crew do assert(not api.PirateBoatOverboard(p.model)) end
			if night==5 then assert(b.crewHP==40+10*(n-1) and b.hullHP==150+30*(n-1)) end
		end
		for _=1,(night==3 and 480 or 360) do
			for _,b in boats do
				if b.phase=="LEAVE" then continue end
				step(b,1)
				local dist = (b.originCF.Position-raft.PrimaryPart.Position).Magnitude
				assert(dist>=b.raftRad+b.halfHull and (night~=3 or dist>=89.99))
				for _,p in b.crew do
					if p.model.Parent~=b.folder or p.overboard or p.model:GetAttribute("Boarding")
						or (p:worldCF().Position-raft.PrimaryPart.Position).Magnitude<=b.raftRad then contacts+=1 end
				end
			end
		end
		if night==3 then
			local b = boats[1]
			assert(b.phase=="LEAVE" and b.warnings==3 and shots-fired==3 and stats()==before)
			assert(not api.PirateBoatOverboard(b.crew[1].model))
		elseif count>0 then
			assert(shots>fired, "нет огня в ночь "..night)
			if night==5 then assert(stats()>before) end
			for index,b in boats do
				resume(poll)
				assert(blocked())
				if night==6 then
					for _,p in b.crew do kill(p.hum) end
					step(b,1)
					assert(b.phase=="DERELICT")
					resume(poll)
					assert(not blocked())
				elseif night==7 then
					b:hullHit(b.originCF.Position,.8*b.hullMax/100,false)
					step(b,1)
					assert(b.phase=="LEAVE" and not api.PirateBoatOverboard(b.crew[1].model))
					resume(poll)
					assert(not blocked())
				end
				b:hullHit(b.originCF.Position,10,false)
				assert(b.folder:GetAttribute("RaidOver"))
			end
		end
		resume(poll)
		assert(not blocked() and world:GetAttribute("WaveClearedNight")==night)
		local _, crates = stats()
		local wins = night>=5 and count>0 and 1 or 0
		assert(crates-rewards==wins and ammo-cases==(roll<.5 and wins or 0))
		assert(contacts==0 and spawns==0)
		lighting.ClockTime = 6
		resume(phase)
		while #boats>0 do remove(boats[1]) end
	end
end

-- Попадание до прохода и резерв при отсутствии модели в плейсе.
local function warning()
	assert(api.SpawnRaidBoat(env.Vector3.zAxis,1,1,nil,1,rules.warning,true,true))
	return boats[1]
end
local b = warning()
local _, old = stats()
local cases = ammo
b:hullHit(b.originCF.Position,1,false)
assert(b.phase=="WRECK" and b.folder:GetAttribute("RaidOver") and ammo==cases+1 and select(2,stats())==old+1)
remove(b)
modules.RaiderCombat.crewSupport = function() return false end
modules.RaiderCombat.threat = function() return nil end
models.Parent=nil
b = warning()
local before = stats()
for _=1,500 do step(b,1) if b.phase=="LEAVE" then break end end
assert(b.phase=="LEAVE" and b.warnings==3 and stats()==before)
remove(b)
print("OK — 40 ночей × 1–4 игрока, без контактов и вызовов десанта, кровать открывается до рассвета")
