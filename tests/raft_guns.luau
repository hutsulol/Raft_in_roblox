-- Настоящие таблицы, расчёт серверного темпа и геометрия без Studio.
local fs,luau,R,serde=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox"),require("@lune/serde")
local Guns=require("../src/ReplicatedStorage/GunDefs")
local Upgrade=require("../src/ReplicatedStorage/WeaponUpgradeConfig")
local V,CF=R.Vector3,R.CFrame
local Acts=luau.load(fs.readFile("src/ReplicatedStorage/GunnerActs.lua"),{environment={Vector3=V,CFrame=CF}})()
local function near(a,b) assert(math.abs(a-b)<.002,tostring(a).." ≠ "..tostring(b)) end
local function module(name)
	local rs={FindFirstChild=function() return nil end, WaitForChild=function(_,key) return key end}
	return luau.load(fs.readFile("src/ReplicatedStorage/"..name..".lua"),{environment={
		game={GetService=function() return rs end}, Vector3=V,CFrame=CF,Instance=R.Instance,Enum=R.Enum,Color3=R.Color3,
		require=function(key) return assert(({GunDefs=Guns,WeaponUpgradeConfig=Upgrade,GunnerActs=Acts})[key]) end,
	}})()
end
local Mount=module("GunMount")
local Pool=module("RewardRollPool")
local p={GetAttribute=function(self,k) return self[k] end}
assert(#Guns.order==11 and #Pool.ITEMS==11 and #Pool.build(p,1)==2)
assert(not Upgrade.isUnlocked(p,"StormBeacon") and not Upgrade.isUnlocked(p,"Mortar"))
p.Donate_StormBeacon=true
p.WUnlock_Mortar=1
assert(Upgrade.isUnlocked(p,"StormBeacon") and Upgrade.isUnlocked(p,"Mortar"))
local names={}
for _,id in Guns.order do
	local d=Guns.byId[id]
	assert(not names[id] and d.model==id and d.shell=="Bullet_"..id and Pool.byName(id))
	names[id]=true
	local rig=Mount.make(d,3)
	assert(rig.PrimaryPart.Name=="GunRoot" and rig:GetAttribute("GunId")==id)
	assert(rig.Nest.Join_L.Transparency==1 and rig.Nest.Join_R.Transparency==1)
	Mount.tiers(rig,5,true,false)
	assert(rig.Nest.Join_L.Transparency==0 and rig.Nest.Side_L.Transparency==1 and rig.Nest.Tier_5.Transparency==0)
	assert((rig:FindFirstChildOfClass("Seat")~=nil)==(d.seat==true))
	local shell=Mount.shell(d)
	near((shell.Size-V.new(unpack(d.shellSize))).Magnitude,0)
	local w=Upgrade.ById[id]
	assert(w.statDmg==d.damage or (d.damage==0 and not w.statDmg))
	assert(w.basePrice==d.price and Guns.tier(d,Upgrade.maxLevelsFor(w))==5)
	local state={}
	local pitch=d.rest or 0
	assert(Guns.begin(state,d,10,0,pitch))
	local cycle=state.cycle
	for i=1,d.count do
		local now=10+d.charge+(i-1)*d.interval
		assert(not Guns.nextRound(state,d,now-.00001))
		assert(Guns.nextRound(state,d,now+.00001)==i)
		assert(not Guns.nextRound(state,d,now+.00001))
	end
	assert(not Guns.begin(state,d,10+cycle-.0001,0,pitch))
	assert(Guns.begin(state,d,10+cycle,0,pitch))
	if d.heat then assert(state.hot and state.cycle>cycle) near(state.cycle+cycle,2*d.reload) end
	assert(not Guns.begin({},d,1,d.yaw+.1,pitch) and not Guns.begin({},d,1,0,d.high+1))
	for _,bad in {math.huge,-math.huge,0/0,"0",{},false} do
		assert(not Guns.validAim(d,bad,pitch) and not Guns.validAim(d,0,bad))
	end
	assert(not Guns.inRange(V.zero,V.xAxis*(d.range+1),d.range))
	assert(Guns.inRange(V.zero,V.xAxis*d.range,d.range))
	local root=CF.new(10,4,0)*CF.Angles(0,1.2,0)
	local muzzle,dir,pose=Mount.pose(root,d,0,pitch)
	local low=V.new(0,Mount.drop(d),0)
	near(low.Y,if d.seat then 0 else -.325)
	near((root:PointToObjectSpace(muzzle)-V.new(table.unpack(d.muzzle))-low).Magnitude,0)
	near(dir.Y,math.sin(math.rad(pitch)))
	near((pose.Position-V.new(table.unpack(d.axis))-low).Magnitude,0)
	local data={name=id,attrs={GunId=id,GunLevel=3},cf={root:GetComponents()}}
	local rec=serde.decode("json",serde.encode("json",data))
	local loaded,level=Guns.saved(rec.name,rec.attrs)
	assert(loaded==d and level==3)
	near((CF.new(unpack(rec.cf)).LookVector-root.LookVector).Magnitude,0)
	if d.robux then
		local total=d.damage*d.count*(d.jumps or 1)/d.reload
		for _,epic in {Guns.byId.Big_Magma_Cannon,Guns.byId.Pulemet_lvl_2} do
			assert(total<=(epic.damage*epic.count+(epic.burn or 0)*(epic.ticks or 0))/epic.reload)
		end
	end
end
local aa,level=Guns.saved("Deffender_placed42")
assert(aa==Guns.byId.Deffender and level==0)
assert(not Guns.saved("Deffender_bad") and not Guns.saved("Other",{GunId="Mortar"}))
local _,capped=Guns.saved("Pulemet_lvl_2",{GunLevel=10000})
assert(capped==4)

for _,id in {"Cannon","MagmaCannon","Big_Magma_Cannon","Ballista","Mortar"} do
	local d=Guns.byId[id]
	local pitch=Guns.pitch(d.speed,d.gravity,80,-3,d.rest~=nil)
	assert(Guns.validAim(d,0,pitch))
	local a=math.rad(pitch)
	local t=80/(math.cos(a)*d.speed)
	local function position(f)
		return Guns.arc(V.new(0,3,0),V.new(math.cos(a),math.sin(a),0)*d.speed,V.yAxis*d.gravity,t*f)
	end
	near(position(1).Y,0)
	near(position(1).X,80)
	if id=="Mortar" then assert(position(.5).Y>70) end
	assert(not Guns.pitch(d.speed,d.gravity,10000,0,false))
end
local state={}
Guns.slow(state,Guns.byId.Ballista,1,true)
Guns.slow(state,Guns.byId.IceCannon,1.7,true)
assert(Guns.factor(state,2)==0 and Guns.factor(state,2.4)==.5 and Guns.factor(state,3.3)==.6 and Guns.factor(state,4)==1)
Guns.slow(state,Guns.byId.IceCannon,5,false)
assert(Guns.factor(state,5)==.6)
local burn={left=3,next=1}
local damage=0
for i=0,100 do if Guns.burnTick(burn,i*.05) then damage+=Guns.byId.MagmaCannon.burn end end
assert(damage==36 and burn.left==0)
local function target(key,x) return {key=key,pos=V.xAxis*x} end
local start=target("a",0)
local chain=Guns.chain(start,{start,target("d",50),target("b",19),target("b",20),target("c",36)},3,20)
assert(#chain==3 and chain[2].key=="b" and chain[3].key=="c")
assert(#Guns.chain(start,{target("b",38)},3,36)==1)
near(Guns.seek(V.xAxis,V.yAxis,.3):Dot(V.xAxis),math.cos(.3))
near(Guns.seek(V.xAxis,V.yAxis,2):Dot(V.yAxis),1)
assert(Guns.seek(V.xAxis,V.zero,1)==V.xAxis)
local cells={}
for x=-1,1 do for z=-1,1 do
	local pos=V.new(10*x,0,10*z)
	table.insert(cells,{pos=pos,localPos=pos})
end end
assert(not Mount.snap(cells,CF.identity,V.zero,0))
assert(not Mount.snap(cells,CF.identity,V.new(100,0,0),0))
local edge=V.new(10,0,0)
near(Mount.snap(cells,CF.identity,edge,0).LookVector.X,1)
near(Mount.snap(cells,CF.identity,edge,1).LookVector.Z,-1)
print("OK 11 орудий, темп и перегрев, серверные пределы, геометрия, дуги, эффекты, награды и сохранения")
