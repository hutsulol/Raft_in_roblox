-- Прогноз. Дела берёт настоящий директор, бой использует расход, цикл и бонусы сервера.
local E=require("../src/ServerScriptService/DefenseEconomy")
local C,S=E.crew,E.crew.defs
local G=require("../src/ReplicatedStorage/GunDefs")
local Q=require("../src/ServerScriptService/Quests/QuestDirector")
local D=G.defense
local function fight(id,d,day,aura)
	local gun=S.gun(G.byId[id],d,true,aura)
	local state,item={},{id=id,ammo=D.guns[id].rounds*2}
	local t,total,round=0,0,0
	local visible=30+day*7%13
	while t<visible and E.fire(item) do
		assert(G.begin(state,gun,t,0,gun.rest or 0))
		for j=1,gun.count do
			local at=t+gun.charge+(j-1)*gun.interval
			if at>=visible then break end
			assert(G.nextRound(state,gun,at+.00001)==j)
			total+=S.aim(d,true,round==0)*gun.damage*(gun.crewDamage or 1)
			round+=1
		end
		t=math.max(state.ready,t+gun.charge+(gun.count-1)*gun.interval)
	end
	return total/visible
end
local function month(id,d,aura)
	local total=0
	for day=1,30 do total+=fight(id,d,day,aura) end
	return total/30
end
local admiral=S.byId.s5_1
for _,pair in {{"Cannon","Mortar"},{"Pulemet_lvl_1","Pulemet_lvl_2"}} do
	local simple,mid=unpack(pair)
	local best,who=0,nil
	for _,id in S.order do
		local d=S.byId[id]
		local damage=month(simple,d,admiral.value)
		if damage>best then best,who=damage,d.name end
	end
	local base=month(mid,nil)
	local draft=table.clone(admiral)
	draft.accuracy,draft.reload=.84,.8
	print(simple,("черновик %.2f, максимум %.2f (%s), %s %.2f"):format(month(simple,draft,draft.value),best,who,mid,base))
	assert(best<base)
end

local function run(players,slow,seed,days)
	math.randomseed(seed)
	local s=E.read(nil,{}, {})
	local function roll(p) return math.random()<p end
	local last,stuck,coins=nil,false,0
	local base,actual=0,0
	for day=1,30 do
		local factor=1+.4*(players-1)
		coins+=(slow and 13 or 17)*factor
		local loot=roll((slow and .32 or .42)*factor)
		local order=Q.order(day,{boats=true,loot=loot,fisher=day>=8},last,stuck,{})
		if order then
			stuck=not roll(math.min(.96,(slow and .55 or .8)+.05*(players-1)))
			if not stuck then C.reward(s,S.quests[order] and order or "quest",math.random) end
			last=order
		end
		if day>=3 and loot and roll(.35) then C.reward(s,roll(.25) and "big" or "camp",math.random) end
		if day>=5 then
			for i=1,players do
				if roll(S.waterChance) and roll(slow and .51 or .70) then C.reward(s,"water",math.random) end
			end
		end
		if day%5==0 then
			local available={}
			for _,id in S.order do
				local price=S.price(id,day)
				if price and price<=coins then table.insert(available,id) end
			end
			if #available>0 then
				local id=available[math.random(#available)]
				C.hire(s,id,day,function(n) coins-=n return true end)
			end
		end
		local roster,free={},{}
		C.roster(s,roster)
		for uid,r in roster do
			free[uid]=true
			if days[day] then days[day][r.level]+=1 end
		end
		if day<5 then continue end
		local gun=day>=22 and "Big_Magma_Cannon" or day>=12 and "Mortar" or "Cannon"
		local best=C.best(free,roster,"Launch/gunner",G.byId[gun])
		local d=best and S.byId[roster[best].soldier]
		base+=fight(gun,nil,day)
		actual+=fight(gun,d,day,d and d.bonus=="aura" and d.value)
	end
	return actual,base
end
for _,p in {1,2,4} do
	for _,slow in {true,false} do
		local days={}
		for _,i in {5,10,20,30} do days[i]=table.create(5,0) end
		local total,base=0,0
		local n=300
		for i=1,n do
			local a,b=run(p,slow,i*7919,days)
			total+=a base+=b
		end
		local line={}
		for _,i in {5,10,20,30} do
			local values={}
			for _,v in days[i] do table.insert(values,("%.2f"):format(v/n)) end
			table.insert(line,table.concat(values,"/"))
		end
		print(p,slow and "медленно" or "обычно",table.concat(line," | "),("+%.2f%%"):format(100*(total/base-1)))
		assert(total>base)
	end
end
