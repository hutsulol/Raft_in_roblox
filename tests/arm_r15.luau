-- Прямой ход от записанных Transform до точек ладоней на пяти скелетах.
local rig15 = require("../tools/arms/Rig15")
local r6 = require("../tools/arms/Pose")
local defs = require("../src/ReplicatedStorage/ArmDefs")
local fs,serde,rb = require("@lune/fs"),require("@lune/serde"),require("@lune/roblox")
local models = serde.decode("json",fs.readFile("tests/data/arms/arms-input.json"))
local C,V = rb.CFrame,rb.Vector3
local count,maxError,maxBend,maxGrip=0,0,0,0
for size in rig15.sizes do
	local r,grips = rig15.rig(size)
	local function check(f,label)
		local function fk(parent,name)
			local j=r.j[name]
			return parent*j[1]*f.turn[name]*j[2]:Inverse()
		end
		local chest=fk(fk(C.identity,"Root"),"Waist")
		for n in f.turn do assert(not n:find("Hip") and not n:find("Knee") and not n:find("Ankle")) end
		for _,n in {"Right","Left"} do
			local arm=fk(chest,n.."Shoulder")
			local fore=fk(arm,n.."Elbow")
			local hand=fk(fore,n.."Wrist")
			local point=hand*grips[n]
			local target=n=="Right" and f.right or f.left
			local err=(point-target*r.k).Magnitude
			local _,angle=f.turn[n.."Wrist"]:ToAxisAngle()
			assert(err<.12 and math.deg(angle)<60,size.." "..label.." "..n.." "..err)
			maxError,maxBend=math.max(maxError,err),math.max(maxBend,math.deg(angle))
			assert(f.turn[n.."Elbow"].Position.Magnitude<.001 and f.turn[n.."Shoulder"].Position.Magnitude<.001)
			count+=1
		end
	end
	for _,id in defs.order do
		local m,d={boxes={}},defs.byId[id]
		for key,point in models[id].points do m[key]=V.new(table.unpack(point)) end
		m.Grip2=m.Grip2 or m.Palm
		for i=0,math.ceil(d.reload*36) do
			local t=i/36
			local f=rig15.motion.sample(r,d,m,{reload=t,speed=6,clock=t,phase=t%1,count=d.size,ammo=0})
			check(f,id.." reload "..t)
			local q,u=d.timings,t/d.reload
			if q.drop and u>=q.belt and u<=q.seat then
				assert((f.groups.Magazine*m.magGrip-f.left).Magnitude<.001,id)
			end
			if not f.pull or f.pull==0 then assert((f.gun*m.Palm-f.right).Magnitude<.001,id) end
		end
		for i=0,40 do
			local t=i/40
			local a={speed=t*17,phase=t,clock=t,aim=i<25 and 1 or 0,ammo=0,
				fire=t,equip=t,click=t-.7,away=math.max(0,t-.76),dir=C.Angles(t-.5,.8-1.6*t,0).LookVector}
			local f=rig15.motion.sample(r,d,m,a)
			check(f,id.." "..i)
			assert((f.gun*m.Palm-f.right).Magnitude<.001)
			local support=id=="Rem" and f.groups.Pump or f.gun
			if t>=.31 and t<=.76 then assert((support*m.Grip2-f.left).Magnitude*r.k<.12,id) end
			if size=="normal" then assert(r6(d,m,a).parts["Right Arm"]) end
		end
		for _,speed in {0,6,16} do
			for _,yaw in {-55,0,55} do
				for _,pitch in {-52,0,52} do
					local a={speed=speed,aim=speed==16 and 0 or 1,phase=.23,clock=1.2,ammo=d.size,
						dir=C.fromEulerAnglesYXZ(math.rad(pitch),math.rad(yaw),0).LookVector}
					local f=rig15.motion.sample(r,d,m,a)
					check(f,id.." aim "..yaw.." "..pitch)
					for _,side in {"Right","Left"} do
						local mark=side=="Right" and m.Palm or m.Grip2
						local delta=(f.parts[side.."Hand"]*grips[side]-(f.gun*mark)*r.k).Magnitude
						assert(delta<.12,id.." "..side.." "..delta)
						maxGrip=math.max(maxGrip,delta)
					end
				end
			end
		end
	end
	for name,duration in rig15.motion.lengths do
		for i=0,48 do
			local t=i*duration/48
			local f=rig15.motion.spear(r,{clip=name,time=t,clock=t,phase=t,speed=9,pitch=17})
			check(f,name.." "..i)
			assert((f.weapon.Position-f.right*r.k).Magnitude<.001)
		end
	end
end
print(string.format("OK R6 + R15 x5, %d контактов, IK %.6f stud, Palm/Grip2 %.5f stud, кисть %.2f°",count,maxError,maxGrip,maxBend))

-- Прогон реального клиентского слоя без движка. У каждого игрока свой тип суставов.
local luau=require("@lune/luau")
local function node(name)
	local p={Name=name,LocalTransparencyModifier=1,Size=V.one}
	function p:FindFirstChild(n) return self[n] end
	function p:FindFirstChildOfClass(n) return self[n] end
	function p:GetChildren() return self.children or {} end
	function p:GetDescendants() return self.descendants end
	function p:GetAttribute(n) return self[n] end
	return p
end
local gait=C.new(0,.044,.02)
local function avatar(constraint)
	local char=node("Character")
	char.HumanoidRootPart=node("HumanoidRootPart")
	char.HumanoidRootPart.Position=V.zero
	char.HumanoidRootPart.CFrame,char.HumanoidRootPart.AssemblyLinearVelocity=C.identity,V.zero
	char.Humanoid={Health=100,HipHeight=2,RigType=rb.Enum.HumanoidRigType.R15,
		GetState=function() return rb.Enum.HumanoidStateType.Running end}
	local skeleton,grips=rig15.rig(constraint and "Rthro" or "normal")
	local limbs={Root="LowerTorso",Waist="UpperTorso",Neck="Head"}
	for _,s in {"Right","Left"} do
		for joint,part in {Shoulder="UpperArm",Elbow="LowerArm",Wrist="Hand",Hip="UpperLeg",Knee="LowerLeg",Ankle="Foot"} do
			limbs[s..joint]=s..part
		end
	end
	char.descendants={}
	for n,limb in limbs do
		local pair=skeleton.j[n] or {C.identity,C.identity}
		local motor,part=node(n),node(limb)
		part.Parent,motor.Parent,motor.Transform=char,part,gait
		char[limb],char[n]=part,motor
		function motor:IsA(k) return k==(constraint and "AnimationConstraint" or "Motor6D") end
		motor.C0,motor.C1,motor.Part1=pair[1],pair[2],part
		motor.Attachment0,motor.Attachment1={CFrame=pair[1]},{Parent=part,CFrame=pair[2]}
		table.insert(char.descendants,motor)
	end
	for s,v in grips do char[s.."Hand"][s.."GripAttachment"]={Position=v} end
	char.Tool=node("Harpoon")
	char.Tool.Parent,char.Tool.Handle=char,node("Handle")
	char.RightHand.children={{Parent=char.RightHand,Part1=char.Tool.Handle,C0=C.identity,C1=C.identity,
		IsA=function(_,k) return k=="JointInstance" end}}
	return {Character=char,Parent=true}
end
local owner,other=avatar(false),avatar(true)
local function signal() return {Connect=function(self,fn) self.fire=fn end} end
local remote={OnClientEvent=signal()}
local run={PreSimulation=signal(),BindToRenderStep=function(self,_,_,fn) self.render=fn end}
local services={RunService=run,Players={LocalPlayer=owner,GetPlayers=function() return {owner,other} end},
	ReplicatedStorage={WaitForChild=function(_,key) return key=="WeaponMotionPlay" and remote or key end}}
local env=table.clone(rb)
env.workspace={CurrentCamera={CFrame=C.identity,Focus=C.identity},Raycast=function() end}
env.game={GetService=function(_,n) return services[n] end}
env.RaycastParams={new=function() return {} end}
env._G={}
local modules={ArmR15=rig15.motion,ArmDefs=defs,AxeTools={}}
env.require=function(n) return assert(modules[n],n) end
local function load(path) return luau.load(fs.readFile("src/"..path..".lua"),{environment=env,injectGlobals=true})() end
modules.WeaponMotion=load("ReplicatedStorage/WeaponMotion")
load("StarterPlayerScripts/WeaponMotion.client")
local function tick()
	run.PreSimulation.fire(1/60)
	run.render()
end
tick()
assert(owner.Character.RightHand.LocalTransparencyModifier==0 and other.Character.RightHand.LocalTransparencyModifier==1)
for _,p in {owner,other} do
	remote.OnClientEvent.fire(p,"SpearThrow")
end
for _=1,8 do tick() end
for _,p in {owner,other} do
	local ch=p.Character
	assert(ch.RightElbow.Transform~=gait and ch.RightHand.children[1].C0~=C.identity)
	assert(ch.Root.Transform.Position.Magnitude<.11 and ch.LeftKnee.Transform==gait and ch.RightHip.Transform==gait)
	ch.Tool.Parent=nil
	ch.Tool=nil
end
for _=1,24 do tick() end
assert(owner.Character.RightHand.LocalTransparencyModifier==1 and owner.Character.LeftKnee.Transform==gait)
assert(other.Character.RightHand.children[1].C0==C.identity)
print("OK клиент R15, владелец, наблюдатель, локальная камера, снятие, ноги Animator")
