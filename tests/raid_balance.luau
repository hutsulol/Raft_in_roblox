-- Расчёт таблицы docs/night-raids.md. Один и тот же открытый бой в двух режимах.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local rules = table.clone(require("../src/ServerScriptService/RaidRules"))
local B = require("../src/ServerScriptService/BoarderBrain")
local function read(name) return fs.readFile("src/ServerScriptService/"..name..".lua") end
local function load(name)
	return luau.load(read(name), {environment={Vector3=r.Vector3,CFrame=r.CFrame}})()
end
local Combat, Logic, Fire = load("CombatBoat"), load("PatrolLogic"), load("MarineFire")
local w = read("WaveDirector.server")
local waveFor, plan, growth = luau.load(w:sub(assert(w:find("local WAVES =",1,true)),
	assert(w:find("local SPAWN_GAP",1,true))-1).."return waveFor, raidPlan, RAID_DMG_PER_NIGHT",
	{environment={_G={},RaidRules=rules}})()
local boat = read("PiratePatrolBoat.server")
local function number(key) return assert(tonumber(boat:match("local "..key.."%s*=%s*([%d%.]+)"))) end
local chip, period = number("RAID_SHOT_DAMAGE"), number("RAID_SHOT_EVERY")
local bullet = number("HULL_BULLET_DMG")/5
local function fight(day,n,boarding)
	rules.BOARDING = boarding
	local wave = waveFor(day)
	local count, mult = B.wave(wave.pirates or 0,wave.hpMult or 1,n,wave.tutorial)
	local swimmers, _, profile = plan(wave,count,mult,day,n)
	if not boarding then assert(swimmers==0) end
	if profile.warningDistance then
		return 0,(profile.rounds-1)*profile.interval + profile.departDelay
	end
	local damage, time = 0,0
	for i,level in wave.levels or {} do
		local spec = Combat.spec(level,{})
		local hull = spec.hull*(profile.hullScale or 1)
		local b = {hullMax=hull,hullHP=hull}
		local start = (i-1)*1.3
		time = math.max(time,start)
		repeat
			b.hullHP -= bullet
			time += 1/n
		until Logic.Boat.badlyDamaged(b)
		local p, deck, target = {cancelAim=Logic.Pirate.cancelAim}, {}, {}
		for tick=0,math.floor((time-start)*20) do
			local raft = Combat.targetsRaft(p,profile)
			if Combat.trigger(p,Fire,tick/20,raft and deck or target,raft,profile) and raft then
				damage+=.75
			end
		end
		Fire.cancel(p)
		if level>=2 then damage+=(time-start)*.5/period end
	end
	-- На открытой палубе пловцы заняты игроками. После катеров добиваем их острогой.
	return damage*chip*(1+growth*math.max(0,day-5)), time+3*swimmers/n
end
for _,day in {3,5,6,7,8,9} do
	local row = {tostring(day)}
	for _,n in {1,2,4} do
		local oldDamage,oldTime = fight(day,n,true)
		local damage,time = fight(day,n,false)
		assert(time>0 and time<120)
		if day==3 then assert(damage==0 and time<5)
		elseif day==5 then assert(damage>0 and damage<=5 and time>=4 and time<=15)
		else assert(damage>0) end
		table.insert(row, ("%.1f → %.1f / %.1f → %.1f"):format(oldDamage,damage,oldTime,time))
	end
	print("| "..table.concat(row," | ").." |")
end
