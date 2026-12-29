-- Без загрузки моделей. Одна таблица определяет и имена заглушек, и правила сервера.
local E=require("../src/ServerScriptService/DefenseEconomy")
local C,S=E.crew,E.crew.defs
local G=require("../src/ReplicatedStorage/GunDefs")
local F=require("./raft_mock")
local function pick(n,m) return m or n or .5 end
local function lucky(n) return n and 1 or 0 end
local boats={Patrol={hp=290,stars=1,guns={GunMount="Cannon",GunMount2="Cannon"}}}
local s=E.read(nil,boats,{})
local function count(t)
	local n=0
	for _ in t do n+=1 end
	return n
end
assert(#S.order==16 and count(S.byId)==16)
local fake={}
for i,id in S.order do
	local d=S.byId[id]
	assert(d.id==id and d.model=="Crew_"..d.portrait:upper() and not fake[d.model])
	fake[d.model]={Head={},FacePlate={},Torso={}}
	assert(d.stars==(i<=6 and 1 or i<=9 and 2 or i<=12 and 3 or i<=14 and 4 or 5))
end
local paid=0
local function pay(n) paid+=n return true end
for _,id in {"s5_1","s5_2","s4_2","s4_1","unknown"} do assert(not C.hire(s,id,999,pay)) end
for _,id in {"s2_1","s3_2"} do assert(not C.hire(s,id,8,pay)) end
assert(paid==0 and not C.hire(s,"s1_1",1,function() return false end))
local bear=C.hire(s,"s3_2",9,pay)
local grom=C.hire(s,"s2_1",9,pay)
local marco=C.hire(s,"s1_6",1,pay)
assert(s.soldiers[marco].hp==115 and paid==S.hire[1]+S.hire[2]+S.hire[3])
assert(C.reward(s,"water",pick)~=marco)
assert(s.soldiers[C.reward(s,"camp",pick)].id=="s3_3")
assert(s.soldiers[C.reward(s,"big",lucky)].id=="s4_1")
assert(s.soldiers[C.reward(s,"quest",lucky)].id=="s4_1")
assert(not C.reward(s,"robux",lucky) and not C.reward(s,"s5_1",lucky))
local admiral,colonel
for key,q in S.quests do
	for _=1,q.goal-1 do assert(not C.reward(s,key,pick)) end
	local uid=C.reward(s,key,pick)
	assert(s.soldiers[uid].id==q.id and not C.reward(s,key,pick))
	if key=="order_boat" then admiral=uid else colonel=uid end
end
local list={}
C.roster(s,list)
local free={[bear]=true,[grom]=true,[colonel]=true}
assert(C.best(free,list,"Patrol/driver")==bear)
assert(C.best(free,list,"raft/g1",G.byId.Big_Magma_Cannon)==colonel)
assert(C.best(free,list,"Patrol/gunner",G.byId.Cannon)==colonel)
assert(C.best({[bear]=true,[grom]=true},list,"Patrol/gunner",G.byId.Cannon)==grom)
assert(not C.best(free,list,"master"))
local function active(place) return C.active(s,place) end
E.assign(s,"Patrol/gunner",bear)
E.assign(s,"Patrol/driver",bear)
assert(not active("Patrol/gunner") and active("Patrol/driver").bonus=="crate")
E.capacity(s,active)
s.stock.Cannon=5
E.distribute(s,function() return true end)
local _,a=E.at(s,"Patrol/GunMount")
local _,b=E.at(s,"Patrol/GunMount2")
assert(a.ammo==42 and b.ammo==28 and s.stock.Cannon==0)
assert(C.hit(s,"Patrol/driver",155) and not active("Patrol/driver"))
E.capacity(s,active)
assert(a.ammo==28 and s.stock.Cannon==1)
E.assign(s,"Patrol/gunner",admiral)
E.sink(s,"Patrol")
assert(a.broken and s.soldiers[admiral] and s.soldiers[bear].hp==0)
local db,server=F.seeded()
local owner=server:join(1)
server.task.step(6)
server._G.DefenseSave,server._G.OwnedBoats=s,boats
server:manual(owner)
assert(owner.reply and db.values[F.key].Defense.soldiers[bear].hp==0)
local back=F.server(db)
back:join(1)
back.task.step(8)
local saved=back._G.DefenseSave
local loaded=E.read(saved,back._G.OwnedBoats,{})
assert(loaded.crew["Patrol/driver"]==bear and not C.active(loaded,"Patrol/driver"))
assert(C.revive(loaded,bear,.4) and loaded.soldiers[bear].hp==62 and not C.revive(loaded,bear,.4))
assert(C.active(loaded,"Patrol/driver").bonus=="crate")
for key in S.quests do assert(not C.reward(loaded,key,lucky)) end
assert(count(loaded.soldiers)==count(s.soldiers))
saved.soldiers["soldier:999"]=table.clone(saved.soldiers[admiral])
saved.soldiers["soldier:998"]={id="fake",hp=10}
saved.soldiers["soldier:997"]={id="s1_1",hp=0/0}
saved.crew.master=admiral
local clean=E.read(saved,boats,{})
assert(not clean.crew.master and not clean.soldiers["soldier:998"] and clean.soldiers["soldier:997"].hp==100)
assert(count(clean.soldiers)==count(s.soldiers)+1)
local function stat(id,key,night,aura) return S.gun(G.byId[key or "Cannon"],S.byId[id],night,aura) end
assert(stat("s2_2").range==318 and stat("s4_1").range==300 and stat("s4_1",nil,true).range==330)
assert(stat("s1_4").reload<2.5 and stat("s4_2","Big_Magma_Cannon").reload<3.2)
assert(stat("s5_2","Big_Magma_Cannon").crewDamage==1.15 and not stat("s5_2").crewDamage)
assert(stat("s1_4",nil,true,S.byId.s5_1.value).reload<stat("s1_4").reload)
assert(S.aim(S.byId.s3_3,true,true)==1 and S.aim(S.byId.s3_3,true,false)<1)
local mg=stat("s2_3","Pulemet_lvl_1")
local cycle={}
for i=1,3 do assert(G.begin(cycle,mg,cycle.ready or 0,0,0) and cycle.hot==(i==3)) end
assert(not G.byId.Pulemet_lvl_1.longBurst)
print("OK: 16 бойцов, источники, чеки не принимаются, уникальность, роли, ранение, подъём, сохранение, миграция")
