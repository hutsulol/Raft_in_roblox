-- 36 секунд открытого огня по корпусам. Реальное наведение и укрытия проверяются в Studio.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local Rules=require("../src/ServerScriptService/RaidRules")
local A=require("../src/ServerScriptService/AllyBoatLogic")
local D=require("../src/ReplicatedStorage/AllyBoatDefs")
local U=require("../src/ReplicatedStorage/WeaponUpgradeConfig")
local function read(name) return fs.readFile("src/ServerScriptService/"..name..".lua") end
local Combat=luau.load(read("CombatBoat"),{environment={CFrame=r.CFrame,Vector3=r.Vector3}})()
local w=read("WaveDirector.server")
local waveFor,plan=luau.load(w:sub(assert(w:find("local WAVES =",1,true)),
	assert(w:find("local SPAWN_GAP",1,true))-1).."return waveFor,raidPlan",
	{environment={_G={},RaidRules=Rules}})()
assert(not Rules.BOARDING)
local function simulate(day,need,stars,id)
	local watch={}
	local shots={}
	local count=D.limit(day)
	for slot=1,count do
		local d=D.byId[D.order[(id+slot-2)%5+1]]
		local n=d==D.byId.Flagship and 2 or 1
		for i=1,n do
			table.insert(shots,{next=(i-1)*d.reload,interval=d.reload,n=n})
		end
	end
	local full
	for tick=0,1200 do
		for _,t in shots do
			if tick/10+1e-6>=t.next then
				local damage=A.damage(watch,day,need,stars,U.DMG_PER_STAR,t.interval,count)
				watch.spent+=damage
				t.next+=t.interval*t.n
			end
		end
		if tick==359 then full=watch.spent end
		assert(watch.spent<=need*.35+1e-6)
	end
	assert(math.abs(watch.spent/need-math.min(.35,.25*(1+.15*(stars-1))))<1e-5)
	assert(A.damage(watch,day,need,stars,U.DMG_PER_STAR,1,count)<.00001)
	return full/need
end
print("День | цель по корпусам 1/2/4 игрока | за 36 с, 1★ / 5★ | потолок за ночь")
for day=5,30 do
	local wave=waveFor(day)
	local forecast=not wave
	wave=wave or waveFor(9)
	local totals,shares={},{0,0}
	for _,n in {1,2,4} do
		local _,_,profile=plan(wave,0,1,day,n)
		local need=0
		for _,level in wave.levels do need+=Combat.raidGoal({hullMax=Combat.spec(level,{}).hull*profile.hullScale}) end
		table.insert(totals,("%.1f"):format(need))
		for id=1,5 do
			for stars=1,5 do
				local share=simulate(day,need,stars,id)
				assert(share>=.249 and share<=.35001)
				if stars==1 then assert(share<=.25001) shares[1]+=share/15 end
				if stars==5 then shares[2]+=share/15 end
			end
		end
	end
	print(("%2d%s | %-23s | %4.1f%% / %4.1f%% | 35%%"):format(day,forecast and "*" or " ",table.concat(totals," / "),shares[1]*100,shares[2]*100))
end
print("* Прогноз по составу дня 9. В WaveDirector после 9-го дня обычных налётов нет.")
