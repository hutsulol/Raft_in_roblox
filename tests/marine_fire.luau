-- ./bin/lune.exe run tests/marine_fire.luau
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, C = r.Vector3, r.CFrame
local function server(name)
	return fs.readFile("src/ServerScriptService/" .. name .. ".lua")
end
local B = luau.load(server("BoarderBrain"), {environment={Vector3=V}})()
local Fire = require("../src/ServerScriptService/MarineFire")
local swimmer = server("SwimmingPirate.server")
local damage = assert(tonumber(swimmer:match("local ATTACK_DAMAGE%s*=%s*(%d+)")))
local function clear() return true end
local function marine(i)
	return {id=i, pos=V.zero, phase="deck", rifle=true, landed=0}
end

local models = r.deserializeModel(fs.readFile("assets/models/MarineModels.rbxm"))[1]
local weapon = luau.load("return function(pirate) " .. swimmer:sub(swimmer:find("local hasGun,",1,true),
	swimmer:find("local GUN_MELEE",1,true)-1) .. "return rifle end", {environment={Fire=Fire}})()
local armed = 0
for _, m in models:GetChildren() do
	local tool = m:FindFirstChildOfClass("Tool")
	if tool then
		assert(weapon(m) == tool.Handle)
		armed += 1
	end
end
assert(armed == 15 and Fire.isRifle("Riffle_Hero") and Fire.isRifle("Rifle_pcash"))
assert(not weapon(models.Captive))
for _, name in {"Hero_Revolver","Marine_Rifleman_1","Weapon","Pistol","Sabre"} do
	assert(not Fire.isRifle(name))
end
assert(Fire.chance(9,8) > Fire.chance(45,8) and Fire.chance(15,0) > Fire.chance(15,16))

local a = {id={}, pos=V.xAxis*20, deck=true, hp=100}
local b = {id={}, pos=V.zAxis*20, deck=true, hp=100, sentry=true}
local s = marine(1)
assert(Fire.step(s,0,a,clear)=="ready")
assert(Fire.step(s,1.2,a,clear)=="aim" and Fire.step(s,1.99,a,clear)=="aim")
assert(Fire.step(s,2,a,clear)=="shot" and Fire.step(s,2.1,a,clear)=="burst")
assert(Fire.step(s,2.16,a,clear)=="shot" and Fire.step(s,2.32,a,clear)=="shot")
assert(not s.burst and not Fire.step(s,2.5,a,clear))
assert(Fire.step(s,6,b,clear)=="aim" and Fire.step(s,6.81,b,clear)=="shot")
assert(not Fire.step(s,7,b,function() return false end) and not s.burst)
for _, reason in {"swim","jump","retreat","unarmed","wall","close","far","swap","rescue","protected","dead","left","water"} do
	local p, c = marine(1), table.clone(a)
	assert(Fire.step(p,3,c,clear)=="aim")
	if reason=="swim" or reason=="jump" or reason=="retreat" then p.phase = reason end
	if reason=="close" then c.pos = V.xAxis*8 end
	if reason=="far" then c.pos = V.xAxis*46 end
	if reason=="unarmed" then p.rifle = false end
	if reason=="rescue" then c.rescue = "carried" end
	if reason=="protected" then c.protected = true end
	if reason=="dead" then c.hp = 0 end
	if reason=="water" then c.deck = false end
	local list = if reason=="left" then {} elseif reason=="swap" then {b} else {c}
	local target = B.choose(p.pos,list,p,{others={},now=4})
	assert(not Fire.step(p,4,target,function() return reason~="wall" end) and not p.burst,reason)
end

-- Луч проверяется до эффектов и урона. Впереди может оказаться другой морпех.
do
	local source = swimmer:sub(swimmer:find("local function rifleFire",1,true),swimmer:find("local function warning",1,true)-1)
	local p, model, obstacle = marine(1), {}, nil
	local v = V.new(16,0,0)
	local rp = {GetVelocityAtPosition=function() return v end}
	local victim = {id={}, pos=V.xAxis*20, hum={}, root={AssemblyLinearVelocity=v}}
	local hits, flashes, sounds = 0,0,0
	local shoot = luau.load(source.."return rifleFire", {environment={
		Fire=Fire, Vector3=V, math={random=function() return .4 end},
		workspace={Raycast=function(_,origin,delta,params)
			local skip = params.FilterDescendantsInstances
			assert(#skip==2 and skip[1]==model and skip[2]==victim.id and origin+delta==victim.pos)
			return obstacle
		end},
		damageWithSource=function(h,amount,why)
			assert(h==victim.hum and amount==Fire.DAMAGE and why~="")
			hits += 1
		end,
		MuzzleFX={burst=function() flashes += 1 end},
		CombatSounds={play=function(name) assert(name=="mgShot") sounds += 1 end},
	}})()
	local function step(t) return shoot(p,t,model,victim,rp,{}) end
	assert(step(3)=="aim" and step(3.81)=="shot" and hits==1)
	victim.root.AssemblyLinearVelocity = v*2
	assert(step(4)=="shot" and hits==1)
	obstacle = {Instance={}}
	assert(not step(4.2) and hits==1 and flashes==2 and sounds==2)
	victim.pos = V.xAxis*4
	local ctx = {now=4.2,frame=C.identity,deck=true,players={},others={},safe=clear}
	assert(B.fight(p,4.2,p.pos,victim,nil,.7,ctx)=="hold")
	ctx.now = 8
	assert(B.fight(p,8,p.pos,victim,nil,.7,ctx)=="warn")
	assert(B.fight(p,8.61,p.pos,victim,nil,.7,ctx)=="hit")
end

-- Настоящий пост катера и два абордажника оспаривают одну цель.
local boat = server("PiratePatrolBoat.server")
local Pirate = {}
local logic = luau.load(server("PatrolLogic"), {environment={Vector3=V,CFrame=C}})()
local now = 3
luau.load(boat:sub(assert(boat:find("function Pirate:cancelAim",1,true)), boat:find("function Pirate:shoot()",1,true)-1),
	{environment={Fire=Fire,Logic=logic,Pirate=Pirate,os={clock=function() return now end}}})()
local post = setmetatable({burstLeft=0, shotClock=0, boat={aimedAt={}}, target={Parent=a.id},
	post={}, play=function() end}, {__index=Pirate})
local first, second = marine(1), marine(2)
post:stepFire(.1)
assert(post.aiming and Fire.step(first,now,a,clear)=="aim")
assert(not Fire.step(second,now,a,clear) and Fire.step(second,now,b,clear)=="aim")
Fire.cancel(second)
post:cancelAim()
assert(Fire.step(second,now,a,clear)=="aim")
post:stepFire(.1)
assert(not post.aiming)
Fire.cancel(first)
Fire.cancel(second)
print("OK — модели, очередь, укрытие, смена цели, часовой и общий лимит с катером")

-- Открытая палуба 36×28. Перебежки между случайными точками и паузы на разворот/прицел.
-- Цели бессмертны. Считаем ожидание для каждой реально выпущенной пули, без шума бросков.
local dt = .1
local function simulate(n, seed, rifles)
	math.randomseed(seed*101+n)
	local crew, players = {}, {}
	local function point() return V.new(math.random(-16,16),0,math.random(-12,12)) end
	local function safe(p) return math.abs(p.X)<=18 and math.abs(p.Z)<=14 end
	for i=1,n do players[i] = {id={}, pos=point(), hp=100, deck=true, wait=0} end
	local count = B.wave((seed-1)%5+1, 1, n)
	for i=1,count do
		local p = marine(i)
		p.pos, p.landed, p.rifle = V.new(16,0,(i-3)*5), (i-1)*1.3, rifles
		p.phase = "jump"
		crew[i] = p
	end
	local melee, bullets, shots, ticks = 0,0,0,0
	local ctx = {others=crew,players=players,deck=true,floor="tile",frame=C.identity,safe=safe,roll=1}
	for tick=1,600 do
		local t = tick*dt
		ctx.now = t
		for _, c in players do
			local prev = c.pos
			if not c.goal and t>=c.wait then
				c.goal, c.pace = point(), math.random(8,16)
			end
			if c.goal then
				local d = c.goal-c.pos
				if d.Magnitude <= c.pace*dt then
					c.pos, c.goal, c.wait = c.goal, nil, t+math.random(2,10)*dt
				else c.pos += d.Unit*c.pace*dt end
			end
			c.speed = (c.pos-prev).Magnitude/dt
		end
		for _, p in crew do
			if t<=p.landed then continue end
			p.phase = "deck"
			ticks += 1
			local target = B.choose(p.pos,players,p,ctx)
			p.target = target and target.id
			local fire, dist = Fire.step(p,t,target,clear)
			if fire=="shot" then
				assert(t-p.landed>=2)
				bullets += Fire.DAMAGE * Fire.chance(dist,target.speed)
				shots += 1
			elseif not fire then
				local action, value = B.fight(p,t,p.pos,target,nil,.7,ctx)
				if action=="hit" and value=="player" then melee += damage end
				if action=="walk" or action=="dodge" then
					local d = value-p.pos
					if d.Magnitude>.01 then p.pos += d.Unit*math.min(B.WALK_SPEED*dt,d.Magnitude) end
				end
			end
		end
	end
	for _, p in crew do Fire.cancel(p) end
	return melee, bullets, shots, ticks*dt/60
end
local balanced = true
for _, n in {1,2,4} do
	local before, after, ranged, shots, minutes = 0,0,0,0,0
	for seed=1,40 do
		before += simulate(n,seed,false)
		local melee, bullets, fired, time = simulate(n,seed,true)
		after += melee+bullets
		ranged += bullets
		shots += fired
		minutes += time
	end
	print(("%d игр. | HP/мин на морпеха %.2f → %.2f (%+.2f%%), из них пули %.2f, выстрелов %d")
		:format(n,before/minutes,after/minutes,100*(after/before-1),ranged/minutes,shots))
	assert(shots>0 and ranged>0)
	balanced = balanced and after>=.9*before and after<=1.1*before
end
assert(balanced, "урон за пределами ±10%")
