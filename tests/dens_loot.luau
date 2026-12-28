local house=require("../src/ServerScriptService/HouseLoot")
local loot=require("../src/ServerScriptService/DenLoot")
local defs=require("../src/ServerScriptService/DenDefs")
local layout=require("../src/ServerScriptService/SiteLayout")
local raft=require("./raft_mock")
local rb=require("@lune/roblox")

local seen,previous={},nil
for i=1,100 do
	local name=layout.pick("Остров"..i,1789652045667,previous)
	assert(name~=previous and name==layout.pick("Остров"..i,1789652045667,previous))
	seen[name],previous=true,name
end
for _,name in layout.dens do assert(seen[name]) end

for players=1,2 do
	local sum,budget,money=0,0,0
	for day=1,30 do
		local value,count,coins=0,0,0
		local goal=house.budget("Island_1",day,players)
		for _,name in layout.dens do
			local def=defs[name]
			for i=1,200 do
				local result,total=loot.roll(def,house,day,players,i*982451+(day+players)*137)
				local amount,ammo=0,0
				for j,list in result do
					local kind=def.loot[j].kind
					if kind=="chest" then assert(#list>=2 and #list<=3)
					elseif kind=="safe" then assert(list[1][1]=="Pirate" and list[1][2]>0)
					elseif kind=="captive" then assert(#list==0)
					elseif kind=="ammo" then assert(list[1][1]=="Ammo")
					elseif kind=="rack" or kind=="guns" then assert(#list==1) end
					for _,r in list do
						local id,n=table.unpack(r)
						assert(id~="Revolver" or day>=6)
						assert(id~="Harpoon" or day>=3 and day<6)
						if id=="Pirate" then coins+=n end
						if id=="Ammo" then ammo+=n end
						amount+=(house.values[id] or (id=="Pirate" and 1 or 0))*n
					end
				end
				assert(ammo<=9)
				assert(amount==total and math.abs(amount-goal*1.6)<1)
				value+=amount
				count+=1
			end
		end
		print(players,day,string.format("%.2f %.2f %.2f",goal,value/count,coins/count))
		sum+=value/count
		budget+=goal
		money+=coins/count
	end
	print("Итого",players,budget,sum,money)
	assert(math.abs(sum/budget-1.6)<.005)
end

local db,e=raft.seeded()
local owner=e:join(1)
e.task.step(6)
local island=raft.node("Part","FangsIsle_SCENE")
island.CFrame=rb.CFrame.new(100,0,0)
island.attrs={DenName="Den_Wreck",DenDay=12,DenSeed=817,DenPlayers=2,DenKey=true,SearchedFurniture="1"}
e.islands={island}
e._G.LastDen="Den_Wreck"
local list={{"Banana",1},{"Rope",1},{"Ammo",1}}
local state={}
local first=coroutine.create(function()
	assert(not loot.take(state,list,3,house,island,function(id)
		if id=="Banana" then coroutine.yield() return true end
		return false
	end))
end)
assert(coroutine.resume(first))
assert(not loot.take(state,list,3,house,island,function() error("второй игрок") end))
assert(coroutine.resume(first) and coroutine.status(first)=="dead")
e:manual(owner)
assert(owner.reply)
local other=raft.server(db)
local spawn=other._G.SpawnIsland
other._G.SpawnIsland=function(rec)
	local ok,why,m=spawn(rec)
	for k,v in rec.attrs do m:SetAttribute(k,v) end
	return ok,why,m
end
other:join(1)
other.task.step(7)
local restored=other.islands[1]
for k,v in island.attrs do assert(restored.attrs[k]==v,k) end
assert(other._G.LastDen=="Den_Wreck")
local granted={}
assert(loot.take({},list,3,house,restored,function(id) table.insert(granted,id) return true end))
assert(table.concat(granted,",")=="Rope,Ammo")
loot.take({},list,3,house,restored,function() error("повторная выдача") end)
print("OK два игрока и сохранение")
