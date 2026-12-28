-- 36 секунд открытого огня по корпусам. Реальное наведение и укрытия проверяются в Studio.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local Rules=require("../src/ServerScriptService/RaidRules")
local A=require("../src/ServerScriptService/AllyBoatLogic")
local D=require("../src/ReplicatedStorage/AllyBoatDefs")
local Guns=require("../src/ReplicatedStorage/GunDefs")
local U=require("../src/ReplicatedStorage/WeaponUpgradeConfig")
local function read(name) return fs.readFile("src/ServerScriptService/"..name..".lua") end
local Combat=luau.load(read("CombatBoat"),{environment={CFrame=r.CFrame,Vector3=r.Vector3}})()
local w=read("WaveDirector.server")
local waveFor,plan=luau.load(w:sub(assert(w:find("local WAVES =",1,true)),
	assert(w:find("local SPAWN_GAP",1,true))-1).."return waveFor,raidPlan",
	{environment={_G={},RaidRules=Rules}})()
assert(not Rules.BOARDING)
local function simulate(day,need,stars,id,gun)
	local watch={spent=0}
	local shots={}
	for slot=1,D.limit(day) do
		local d=D.byId[D.order[(id+slot-2)%5+1]]
		for _=1,d.mounts do table.insert(shots,{}) end
	end
	local full,first
	for tick=0,1200 do
		local now=tick/10
		for _,t in shots do
			if not gun then continue end
			if not t.started or t.index>=gun.count then
				Guns.begin(t,gun,now,0,gun.rest or 0)
			end
			if Guns.nextRound(t,gun,now) then
				local damage=A.damage(watch,day,need,stars,U.DMG_PER_STAR,gun.damage)
				watch.spent+=damage
			end
		end
		if tick==359 then full=watch.spent end
		assert(watch.spent<=need*.35+1e-6)
		if not first and watch.spent+1e-6>=A.cap(need,stars,U.DMG_PER_STAR) then first=now end
		if full and first then break end
	end
	if not gun then assert(watch.spent==0) return 0 end
	assert(math.abs(watch.spent/need-math.min(.35,.25*(1+.15*(stars-1))))<1e-5)
	assert(A.damage(watch,day,need,stars,U.DMG_PER_STAR,gun.damage)<.00001)
	return full/need,first
end
local allowed={}
for _,gun in Guns.byId do
	if D.fits(gun) and gun.damage>0 then table.insert(allowed,gun) end
end
assert(#allowed==9)
assert(A.damage({},3,10000,1,.15,40)==40 and A.damage({},3,10000,5,.15,40)==64)
print("День | цель по корпусам 1/2/4 игрока | за 36 с, 1★ / 5★ | до лимита 1★, с | без оружия")
for day=5,30 do
	local wave=waveFor(day)
	local forecast=not wave
	wave=wave or waveFor(9)
	local totals,shares={},{0,0}
	local best,worst=math.huge,0
	for _,n in {1,2,4} do
		local _,_,profile=plan(wave,0,1,day,n)
		local need=0
		for _,level in wave.levels do need+=Combat.raidGoal({hullMax=Combat.spec(level,{}).hull*profile.hullScale}) end
		table.insert(totals,("%.1f"):format(need))
		for id=1,5 do
			assert(simulate(day,need,1,id,nil)==0)
			for _,gun in allowed do
				for stars=1,5 do
					local share,time=simulate(day,need,stars,id,gun)
					assert(share>=.249 and share<=.35001)
					if stars==1 then
						assert(share<=.25001)
						shares[1]+=share/(15*#allowed)
						best,worst=math.min(best,time),math.max(worst,time)
					end
					if stars==5 then shares[2]+=share/(15*#allowed) end
				end
			end
		end
	end
	print(("%2d%s | %-23s | %4.1f%% / %4.1f%% | %4.1f–%4.1f | 0%%"):format(day,forecast and "*" or " ",table.concat(totals," / "),shares[1]*100,shares[2]*100,best,worst))
end
print("ПВО перехватывает снаряды, урон по корпусам 0%. Для 9 пушек приняты попадания без промахов.")
print("* Прогноз по составу дня 9. В WaveDirector после 9-го дня обычных налётов нет.")
