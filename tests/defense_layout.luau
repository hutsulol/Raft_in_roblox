-- Этот же набор прямоугольников отображает клиент и читает локальный рендер.
local fs,serde,process=require("@lune/fs"),require("@lune/serde"),require("@lune/process")
local UI=require("../src/ReplicatedStorage/DefenseLayout")
local E=require("../src/ServerScriptService/DefenseEconomy")
local D=require("../src/ReplicatedStorage/DefenseDefs")
D.enabled,D.RAFT_AMMO=true,true
assert(D.side(99,0,{x1=-10,x2=850,z1=-200,z2=10})==3)
local function fixture(count)
	local boats={Patrol={hp=290,stars=3,guns={GunMount="MagmaCannon",GunMount2="Pulemet_lvl_1"}},
		OpenBoat={hp=30,stars=1,guns={GunMount="Cannon"}}}
	local s=E.read(nil,boats,{})
	local state={data=s,coords={},boats=boats,out={Patrol=true,OpenBoat=true},bounds={x1=-300,x2=300,z1=-100,z2=100},
		day=23,owner=true,roster={},inv={Iron_Ingot=7,Stone=32,Plank=16,Rope=12}}
	local function crew(k,name)
		s.crew[k]=k
		state.roster[k]={level=3,name=name or "Константин"}
	end
	for id in boats do
		crew(id.."/driver","Лео")
		crew(id.."/gunner","Вольт")
	end
	for _,g in s.items do g.ammo=g.id=="Cannon" and 15 or 4 end
	local ids={"Cannon","IceCannon","Ballista","Deffender","StormBeacon"}
	local positions={{-20,-100},{30,-100},{30,100},{70,100},{-300,0}}
	for i=1,count do
		local id=ids[(i-1)%5+1]
		local uid=E.give(s,id)
		local point=positions[i] or ({{0,-100},{300,0},{0,100},{-300,0}})[i%4+1]
		state.coords[uid]={x=point[1],z=point[2]}
		local g=s.items[uid]
		g.place,g.ammo="raft/"..uid,math.floor(D.guns[id].rounds*1.35)
		if i~=3 and (i<=5 or i%7~=0) then crew(g.place) end
		if i==3 or i==1 then state.primary=uid end
	end
	s.level=3
	E.unlock(s,30)
	E.give(s,"Mortar")
	E.give(s,"Pulemet_lvl_2")
	return state
end

local function overlap(a,b)
	return a.x+a.w>b.x and b.x+b.w>a.x and a.y+a.h>b.y and b.y+b.h>a.y
end
local screens=0
local function check(root,w,h,inset)
	local scale=UI.scale(w-inset*2,h-8)
	assert(root.w*scale<=w-inset*2+.01 and root.h*scale<=h-8+.01)
	local function visit(n)
		local seen={}
		for _,c in n.children do
			assert(c.x>=0 and c.y>=0 and c.x+c.w<=n.w+.01 and c.y+c.h<=(n.canvas or n.h)+.01,
				serde.encode("json",{c.x,c.y,c.w,c.h,n.w,n.h,c.text or c.style or c.art}))
			if c.text then assert(c.size*scale>=11,c.text) end
			if c.action then assert(c.w*scale>=44 and c.h*scale>=44,c.action[1]) end
			if c.text or c.action then
				for _,other in seen do assert(not overlap(other,c),(c.text or c.action[1]).." / "..(other.text or other.action[1])) end
				table.insert(seen,c)
			end
			visit(c)
		end
	end
	visit(root)
	screens+=1
end
local pictures={}
for _,count in {0,1,5,14,60} do
	local state=fixture(count)
	local a=UI.index(state)
	assert(a.count==count)
	local total=0
	for _,group in a.sides do
		local ok=false
		for _,uid in group do
			total+=1
			if not a.issue[uid] then ok=true else assert(not ok) end
		end
	end
	assert(total==count)
	local function test(tab,sel,page,arg,kind,id,pic)
		local u={tab=tab,sel=sel,view=page,arg=arg,kind=kind or "gun",id=id or "Cannon"}
		local root=UI.build(state,u)
		for _,device in {{812,375,40},{844,390,47},{1440,900,0}} do check(root,unpack(device)) end
		if pic and count==5 then pictures[pic]=root end
		return root
	end
	test(1,state.primary,nil,nil,nil,nil,"post")
	test(1,"Patrol",nil,nil,nil,nil,"boat")
	test(1,"Patrol","orders",nil,nil,nil,"orders")
	test(1,"Patrol","hire",nil,nil,nil,"hire")
	test(1,"Patrol","guns","Patrol/GunMount2",nil,nil,"picker")
	test(1,"Patrol","crew","Patrol/driver")
	test(1,"Patrol","fleet")
	test(1,"empty","ammo")
	test(1,"empty","store")
	for i=1,4 do
		local root=test(1,"Patrol","side",i)
		assert(#root.children[7].children[3].children==#a.sides[i])
	end
	test(2,"Patrol",nil,nil,"ammo","Pulemet_lvl_1","ammo")
	test(2,"Patrol",nil,nil,"boat","Patrol")
	for _,id in D.order do
		if D.guns[id].day then test(2,"Patrol",nil,nil,"gun",id) end
	end
	local s=state.data
	local soldiers={}
	for i,id in E.crew.defs.order do
		local uid="soldier:"..i
		local d=E.crew.defs.byId[id]
		s.soldiers[uid]={id=id,hp=d.health}
		soldiers[i]=uid
	end
	E.crew.roster(s,state.roster)
	E.assign(s,"Patrol/driver",soldiers[10])
	E.assign(s,"Patrol/gunner",soldiers[15])
	test(1,"Patrol",nil,nil,nil,nil,"stars")
	if count>0 then
		local place=s.items[state.primary].place
		E.assign(s,place,soldiers[16])
		test(1,state.primary,nil,nil,nil,nil,"stars-post")
	end
	local list=test(1,"OpenBoat","crew","OpenBoat/gunner",nil,nil,"stars-list")
	local rank=6
	for _,n in list.children[7].children[3].children do
		local person=n.action and state.roster[n.action[3]]
		if person and person.soldier then
			assert(person.level<=rank)
			rank=person.level
		end
	end
	assert(rank==1)
	for i,uid in soldiers do
		E.assign(s,"Patrol/driver",uid)
		test(1,"Patrol")
	end
	s.soldiers[soldiers[16]].hp=0
	E.assign(s,"Patrol/gunner",soldiers[16])
	E.crew.roster(s,state.roster)
	test(1,"Patrol",nil,nil,nil,nil,"stars-down")
	assert(UI.index(state).issue.Patrol=="без сознания")
	test(1,"Patrol","crew","master")
	if count==60 then
		local root=test(1,state.primary)
		pictures.crowd=root
		local n=0
		for _,node in root.children[6].children do
			if node.action and node.action[1]=="side" then n+=1 end
		end
		assert(n==4)
	end
end
if process.args[1]=="export" then fs.writeFile("out/layout.json",serde.encode("json",pictures)) end
print("OK",screens,"раскладок, 0/1/5/14/60, границы, приоритет, списки, размеры, пересечения")
