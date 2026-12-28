-- Контрольные метки, не размеры из GLB. Проверяем всю цепочку вплоть до брусков R6.
local pose = require("../tools/arms/Pose")
local defs = require("../src/ReplicatedStorage/ArmDefs")
local rb = require("@lune/roblox")
local V, C = rb.Vector3.new, rb.CFrame.new
-- Смещённый корень импорта, отдельный pivot и центр магазина.
do
	local read = require("../src/ReplicatedStorage/ArmModel").read
	local base = C(12,4,3)*rb.CFrame.Angles(0,.7,0)
	local weapon = {GetPivot=function() return base end}
	function weapon:FindFirstChild(name) return self[name] end
	local function part(name,at,pivot)
		return {Name=name,Parent=weapon,Size=V(.2,.3,.4),CFrame=base*C(at),Transparency=0,
			GetPivot=function() return base*C(pivot or at) end, IsA=function(_,kind) return kind=="BasePart" end}
	end
	for _,name in {"Palm","Muzzle","Eject","Grip2"} do
		weapon[name]={WorldPosition=base*V(0,0,-1),IsA=function(_,kind) return kind=="Attachment" end}
	end
	function weapon:GetDescendants()
		return {part("Body",V(0,0,0)),part("Magazine",V(0,-.4,0),V(0,-.1,0)),part("Bolt",V(0,.1,.2))}
	end
	local ak = read(weapon,defs.byId.AK)
	assert(#ak.boxes==1 and #ak.meshes==3 and math.abs(ak.Muzzle.Z+1)<.001)
	assert(math.abs(ak.Magazine.Y+.1)<.001 and math.abs(ak.magGrip.Y+.4)<.001)
	assert(not read(weapon,defs.byId.PKM))
	weapon.Palm=nil
	assert(not read(weapon,defs.byId.AK))
end
local m = {Palm=V(.07,-.15,.12),Grip2=V(0,0,-.75),Muzzle=V(0,.15,-1.45),Eject=V(.1,.14,-.27),
	Slide=V(0,.12,-.1),Bolt=V(.1,.16,-.1),Hammer=V(0,.18,.2),Cylinder=V(0,.12,-.24),
	Magazine=V(0,-.1,-.38),magGrip=V(0,-.42,-.38),Pump=V(0,0,-.68),Shell=V(0,0,-.26),
	Cover=V(0,.24,-.4),Rocket=V(0,.15,-1.7),boxes={{cf=C(0,.1,-.44),half=V(.13,.16,.96)}}}
local function near(a,b) return (a-b).Magnitude<.0001 end
for _, id in defs.order do
	local d,q = defs.byId[id],defs.byId[id].timings
	local function sample(t,fire,ammo,speed,inspect,dir)
		local f = pose(d,m,{clock=t or 0,speed=speed or 0,phase=.38,aim=dir and 1 or 0,dir=dir,
			reload=t,count=d.size,ammo=ammo or 0,fire=fire,inspect=inspect})
		local parts = f.parts
		for _,side in {"Right","Left"} do
			local goal = side=="Right" and f.right or f.left
			local at = f.pose[side:lower().."Contact"] or V(0,-1,0)
			assert(math.abs(at.X)<=.5 and math.abs(at.Z)<=.5 and at.Y>=-1 and at.Y<=-.9,id)
			assert(near(parts[side.." Arm"]*at,goal),id)
		end
		assert((f.gun*m.Muzzle).Z < parts.Head.Z-.5,id)
		for _, limb in parts do assert(limb.Position.Magnitude < 8,id) end
		return f
	end
	local idle = sample()
	assert(near(idle.right,idle.gun*m.Palm) and near(idle.left,idle.gun*m.Grip2))
	for _,speed in {0,5,16} do
		for i=-5,5 do sample(nil,nil,1,speed,nil,V(i*.13,i*.12,-1).Unit) end
		sample(nil,nil,1,speed,.75)
	end
	local shot = sample(nil,.03,1)
	if d.slide or d.bolt then
		local key = d.slide and "Slide" or "Bolt"
		assert((shot.groups[key].Position-shot.gun.Position).Magnitude>.1)
		if d.slide then assert((idle.groups.Slide.Position-idle.gun.Position).Magnitude>.1) end
	end
	local prev, worst, at = nil,0,0
	for i=0,math.ceil(d.reload*60) do
		local f = sample(i/60)
		if prev then
			local step = math.max((f.left-prev.left).Magnitude,(f.right-prev.right).Magnitude)
			if step>worst then worst,at=step,i/60 end
		end
		prev=f
	end
	print(id,math.round(worst*1000)/1000,math.round(at*1000)/1000)
	assert(worst < .2, "скачок руки при перезарядке "..id)
	if q.drop then
		assert(sample((q.drop+.01)*d.reload).hide.Magazine)
		local load = sample((q.belt+.04)*d.reload)
		assert(not load.hide.Magazine and near(load.left,load.groups.Magazine*m.magGrip))
		local seated = sample((q.seat+.06)*d.reload)
		assert(near(seated.groups.Magazine.Position,seated.gun.Position))
		if id=="AK" then
			local pull = sample(q.charge*d.reload)
			assert(near(pull.right,pull.groups.Bolt*m.Bolt+pull.gun.RightVector*.12))
		end
	elseif id=="Rem" then
		local f = sample(q.enter+.35)
		assert(near(f.left,f.groups.Shell*m.Shell))
	elseif id=="Piton" then
		local f = sample(.55*d.reload)
		assert(f.loader and (f.gun:PointToObjectSpace(f.groups.Cylinder*m.Cylinder)).X<-.3)
	elseif id=="RPG" then
		local f = sample(q.clear*d.reload)
		assert(idle.hide.Rocket and near(f.left,f.groups.Rocket*m.Rocket))
	end
end
print("OK R6: позы, метки хвата, механизмы, габариты")
