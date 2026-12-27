-- ./bin/lune.exe run tests/patrol_boat.luau
-- Стенд без физики. Настоящие посты (без Pt_*), клипы и автомат, вместо мира —
-- круглый остров, координаты целей и проверка отрезка до центра персонажа.
local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, CF = rb.Vector3, rb.CFrame
local function loadModule(path)
	return luau.load(luau.compile(fs.readFile(path)), {
		debugName = path, injectGlobals = true,
		environment = { Vector3 = V, CFrame = CF, script = { Parent = { FindFirstChild = function() end } } },
	})()
end
local L = loadModule("src/ServerScriptService/PatrolLogic.lua")
local clips = loadModule("src/ReplicatedStorage/PirateCrewClips.lua").clips
local dt, duration, trials = 1/20, 75, 4
local function flat(v) return V.new(v.X, 0, v.Z) end
local function radial(a) return V.new(math.sin(a), 0, -math.cos(a)) end
local function noop() end
local function clear(a, b, islands)
	local d = flat(b-a)
	for _, island in islands do
		local rel = flat(island.center-a)
		local along = math.clamp(rel:Dot(d) / math.max(.001, d:Dot(d)), 0, 1)
		if (rel - d*along).Magnitude < island.radius then return false end
	end
	return true
end

local function newBoat(id, n, angle, islands)
	local pos = radial(angle)*300
	local spec = if id == "Patrol" then { speed=12, chase=20, orbit=9 } else { speed=14, chase=21, orbit=11 }
	spec.id, spec.hunts = id, true
	local b = setmetatable({
		spec=spec, phase="APPROACH", age=0, crew={}, players={}, heading=-pos.Unit,
		originCF=CF.lookAt(pos, V.zero), side=angle < 0 and -1 or 1, escortFor=0, orbit=0,
		log=noop, abandoned=noop, retreat=noop, hits={0,0,0}, shots={0,0,0}, dealt=0, rams=0, islands=islands,
	}, { __index=L.Boat })
	function b:center() return self.ctr end
	function b:ram() self.rams += 1 end
	for i=1,n do
		table.insert(b.players, { Parent=true, Position=V.zero, damage=0 })
	end
	for _, src in L.posts[id] do
		local p = setmetatable({ post=L.post(src,3), boat=b }, { __index=L.Pirate })
		function p:play(name)
			if name ~= self.clipName then
				self.clipName, self.clip, self.clipT = name, assert(clips[name], name), 0
			end
		end
		function p:reveal()
			if not self.hpMode then self.hpMode, self.track = true, 1 end
		end
		function p:targets() return b.players end
		function p:targetAlive() return self.target and self.target.Parent end
		function p:hasLOS(origin, player)
			return not player.hidden and clear(origin, player.Position, b.islands)
		end
		function p:shoot()
			local target = self.target
			if self.aimStart then
				assert(b.age-self.aimStart>=.599, "ранний выстрел")
				assert(self.aimPlayer==target, "смена цели после "..(b.age-self.aimStart).." с")
				assert(not self.previous or b.age-self.previous>=1, "нет паузы после очереди")
				self.aimStart = nil
			else
				assert(self.previous and b.age-self.previous>=.39, "сбой темпа стрельбы")
			end
			self.previous = b.age
			local origin = self:worldCF().Position
			assert(self:hasLOS(origin, target), "выстрел через укрытие")
			local d = (origin-target.Position).Magnitude
			local band = d < 60 and 1 or d < 120 and 2 or 3
			b.shots[band] += 1
			b.lastShot = b.age
			b.firstShot = b.firstShot or b.age
			if math.random() < L.chance(d, target.speed) then
				b.hits[band] += 1
				b.dealt += L.damage
				target.damage += L.damage
				if target.damage >= 100 then target.kill = target.kill or b.age-b.firstShot end
			end
		end
		p:startPost(p.post)
		table.insert(b.crew, p)
	end
	return b
end

local function step(b, path, running)
	b.age += dt
	local t = b.age
	local yaw = path == "turn" and t*.14 or 0
	local front = radial(yaw)
	b.ctr = (b.ctr or V.zero) + front*(path=="sail" and 8 or path=="turn" and 6 or 0)*dt
	for i, player in b.players do
		local angle = yaw + (i-1)*2*math.pi/#b.players + (running and t*1.6 or 0)
		player.Position = b.ctr + radial(angle)*10 + V.yAxis*4
		player.speed = running and 16 or 0
	end
	local prev = b.originCF.Position
	local speed = b:course(dt, b.ctr, front, 20, b.islands, prev)
	local pos = b:advance(speed, dt)
	b.originCF = CF.lookAt(pos, pos+b.heading)
	if (pos-b.ctr).Magnitude < 36-.001 then b.overlap = true end
	for _, isl in b.islands do
		if (pos-isl.center).Magnitude < isl.radius+16-.001 then b.beach = true end
	end
	b.still = (pos-prev).Magnitude < dt*.5 and (b.still or 0)+dt or 0
	if b.still >= 5 then b.stuck = true end
	for _, p in b.crew do
		if not p.dead and not p.fall then
			local wasAiming, clock = p.aiming, p.shotClock
			p:decide(dt,t,false)
			-- При потере видимости стрелок может в этом же кадре начать заново по другой цели.
			if p.aiming and (not wasAiming or p.shotClock > clock) then
				p.aimStart, p.aimPlayer = t, p.target
			end
			p.clipT += dt
		end
	end
	if b.lastShot and t-b.lastShot < .5 then b.fire = (b.fire or 0)+dt end
end

-- Для долей урона мишени остаются на месте после 100 HP. Время до 100 считаем
-- отдельно в соло от первого выстрела. Под огнём — объединение окон 0,5 с после пуль.
local function measure(id, n)
	local total, runs, fire, overlap, beach, stuck, rams = 0,0,0,0,0,0,0
	local shots, hits, shares = {0,0,0}, {0,0,0}, table.create(n,0)
	local times, kills = {0,0}, {0,0}
	for _, path in {"still","sail","turn","island"} do
		for mode=1,2 do
			for seed=1,trials do
				math.randomseed(1000*n+seed+mode*20)
				local islands = path=="island" and {{center=V.new(48,0,-94),radius=80}} or {}
				local b = newBoat(id,n,(seed-2.5)*.51,islands)
				for _=1,duration/dt do step(b,path,mode==2) end
				total += b.dealt
				fire += b.fire or 0
				runs += 1
				overlap += b.overlap and 1 or 0
				beach += b.beach and 1 or 0
				stuck += b.stuck and 1 or 0
				rams += b.rams
				for i=1,3 do shots[i] += b.shots[i] hits[i] += b.hits[i] end
				for i,p in b.players do shares[i] += p.damage end
				if b.players[1].kill then
					times[mode] += b.players[1].kill
					kills[mode] += 1
				end
			end
		end
	end
	local function perc(v,den) return ("%.1f"):format(100*v/math.max(1,den)) end
	local rates = {}
	for i=1,3 do rates[i] = perc(hits[i],shots[i]).."("..shots[i]..")" end
	for i,v in shares do
		assert(math.abs(v/total - 1/n)<.08, "перекос урона")
		shares[i] = perc(v,total)
	end
	local ttk = n==1 and (" TTK %.2f(%d)/%.2f(%d)"):format(times[1]/kills[1],kills[1],times[2]/kills[2],kills[2]) or ""
	print(("%s x%d  HP %.2f  fire %.2f  hit %s  share %s  raft/land/stuck %d/%d/%d ram %d%s"):format(
		id,n,total/runs,fire/runs,table.concat(rates,"/"),table.concat(shares,"/"),overlap,beach,stuck,rams,ttk))
	assert(total>0 and fire>0 and overlap+beach+stuck+rams==0)
	if n==1 then assert(times[1]/kills[1] < times[2]/kills[2]) end
	return total/runs
end

local function checkCrew(id)
	math.randomseed(23)
	local b = newBoat(id,2,0,{})
	for _=1,25/dt do step(b,"still",false) end
	assert(b.gunner and b.helm and b.phase=="ESCORT")
	local old = b.gunner
	old.dead = true
	step(b,"still",false)
	assert(b.gunner ~= old and b.gunner.post==old.post and b.gunner.burstLeft==0)
	for _=1,5/dt do step(b,"still",false) end
	assert((b.gunner.localPos-old.post.standV).Magnitude<5)
	for _, p in b.crew do p.dead=true end
	local before = b.dealt
	for _=1,6/dt do step(b,"still",false) end
	assert(b.phase=="DERELICT" and b.currentSpeed==0 and b.dealt==before)

	b = newBoat(id,1,0,{})
	step(b,"still",false)
	b.helm.fall = true
	local speed, heading = b.currentSpeed, b.heading
	for _=1,2/dt do step(b,"still",false) end
	assert(b.driftUntil and b.currentSpeed<speed and heading==b.heading)
	for _=1,2/dt do step(b,"still",false) end
	assert(not b.driftUntil and not b.helm.fall and b.currentSpeed>0)
	b.raid = {}
	b:engage("налёт")
	if id=="Patrol" then b.hullHP, b.hullMax = 120,520
	else b.damage = {flood=.41, lostArea=0, totalArea=200} end
	local dist = b.originCF.Position.Magnitude
	for _=1,15/dt do step(b,"still",false) end
	b:engage("атака при отходе")
	assert(b.retreating and b.phase=="LEAVE" and b.originCF.Position.Magnitude>dist and not b.firstShot)
end

local function checkAim(id)
	local b = newBoat(id,1,0,{})
	local player = b.players[1]
	player.hidden = true
	for _=1,14/dt do step(b,"still",false) end
	assert(not b.firstShot and b.phase=="APPROACH")
	player.hidden = false
	local aiming
	for _=1,12/dt do
		step(b,"still",false)
		for _,p in b.crew do if p.aiming then aiming=p end end
		if aiming then break end
	end
	assert(aiming and not b.firstShot)
	player.hidden = true
	for _=1,1/dt do step(b,"still",false) end
	assert(not aiming.aiming and aiming.burstLeft==0 and not b.firstShot)
	player.hidden = false
	local at = b.age
	for _=1,6/dt do step(b,"still",false) end
	assert(b.firstShot and b.firstShot-at>=.6)
	local last = b.lastShot
	player.hidden = true
	for _=1,4/dt do step(b,"still",false) end
	assert(last==b.lastShot)
	for _,p in b.crew do assert(not p.aiming and p.state~="FIRE") end
	assert(L.chance(40,0)>L.chance(40,16) and L.chance(40,0)>L.chance(150,0))
end

local function checkCourse(id)
	local b = newBoat(id,1,0,{{center=V.new(0,0,-140),radius=80}})
	for _=1,55/dt do step(b,"still",false) end
	assert(b.firstShot and not b.beach and not b.overlap and not b.stuck, "остров прямо по курсу")
	b = newBoat(id,1,0,{})
	for _=1,60/dt do step(b,"still",false) end
	assert(b.escortFor>30 and b.originCF.Position.Magnitude<90, "катер не удержал орбиту")
end

for _, id in {"RaiderL0","Patrol"} do
	checkCrew(id)
	checkAim(id)
	checkCourse(id)
	print("OK", id, "посты, дрейф, отход, прицел, укрытие, обход, орбита")
end

local baseline = {RaiderL0={233.25,245.34,236.16,242.34}, Patrol={199.59,204.75,207.75,217.78}}
for _, id in {"RaiderL0","Patrol"} do
	for n=1,4 do
		local ratio = measure(id,n) / baseline[id][n]
		assert(if n==1 then ratio<=1 else ratio>1 and ratio<1.20, "баланс урона за 75 с")
	end
end
