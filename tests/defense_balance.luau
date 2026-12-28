-- Две серии: текущая кампания и нагрузка при продолжении последней волны.
local fs,luau=require("@lune/fs"),require("@lune/luau")
local E=require("../src/ServerScriptService/DefenseEconomy")
local D=require("../src/ReplicatedStorage/DefenseDefs")
local Rules=require("../src/ServerScriptService/RaidRules")
local Guns=require("../src/ReplicatedStorage/GunDefs")
local Boats=require("../src/ReplicatedStorage/AllyBoatDefs")
local w=fs.readFile("src/ServerScriptService/WaveDirector.server.lua")
local wave=luau.load(w:sub(assert(w:find("local WAVES =",1,true)),assert(w:find("local SPAWN_GAP",1,true))-1)..
	"return waveFor",{environment={_G={},RaidRules=Rules}})()
local function cost(t)
	local total=0
	for k,n in t do if not table.find(D.parts,k) then total+=n end end
	return total
end

-- Бюджет в единицах готовых материалов. Игрок целенаправленно собирает нужные.
local function run(players,slow,forecast,seed)
	math.randomseed(seed)
	local function roll(p) return math.random()<p end
	local boats={}
	local s=E.read(nil,boats,{})
	local gain=(slow and 13 or 17)*(1+.40*(players-1))
	local materials,ammo,shots,count,days,craft=0,0,0,0,0,0
	local function pay(t)
		if materials<cost(t) then return false end
		for k,v in t do if s.parts[k] and s.parts[k]<v then return false end end
		materials-=cost(t)
		for k,v in t do if s.parts[k] then s.parts[k]-=v end end
		return true
	end
	local function finish(id) boats[id]={guns={},hp=100} return true end
	local function order(kind,id,day)
		if not E.order(s,kind,id,day,boats,pay) then return false end
		assert(E.step(s,300,1,finish))
		if kind=="ammo" then ammo+=cost(D.recipe(kind,id)) end
		return true
	end
	local mounts={}
	for day=1,30 do
		materials+=gain*.46
		local raid=wave(day) or forecast and day>9 and wave(9)
		E.unlock(s,day)
		if day>=3 then
			for i=1,players do
				if roll((slow and .32 or .42)*(i==1 and 1 or .59)) then E.loot(s,day,roll(.5),math.random) end
			end
		end
		if day>=2 and s.level<3 and day>=({2,10,19})[s.level+1] and pay(D.levels[s.level+1]) then s.level+=1 end
		if day>=5 and not boats.OpenBoat then order("boat","OpenBoat",day) end
		if day>=20 and not boats.RIB then order("boat","RIB",day) end
		if raid and raid.boats and not raid.tutorial then
			local armed=0
			for _,boat in {"OpenBoat","RIB"} do
				if not boats[boat] then continue end
				if not mounts[boat] then
					for i=1,s.serial do
						local uid="g"..i
						if not s.items[uid].place and E.move(s,uid,boat.."/GunMount",function() return true end) then
							mounts[boat]=s.items[uid]
							break
						end
					end
				end
				local g=mounts[boat]
				if not g then continue end
				local size=D.guns[g.id].rounds
				if g.ammo<size and s.stock[g.id]==0 then order("ammo",g.id,day) end
				E.load(s,g)
				armed+=1
				local def=Guns.byId[g.id]
				for _=1,math.floor(36/def.reload+.5) do
					if not E.fire(g) then break end
					shots+=1
				end
			end
			if armed>0 then days+=1 end
			if day==5 or roll(slow and .75 or .94) then
				if day==5 or roll(.02) then E.give(s,roll(.5) and "Cannon" or "Pulemet_lvl_1")
				else E.loot(s,day,roll(21/98),math.random) end
			end
			for _=1,raid.boats do
				if roll((slow and .51 or .70)+.05*(players-1)) then
					E.loot(s,day,false,math.random)
					if s.serial>0 and roll(.5) then
						local id=s.items["g"..math.random(s.serial)].id
						s.stock[id]+=1
					end
				end
			end
		end
		-- Чередуем простые и поздние орудия, не тратим детали на неоткрытый рецепт.
		local plan={"Cannon","Ballista","MagmaCannon","Pulemet_lvl_1","Mortar","IceCannon","Pulemet_lvl_2","Big_Magma_Cannon"}
		local id=plan[craft%#plan+1]
		if order("gun",id,day) then craft+=1 end
		if day==15 then count=s.serial end
	end
	return count,s.serial,ammo,days*gain,shots
end
local draft={Cannon=14,Deffender=20,Big_Magma_Cannon=9,Pulemet_lvl_2=7}
local original={}
for id,n in draft do original[id]=D.guns[id].rounds D.guns[id].rounds=n end
D.guns.Cannon.ammo.Stone=4
D.guns.Ballista.cost.Carriage=1
for series=1,3 do
	if series==2 then
		for id,n in original do D.guns[id].rounds=n end
		D.guns.Cannon.ammo.Stone=3
		D.guns.Ballista.cost.Carriage=2
	end
	local forecast=series==3
	print(series==1 and "Черновик" or forecast and "Прогноз" or "Календарь")
	for _,n in {1,2,4} do
		for _,slow in {true,false} do
			local sum={0,0,0,0,0}
			local runs=300
			for seed=1,runs do
				for i,v in {run(n,slow,forecast,seed*7919)} do sum[i]+=v/runs end
			end
			assert(sum[2]>=sum[1] and sum[4]>0 and sum[5]>0)
			print(n,slow and "медленно" or "обычно",("%.2f / %.2f   %.1f%%   %.0f залпов"):format(sum[1],sum[2],100*sum[3]/sum[4],sum[5]))
		end
	end
end
