-- Минута контакта без потерь, открытая палуба. Попадания заменяем их ожиданием.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, C = r.Vector3, r.CFrame
local function read(name) return fs.readFile("src/ServerScriptService/"..name..".lua") end
local function load(code, extra)
	local env = extra or {}
	env.Vector3, env.CFrame = V, C
	env.script = {Parent={FindFirstChild=function() end}}
	return luau.load(code,{environment=env,injectGlobals=true})()
end
-- Историческая сверка двух версий с высадкой, включая допуск ±10%.
local rules = table.clone(require("../src/ServerScriptService/RaidRules"))
rules.BOARDING = true
local w = read("WaveDirector.server")
local waveFor, step, raidPlan = load(w:sub(w:find("local WAVES =",1,true),w:find("local SPAWN_GAP",1,true)-1)
	.."return waveFor, RAID_DMG_PER_NIGHT, raidPlan",{_G={},RaidRules=rules})
local L, B, Combat = load(read("PatrolLogic")), load(read("BoarderBrain")), load(read("CombatBoat"))
local Fire = load(read("MarineFire"))
local boat, swimmer = read("PiratePatrolBoat.server"), read("SwimmingPirate.server")
local function constant(source,k)
	return assert(tonumber(source:match("local "..k.."%s*=%s*([%d%.]+)")))
end
local period, chip = constant(boat,"RAID_SHOT_EVERY"), constant(boat,"RAID_SHOT_DAMAGE")
local hp, melee = constant(swimmer,"PIRATE_HP"), constant(swimmer,"ATTACK_DAMAGE")
local now, Pirate = 0, {}
load(boat:sub(boat:find("function Pirate:cancelAim",1,true),boat:find("function Pirate:shoot()",1,true)-1),
	{Pirate=Pirate,Fire=Fire,Logic=L,os={clock=function() return now end}})
local clip = load(fs.readFile("src/ReplicatedStorage/PirateCrewClips.lua")).clips.Shoot1
local old = {{0,2,1},{1,1,1.1},{1,3,1.2},{2,4,1.35},{3,5,1.5}}
local function clear() return true end
local function run(n, night, after, seed)
	local wave = waveFor(night+4)
	local count, mult = B.wave(old[night][2],old[night][3],n)
	local levels = after and wave.levels
	if after then
		count,mult = B.wave(wave.pirates,wave.hpMult,n)
		count,mult,wave = raidPlan(wave,count,mult)
	end
	local boats = after and #levels or old[night][1]
	local health, damage, direct = count*hp*mult, 0, 0
	local players, crew, guns, tile = {}, {}, {}, {}
	local dt = .1
	math.randomseed(seed*103+night*5+n)
	for i=1,n do
		players[i] = {id={},hp=100,deck=true,pos=V.zero}
	end
	for i=1,count do
		crew[i]={id=i,pos=V.new(16,0,(i-3)*5),phase="deck",rifle=true,landed=(i-1)*1.3}
	end
	local raid = chip * (1+step*(night-1))
	for i=1,boats do
		local spec = after and Combat.spec(levels[i],{}) or {id="RaiderL0"}
		local rifle = not after and 2 or (spec.level>1 and 1 or 0)
		health += after and spec.hull+(2+rifle)*wave.crewHP or 2*120*old[night][3]
		for j=1,rifle+(after and 1 or 0) do
			local p = setmetatable({turret=j>rifle,boat={spec=spec,aimedAt={}},coop=n>1,
				post={shoot="Shoot1"},clip=clip,clipName="Shoot1",play=clear,
				burstLeft=0,shotClock=0,ready=(i-1)*1.3,raftClock=math.random()*period}, {__index=Pirate})
			function p:shoot() direct+=L.damage*L.chance(self.dist,self.speed) end
			table.insert(guns,p)
		end
	end
	local ctx = {others=crew,players=players,deck=true,floor=tile,frame=C.identity,safe=clear,roll=1}
	for tick=1,600 do
		now=tick*dt
		ctx.now=now
		for i,c in players do
			c.speed = (seed%3)*8
			local a = i*math.pi*2/n+now*c.speed/10+seed
			c.pos = V.new(math.sin(a),0,math.cos(a))*10
		end
		for j,p in guns do
			if now < p.ready then continue end
			local target = players[p.index or ((j-1)%n + 1)]
			local a = j+now*.17
			p.dist = (target.pos-V.new(math.sin(a),0,math.cos(a))*(after and 65 or 43)).Magnitude
			p.speed, p.target = target.speed, {Parent=target.id}
			local fired
			if p.turret then
				local raft = (p.volley or 0)%4==3
				if Combat.trigger(p,Fire,now,raft and tile or target.id,raft,wave) then
					if raft then damage+=raid else direct+=wave.damage*L.chance(p.dist,p.speed) end
					fired = true
				end
			else
				if not p.aiming then
					p.raftClock -= dt
					if p.raftClock<=0 then damage+=raid p.raftClock=period end
				end
				local left = p.burstLeft
				p:stepFire(dt)
				fired = left==1 and p.burstLeft==0
			end
			if fired and p.burstLeft==0 then p.index=(p.index or ((j-1)%n + 1))%n+1 end
		end
		for _,p in crew do
			if now<p.landed then continue end
			local goal = B.choose(p.pos,players,p,ctx)
			p.target = goal and goal.id
			local fire, dist = Fire.step(p,now,goal,clear)
			if fire=="shot" then
				direct+=Fire.DAMAGE*Fire.chance(dist,goal.speed)
			elseif not fire then
				local act, v = B.fight(p,now,p.pos,goal,nil,.7,ctx)
				if act=="hit" then
					if v=="player" then direct+=melee else damage+=2 end
				end
				if act=="walk" or act=="dodge" then
					local d=v-p.pos
					if d.Magnitude>.01 then p.pos+=d.Unit*math.min(B.WALK_SPEED*dt,d.Magnitude) end
				end
			end
		end
	end
	for _,p in crew do Fire.cancel(p) end
	for _,p in guns do Fire.cancel(p) end
	return health,damage+direct,damage
end
local D = require("../src/ReplicatedStorage/RebirthDefs")
local function stormCheck(night, health, dpm, raft)
	for _,level in {1,3,5} do
		local power = D.enemy(level,night)
		local hp, incoming = health*power,dpm*power
		local hits = hp / D.mult("dmg",#D.byId.dmg.cost)
		local deck = raft * power / D.mult("hull",#D.byId.hull.cost)
		local adjusted = deck + (dpm-raft)*power
		assert(D.enemy(level,3)==1 and math.abs(power-(1+level*.15))<1e-6)
		assert(hp>health and incoming>dpm and hits<hp and adjusted<incoming)
		assert((level==1) == (hits<health) and (level==1) == (deck<raft))
		if night==9 then
			print(("Шторм %d, соло, ночь 9. HP %.1f, DPM %.1f, с максимальными бонусами %.1f / %.1f"):format(
				level,hp,incoming,hits,adjusted))
		end
	end
end
local ok = true
for night=1,5 do
	for _,n in {1,2,4} do
		local a,b,x,y,raft = 0,0,0,0,0
		local trials=12
		for seed=1,trials do
			local before,hits=run(n,night,false,seed)
			a,x=before,x+hits/trials
			local after,hits2,onRaft=run(n,night,true,seed)
			raft+=onRaft/trials
			b,y=after,y+hits2/trials
		end
		print(("%d x%d HP %.1f -> %.1f (%+.1f%%), DPM %.1f -> %.1f (%+.1f%%)"):format(
			night+4,n,a,b,(b/a-1)*100,x,y,(y/x-1)*100))
		if n==1 then stormCheck(night+4,b,y,raft) end
		ok=ok and math.abs(b/a-1)<=.1 and math.abs(y/x-1)<=.1
	end
end
assert(ok,"баланс осады вне ±10%")
