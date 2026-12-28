local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local V,C=r.Vector3,r.CFrame
local Guns=require("../src/ReplicatedStorage/GunDefs")
local D=require("../src/ReplicatedStorage/AllyBoatDefs")
local function load(name)
	return luau.load(fs.readFile("src/ServerScriptService/"..name..".lua"),{environment={Vector3=V,CFrame=C}})()
end
local A,Patrol,Combat=load("AllyBoatLogic"),load("PatrolLogic"),load("CombatBoat")
local models=r.deserializeModel(fs.readFile("src/ServerStorage/AllyBoatModels.rbxm"))[1]
assert(#models:GetChildren()==5)
for _,id in D.order do
	local m=models[id]
	assert(m.PrimaryPart.Name=="WaterlineRoot" and m.DriverSeat:IsA("VehicleSeat") and m.GunnerSeat:IsA("Seat"))
	local def=D.byId[id]
	assert(m:GetAttribute("MountCount")==def.mounts and not m:GetAttribute("Muzzle"))
	assert(m:GetAttribute("Length")==def.length and math.abs(m:GetAttribute("Beam")-def.beam)<.001)
	assert(not m.Visual:FindFirstChild("TurretYaw") and not m.Visual:FindFirstChild("TurretPitch"))
	for i=1,def.mounts do
		local marker=m.PrimaryPart[D.slots[i]]
		local frame=marker.CFrame
		local forward=i==1 and 1 or -1
		assert(frame.Position.Z*forward>4 and frame.LookVector.Z*forward>.99)
		assert(frame.UpVector.Y>.99 and marker:IsA("Attachment"))
		-- Метровый запас вокруг ствола до сидений, ветрового стекла и стенок рубки.
		for _,p in {m.DriverSeat,m.GunnerSeat,table.unpack(m.Collision:GetChildren())} do
			if p.Name=="Console" or p.Name=="Cuddy" or p.Name:find("Cabin") or p.Name=="Rear" or p:IsA("Seat") or p:IsA("VehicleSeat") then
				local dist=frame:PointToObjectSpace(p.CFrame.Position).Z-p.Size.Z*.5
				assert(dist>1+3.1*math.sin(math.rad(D.arc-90)),id.." "..p.Name)
			end
		end
	end
	assert(m.Collision.Floor32 and m.Collision.Floor63 and #m.Visual:GetChildren()>100)
	assert(m.Visual:GetAttribute(id.."_Hull_Size").Y>1)
	assert((m.PrimaryPart:FindFirstChild("GunMount2")~=nil)==(id=="Patrol"))
end
assert(D.limit(19)==1 and D.limit(20)==2 and D.limit(200)==2)
local boats,watch=A.read(D,{Chaika=true,Turtle={stars=20,hp=34},Bad=1},{order={"Turtle","Turtle","Bad"}},Guns)
assert(#watch.order==2 and watch.order[1]=="RIB" and not boats.Bad)
assert(boats.RIB.stars==5 and boats.OpenBoat.stars==1 and not next((A.read(D,{},{}))))
assert(boats.RIB.hp==12 and boats.RIB.guns.GunMount=="Cannon")
assert(boats.OpenBoat.guns.GunMount=="Pulemet_lvl_1")
local migrated=A.read(D,{Harpooner=2,Raskat=3,Flagship={hp=0,sunk=9,stars=4}}, {},Guns)
assert(migrated.Cutter.guns.GunMount=="Ballista" and migrated.Launch.guns.GunMount=="Mortar")
assert(migrated.Patrol.guns.GunMount2=="Cannon" and migrated.Patrol.sunk==9)
local clean=A.read(D,{OpenBoat={guns={GunMount2="Mortar",GunMount="Big_Magma_Cannon"}},Chaika=3}, {},Guns)
assert(not next(clean.OpenBoat.guns))
local equipped=A.read(D,{Patrol={stars=3,hp=81,guns={GunMount="Deffender",GunMount2="Mortar"}}},{},Guns)
local rejoin=A.read(D,equipped,{},Guns)
assert(rejoin.Patrol.guns.GunMount=="Deffender" and rejoin.Patrol.guns.GunMount2=="Mortar")
assert(rejoin.Patrol.stars==3 and rejoin.Patrol.hp==81)
assert(not A.request(D,"GunMount2","OpenBoat",true,true))
assert(not A.request(D,"GunMount","Patrol",false,true))
assert(not A.request(D,"GunMount","Patrol",true,false))
assert(A.request(D,"GunMount2","Patrol",true,true))
local item,d=boats.OpenBoat,D.byId.OpenBoat
A.hit(item,70,7)
assert(A.retreat(item,d))
local costs={}
local function pay(rescue) table.insert(costs,rescue) return true end
A.repair(item,d,7,false,false,pay)
assert(item.hp==25 and #costs==0)
A.repair(item,d,7,false,true,pay)
assert(item.hp==59 and not costs[1] and not A.retreat(item,d))
A.hit(item,90,7)
A.hit(item,90,8)
assert(item.hp==0 and item.sunk==7)
boats,watch=A.read(D,boats,watch,Guns)
item=boats.OpenBoat
A.repair(item,d,7,true,true,pay)
A.repair(item,d,8,false,true,pay)
A.repair(item,d,8,true,true,function() return false end)
assert(item.hp==0 and #costs==1)
A.repair(item,d,8,true,false,pay)
A.repair(item,d,8,true,false,pay)
assert(item.hp==d.hull and #costs==2 and costs[2] and not item.sunk)
assert(not A.request(D,"Купить","OpenBoat",false,true))
assert(not A.request(D,"Купить","Invalid",true,true))
assert(not A.request(D,"Вывести",{},true,true))
assert(not A.request(D,"К борту",nil,true,false))
assert(not A.request(D,"Ко мне",123,true,true))
assert(not A.request(D,"Ход",V.new(2,0,0),true,true,true))
assert(not A.request(D,"Огонь",V.new(0/0,0,1),true,true,false,true))
assert(not A.request(D,"Огонь",V.zero,true,true,true,false))
assert(A.request(D,"Огонь",V.zero,false,false,false,true))
assert(A.request(D,"Ход",V.new(-1,0,1),false,false,true))
assert(A.request(D,"Кругом",nil,true,true))
local targets={{pos=V.xAxis*70,hp=100,speed=37},{pos=V.xAxis*50,hp=300,speed=25},{pos=V.xAxis*60,hp=40,speed=29}}
for id,index in {burst=3,rope=1,Patrol=2,lob=2,ball=2} do
	assert(A.target(id,V.zero,V.zero,targets)==targets[index],id)
end
assert(not A.target("OpenBoat",V.zero,V.zero,targets,V.zAxis*100))
assert(A.segment(V.xAxis*30,-V.xAxis*55,V.zero,12))
assert(not A.segment(V.new(22,0,-12),V.new(25,1,65),V.zero,12))

-- Без препятствий нужен полный оборот, а не просто снос вместе с плотом.
local guard=setmetatable({item={hp=95},def=d,id="OpenBoat",side=1,heading=V.zAxis,lastCtr=V.zero,
	halfHull=12,originCF=C.new(63,0,0)}, {__index=Patrol.Boat})
local quadrants={}
local function move(ticks,dusk,enemy)
	for _=1,ticks do
		local at=assert(A.course(guard,.1,V.zero,-V.zAxis,24,{},{},dusk,enemy,"Кругом"))
		guard.originCF=C.new(at)
		quadrants[math.floor(math.atan2(at.X,at.Z)/(math.pi/2))]=true
	end
	return guard.originCF.Position
end
local dayRadius=move(700,false).Magnitude
for i=-2,1 do assert(quadrants[i]) end
assert(move(150,true).Magnitude<dayRadius-8)
guard.turrets={}
local unarmedRadius=move(300,true,{pos=V.xAxis*90}).Magnitude
assert(math.abs(unarmedRadius-50)<3,"без пушки катер должен оставаться на круге")
guard.item.hp=15
local lee=move(350,true,{pos=V.xAxis*90})
assert(lee.X< -35 and math.abs(lee.Z)<3, tostring(lee))
assert(Combat.raidGoal({damage={totalArea=10},parts={{hullArea=1,hp=85},{hullArea=3,hp=85}}})==85)
local traveled=0
for night=1,40 do
	local pair={}
	for i=1,2 do
		local id=D.order[(night+i)%5+1]
		local dir=V.xAxis*(i==1 and 1 or -1)
		local m=models[id]
		local size=math.ceil(V.new(m:GetAttribute("Beam")/2+1,0,m:GetAttribute("Length")/2+2).Magnitude)
		pair[i]=setmetatable({item={hp=D.byId[id].hull},def=D.byId[id],id=id,side=1,
			heading=V.new(0,0,dir.X),lastCtr=V.zero,halfHull=size,originCF=C.new(dir*64)}, {__index=Patrol.Boat})
	end
	local center=V.zero
	local islands={{center=V.new(66,0,-155),radius=15},{center=V.new(-75,0,-385),radius=19}}
	local pier=V.new(53,0,-239)
	for tick=1,1200 do
		local front=C.Angles(0,math.sin(tick*.012+night)*.09,0).LookVector
		center+=front*.8
		for i,b in pair do
			local other=pair[3-i]
			b.blocked=function(a,p) return A.segment(a,p,pier,7+b.halfHull) end
			local p=A.course(b,.1,center,front,24,islands,{other},tick>=480,nil,"Кругом")
			assert(p,("зажало %d %d %d"):format(night,tick,i))
			assert((p-center).Magnitude>=24+b.halfHull-.01 and (p-pier).Magnitude>=7+b.halfHull-.01)
			assert((p-other.originCF.Position).Magnitude>=other.halfHull+b.halfHull-.01)
			for _,isl in islands do assert((p-isl.center).Magnitude>=isl.radius+b.halfHull-.01) end
			traveled+=(p-b.originCF.Position).Magnitude
			b.originCF=C.new(p)
		end
	end
end
assert(traveled>70000)
print("OK: 5 моделей, 40 ночей × 1200 шагов × 2 катера, команды, цели, авария, ремонт, сохранение")
