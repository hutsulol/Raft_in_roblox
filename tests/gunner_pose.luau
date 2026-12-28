-- Стрелок R15 и R6 за каждой пушкой: рукоятки, ступни, рывки, звук перезарядки в темпе рук.
local fs,luau,rb=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local V,CF,CFrame=rb.Vector3.new,rb.CFrame.new,rb.CFrame
local S="src/ReplicatedStorage/"
local function load(f,extra) local env={Vector3=rb.Vector3,CFrame=rb.CFrame} for k,v in extra or {} do env[k]=v end return luau.load(fs.readFile(S..f..".lua"),{environment=env})() end
local Rig,Acts=load("GunnerRig"),load("GunnerActs")
local Guns=load("GunDefs",{Color3=rb.Color3,script=false,require=function() return {} end})
for _,x in {{"Bofors",.9,2,.18},{"Rockets",3.4,12,.09},{"Phalanx",3.4,50,.02,.4},{"Battleship",4.6,2,.12}} do if not Guns.byId[x[1]] then Guns.byId[x[1]]={model=x[1],reload=x[2]<2 and 2.4 or x[2],count=x[3],interval=x[4],charge=x[5] or 0,camera=1,yaw=75,low=-25,high=42} table.insert(Guns.order,x[1]) end end
local function box(x0,x1,y0,y1,z) return {c=V((x0+x1)/2,(y0+y1)/2,0),s=V(x1-x0,y1-y0,z or 1)} end
local P15={LowerTorso=box(-1,1,2,2.4),UpperTorso=box(-1,1,2.4,4),Head=box(-.6,.6,4,5.2,1.2)}
for s,x in {Right=1,Left=-1} do local function b(n,a,c) P15[s..n]={c=V(x*1.5,(a+c)/2,0),s=V(1,c-a,1)} end b("UpperArm",2.784,3.953) b("LowerArm",2.25,3.302) b("Hand",2,2.3)
 for n,q in {UpperLeg={.971,2.187},LowerLeg={.2025,1.3956},Foot={0,.3}} do P15[s..n]={c=V(x*.5,(q[1]+q[2])/2,0),s=V(1,q[2]-q[1],1)} end end
local HRP=V(0,3,0)
local function J(j,n,p1,p0,at,parts) local a=p0 and parts[p0].c or HRP j[n]={c0=CF(at-a),c1=CF(at-parts[p1].c),part=p1} end
local r15={j={},foot=.15} J(r15.j,"Root","LowerTorso",nil,V(0,2,0),P15) J(r15.j,"Waist","UpperTorso","LowerTorso",V(0,2.4,0),P15) J(r15.j,"Neck","Head","UpperTorso",V(0,4,0),P15)
for s,x in {Right=1,Left=-1} do J(r15.j,s.."Shoulder",s.."UpperArm","UpperTorso",V(x,3.763,0),P15) J(r15.j,s.."Elbow",s.."LowerArm",s.."UpperArm",V(x*1.5,3.035,0),P15) J(r15.j,s.."Wrist",s.."Hand",s.."LowerArm",V(x*1.5,2.275,0),P15)
 J(r15.j,s.."Hip",s.."UpperLeg","LowerTorso",V(x*.5,2,0),P15) J(r15.j,s.."Knee",s.."LowerLeg",s.."UpperLeg",V(x*.5,1.178,0),P15) J(r15.j,s.."Ankle",s.."Foot",s.."LowerLeg",V(x*.5,.252,0),P15) end
local P6={Torso=box(-1,1,2,4),Head=box(-.6,.6,4,5.2,1.2),["Right Arm"]=box(1,2,2,4),["Left Arm"]=box(-2,-1,2,4),["Right Leg"]=box(0,1,0,2),["Left Leg"]=box(-1,0,0,2)}
local A=CFrame.Angles
local r6={j={ -- настоящие повёрнутые стыки R6
 RootJoint={c0=A(-math.pi/2,0,math.pi),c1=A(-math.pi/2,0,math.pi),part="Torso"},Neck={c0=CF(0,1,0)*A(-math.pi/2,0,math.pi),c1=CF(0,-.6,0)*A(-math.pi/2,0,math.pi),part="Head"},
 ["Right Shoulder"]={c0=CF(1,.5,0)*A(0,math.pi/2,0),c1=CF(-.5,.5,0)*A(0,math.pi/2,0),part="Right Arm"},["Left Shoulder"]={c0=CF(-1,.5,0)*A(0,-math.pi/2,0),c1=CF(.5,.5,0)*A(0,-math.pi/2,0),part="Left Arm"},
 ["Right Hip"]={c0=CF(1,-1,0)*A(0,math.pi/2,0),c1=CF(.5,1,0)*A(0,math.pi/2,0),part="Right Leg"},["Left Hip"]={c0=CF(-1,-1,0)*A(0,-math.pi/2,0),c1=CF(-.5,1,0)*A(0,-math.pi/2,0),part="Left Leg"}}}
assert(Rig.kind(r15).type=="R15" and Rig.kind(r6).type=="R6")
local FPS=60
local Sounds=load('GunSounds')
for _,id in Guns.order do
	local d,spec=Guns.byId[id],Acts.spec(id)
	assert(Acts.guns[id],id..' без стойки')
	for _,key in {'fire','hit','reload'} do assert(Sounds.pick(id,key),id..' без звука '..key) end
	if d.charge>0 then assert(Sounds.pick(id,'charge'),id..' без звука подготовки') end
	local from,_,act=Acts.reload(d,d.reload+(d.heat or 0),d.heat~=nil)
	assert(from,id..' без жеста перезарядки')
	assert(math.abs(Sounds.length(id,'reload')-act.len)<1.4,id..' звук перезарядки не в темпе рук')
	for kind,R in {R15={r15,P15},R6={r6,P6}} do
		local rig=R[1]
		local hot=d.heat~=nil
		rig.pole=nil
		local cycle=d.reload+(d.heat or 0)
		local head,prev,fired,kick,soft,shots,walk,last=nil,{},nil,0,0,0,0,0
		for f=0,math.floor((1.1+cycle+.4)*FPS) do
			local t=f/FPS local age=t-1.1
			local yaw=d.yaw*.45*math.sin(math.min(1,t)*math.pi/2)
			local rate=(yaw-last)*FPS last=yaw
			walk+=(math.clamp(rate/70,-1,1)-walk)*(1-math.exp(-12/FPS))
			kick*=math.exp(-12/FPS)
			while shots<d.count and age>=d.charge+shots*d.interval do shots+=1 kick=d.camera fired=t end
			soft+=(kick-soft)*(1-math.exp(-20/FPS))
			local pitch=math.rad((d.low+d.high)/2*math.sin(t*1.3)+(d.rest or 0)*(1-math.sin(t*1.3)))
			local turn=CF(0,0,-.45)*CFrame.Angles(0,math.rad(yaw),0)*CF(0,0,.45)
			local aim=CF(0,3.22,-.45)*CFrame.Angles(0,math.rad(yaw),0)*CFrame.Angles(math.clamp(pitch-math.rad(d.rest or 0),-.35,.35),0,0)*CF(0,0,kick*.46)
			local hrp=turn*(spec.seat and CF(0,2.54+(kind=='R15' and 1.35 or 1.5),1.9) or CF(0,3.375,Acts.stand(id)))
			head=head or hrp*CF(0,1.6,0)
			local goal=Acts.goal(d,{age=age<0 and 99 or age,cycle=cycle,hot=hot,kick=soft,clock=t,walk=walk,fired=fired and t-fired},{aim=aim,turn=turn,head=head})
			goal.dt=1/FPS
			local world={}
			local joints,miss=Rig.solve(rig,hrp,goal,world)
			head=world.Head
			if t<.9 then assert(miss<.06,id..' '..kind..' рука мимо рукоятки '..miss) end
			assert(miss<.45,id..' '..kind..' рука не достаёт '..miss)
			for _,cf in joints do for _,x in {cf:GetComponents()} do assert(x==x,id) end end
			for n,cf in world do
				if n~='headJoint' then
					if prev[n] then assert((cf.Position-prev[n].Position).Magnitude<.85,id..' '..kind..' рывок '..n..' '..t) end
					prev[n]=cf
				end
			end
		end
	end
end
print('OK стрелок R15 и R6 у '..#Guns.order..' пушек: рукоятки, жесты, звуки')
