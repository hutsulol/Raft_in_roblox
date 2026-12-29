local fs,r,luau=require("@lune/fs"),require("@lune/roblox"),require("@lune/luau")
local D=require("../src/ReplicatedStorage/DefenseDefs")
local Guns=require("../src/ReplicatedStorage/GunDefs")
local Boats=require("../src/ReplicatedStorage/AllyBoatDefs")
local E=require("../src/ServerScriptService/DefenseEconomy")
local A=require("../src/ServerScriptService/AllyBoatLogic")
local F=require("./raft_mock")
local function yes() return true end
local function no() return false end

local boats=A.read(Boats,{Chaika=true,Patrol={guns={GunMount="Mortar",GunMount2="Mortar"}}},{},Guns)
local raft={{id="Cannon",level=3}}
local s=E.read(nil,boats,raft)
assert(s.serial==4 and raft[1].uid and s.items[raft[1].uid].level==3)
local uid=raft[1].uid
local function count(t)
	local n=0
	for _ in t do n+=1 end
	return n
end
local copies={{id="Cannon",uid=uid},{id="Cannon",uid=uid},{id="Cannon"}}
local restored=E.read(s,boats,copies)
assert(count(restored.items)==4 and copies[1].uid==uid and not copies[2].uid and not copies[3].uid)
local place="Patrol/GunMount2"
assert(not E.move(s,uid,place,no) and not E.move(s,uid,"Patrol/invalid",yes))
assert(not E.move(s,uid,"OpenBoat/GunMount2",yes))
assert(not E.move(s,uid,"raft/g999",yes))
local old=E.at(s,place)
E.assign(s,"raft/"..uid,"one")
assert(E.move(s,uid,place,yes) and not s.items[old].place and not next(s.crew))
assert(not E.move(s,uid,place,yes))
assert(not E.move(s,uid,nil,no))
assert(not E.move(s,uid,"OpenBoat/GunMount",function(key) return key~=place end))
E.assign(s,"master","one")
E.assign(s,"Patrol/driver","one")
E.assign(s,"Patrol/driver","two")
assert(count(s.crew)==1 and s.crew["Patrol/driver"]=="two")
s.stock.Cannon=5
local g=s.items[uid]
E.load(s,g)
E.load(s,g)
assert(g.ammo==28 and s.stock.Cannon==3)
for _=1,28 do assert(E.fire(g)) end
assert(not E.fire(g))
E.load(s,g)
assert(g.ammo==28 and s.stock.Cannon==1)
E.sink(s,"Patrol")
assert(not E.fire(g) and not E.move(s,uid,nil,yes) and g.ammo==0 and g.broken)
s.level=3
local paid=0
local function pay() paid+=1 return true end
assert(not E.order(s,"gun","StormBeacon",999,boats,pay))
assert(not E.order(s,"gun","Mortar",999,boats,pay))
assert(E.loot(s,12,true,math.random)=="Deffender")
E.unlock(s,30)
assert(not E.order(s,"ammo","bogus",30,boats,pay))
assert(not E.order(s,"boat","Launch",8,boats,pay))
assert(not E.order(s,"boat","Launch",30,boats,no))
assert(E.order(s,"boat","Launch",30,boats,pay))
assert(not E.order(s,"boat","Launch",30,boats,pay))
assert(E.order(s,"ammo","IceCannon",30,boats,pay))
assert(E.order(s,"gun","Mortar",30,boats,pay))
assert(not E.order(s,"gun","Mortar",30,boats,pay) and paid==3)
assert(not E.step(s,999,nil,yes) and s.queue[1].left==180)
E.step(s,60,2,yes)
s.lastRoll=9
local db,server=F.seeded()
local owner=server:join(1)
server.task.step(6)
server._G.DefenseSave=s
server._G.OwnedBoats=boats
server:manual(owner)
assert(owner.reply and db.values[F.key].Defense.items[uid].broken,table.concat(server.warnings))
s.queue[1].left=0
local second=F.server(db)
second:join(1)
second.task.step(8)
local saved=second._G.DefenseSave
assert(saved and saved.lastRoll==9 and saved.queue[1].left==108,table.concat(second.warnings))
local loaded=E.read(saved,second._G.OwnedBoats,{})
assert(count(loaded.items)==4 and E.at(loaded,place)==uid and loaded.items[uid].broken)
assert(loaded.stock.Cannon==1 and loaded.crew["Patrol/driver"]=="two")
assert(not E.step(loaded,200,1,no))
local made=0
local function finish(id) assert(id=="Launch") made+=1 return true end
for _=1,6 do E.step(loaded,999,1,finish) end
assert(made==1 and loaded.stock.IceCannon==5 and count(loaded.items)==5)
local corrupt=E.read({version=1,items={g1={id="Cannon",place=place},g2={id="Mortar",place=place},
	g3={id="fake"},g4={id="Cannon",ammo=0/0}},queue={{kind="gun",id="fake"}}},boats,{})
assert(count(corrupt.items)==3 and corrupt.items.g4.ammo==0 and #corrupt.queue==0)
assert((corrupt.items.g1.place==nil)~=(corrupt.items.g2.place==nil))
local ball={id="Ballista",ammo=14}
local n=0
while E.fire(ball) do n+=1 assert(n<29) end
assert(n==27)
local models=r.deserializeModel(fs.readFile("src/ServerStorage/DefenseBoatModels.rbxm"))[1]
local cases=0
for boat,b in Boats.byId do
	for i=1,b.mounts do
		assert(models[boat].Visual:FindFirstChild("Pedestal"..i))
		for _,id in D.order do
			cases+=1
			assert(D.pedestal(id)==(id:find("Pulemet")~=nil))
			local allowed=D.fits(id,boat,Boats.slots[i])
			assert((allowed==true)==(id~="Big_Magma_Cannon" or i==1 and (boat=="Patrol" or boat=="Launch" or boat=="Cutter")))
			for angle=-75,75 do
				local a=math.rad(angle)
				assert(A.clearShot(false,angle,1,3.03,-math.sin(a)*100,0,-math.cos(a)*100,0,1))
			end
		end
	end
end
assert(cases==66 and not A.clearShot(true,0,2,3,0,0,-100,0,1))
assert(A.clearShot(true,-50,2,3,100,0,-85,0,1))
assert(not A.clearShot(false,0,2,3,0,-30,-100,0,1))
local env={game={GetService=function() return {WaitForChild=function() return "config" end} end},
	require=function() return require("../src/ReplicatedStorage/WeaponUpgradeConfig") end}
D.enabled=true
local pool=luau.load(fs.readFile("src/ReplicatedStorage/RewardRollPool.lua"),{environment=env})()
for night=1,30 do
	local prizes=pool.build(nil,night)
	local hits={}
	for i=1,100 do
		local item=pool.pick(prizes,{NextNumber=function() return (i-.5)/100 end})
		hits[item.name]=(hits[item.name] or 0)+1
	end
	assert(#prizes==(night<=5 and 2 or 4))
	for _,item in prizes do assert(hits[item.name]==item.chance) end
end
print("OK: 66 сочетаний, перенос, затопление, старые данные, реальный снимок и повторный вход, мастерская, шансы")
