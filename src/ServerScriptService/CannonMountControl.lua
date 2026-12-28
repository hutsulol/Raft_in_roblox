-- Общий пост CannonControl для новых гнёзд. Старые орудия карты остаются у своих обработчиков.
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Guns = require(RS:WaitForChild("GunDefs"))
local Mount = require(RS:WaitForChild("GunMount"))
local Upgrade = require(RS:WaitForChild("WeaponUpgradeConfig"))
local Shots = require(script.Parent.GunShots)
local Acts = require(RS:WaitForChild("GunnerActs"))
local Control = {}
local mounts, drivers = {}, {}
local remote

-- Матрос — часть поста, без Humanoid и наград за найм. Стыки как у R6: позу ставит GunnerPose.
local function sailor(rec)
	local turn=rec.m.GunTurn
	local crew=Instance.new("Model")
	crew.Name="Gunner"
	local A=CFrame.Angles
	local root=rec.d.seat and CFrame.new(0,rec.d.post[2]+1.5,rec.d.post[3]+.55) or CFrame.new(0,3.375,Acts.stand(rec.d.model)+.45)
	local function piece(name,size,cf,color)
		local part=Instance.new("Part")
		part.Name,part.Size,part.Color=name,size,Color3.fromHex(color)
		part.Material=Enum.Material.SmoothPlastic
		part.TopSurface,part.BottomSurface=Enum.SurfaceType.Smooth,Enum.SurfaceType.Smooth
		part.CFrame=turn.CFrame*root*cf
		part.Massless,part.RootPriority=true,-127
		part.CanQuery,part.CanCollide,part.CanTouch=false,false,false
		part.Parent=crew
		return part
	end
	local function weld(a,b)
		local w=Instance.new("Weld")
		w.Part0,w.Part1,w.C0=a,b,a.CFrame:ToObjectSpace(b.CFrame)
		w.Parent=b
	end
	local function motor(name,a,b,c0,c1)
		local j=Instance.new("Motor6D")
		j.Name,j.Part0,j.Part1,j.C0,j.C1=name,a,b,c0,c1
		j.Parent=a
	end
	local hrp=piece("HumanoidRootPart",Vector3.new(2,2,1),CFrame.identity,"266ba1")
	hrp.Transparency=1
	weld(turn,hrp)
	local torso=piece("Torso",Vector3.new(2,2,1),CFrame.identity,"266ba1")
	local head=piece("Head",Vector3.new(1.2,1.2,1.2),CFrame.new(0,1.6,0),"edb572")
	local flip=A(-math.pi/2,0,math.pi)
	motor("RootJoint",hrp,torso,flip,flip)
	motor("Neck",torso,head,CFrame.new(0,1,0)*flip,CFrame.new(0,-.6,0)*flip)
	for _,q in {{"Right",1},{"Left",-1}} do
		local n,x=q[1],q[2]
		local side=A(0,x*math.pi/2,0)
		local arm=piece(n.." Arm",Vector3.new(1,2,1),CFrame.new(x*1.5,0,0),"edb572")
		local leg=piece(n.." Leg",Vector3.new(1,2,1),CFrame.new(x*.5,-2,0),"26334e")
		motor(n.." Shoulder",torso,arm,CFrame.new(x,.5,0)*side,CFrame.new(-x*.5,.5,0)*side)
		motor(n.." Hip",torso,leg,CFrame.new(x,-1,0)*side,CFrame.new(x*.5,1,0)*side)
		weld(head,piece("Eye",Vector3.new(.13,.24,.06),CFrame.new(x*.24,1.66,-.6),"202333"))
	end
	weld(head,piece("Cap",Vector3.new(1.28,.36,1.28),CFrame.new(0,2.16,0),"fff1cf"))
	weld(head,piece("Band",Vector3.new(1.3,.16,1.3),CFrame.new(0,1.94,0),"d84531"))
	crew.PrimaryPart=hrp
	crew.Parent=rec.m
	rec.crew=crew
end

local function leave(p)
	local r=drivers[p]
	if not r then return end
	drivers[p],r.player,r.started,r.held,r.tap=nil,nil,nil,false,nil
	if r.weld then r.weld:Destroy() r.weld=nil end
	if r.hum and r.hum.Parent then
		r.hum.Sit=false
		r.hum.AutoRotate=r.rotate
		r.hum.WalkSpeed=r.walk
	end
	r.m:SetAttribute("GunBusy",nil)
	r.m:SetAttribute("GunnerId",nil)
	p:SetAttribute("_CannonControl",nil)
	if r.m.Parent then r.prompt.Enabled=true end
	if p.Parent then remote:FireClient(p,"gunExit") end
end

local function valid(r)
	local p=r.player
	return p and p.Character and r.hum.Parent==p.Character and r.hum.Health>0 and r.hrp.Parent==p.Character
		and (r.hrp.Position-r.m.PrimaryPart.Position).Magnitude<=12
		and (not r.seat or r.seat.Occupant==r.hum or os.clock()<r.seatGrace)
end

local function enter(r,p)
	local char=p.Character
	local hum=char and char:FindFirstChildOfClass("Humanoid")
	local hrp=char and char:FindFirstChild("HumanoidRootPart")
	if not remote or r.show or not hrp or not hum or hum.Health<=0 or hum.Sit or r.player
		or drivers[p] or p:GetAttribute("_CannonControl") or (r.seat and r.seat.Occupant) then return end
	local root=r.m.PrimaryPart
	if not root or (root.Position-hrp.Position).Magnitude>12 then return end
	hum:UnequipTools()
	if r.crew then r.crew:Destroy() r.crew=nil end
	r.player,drivers[p],r.hum,r.hrp=p,r,hum,hrp
	r.rotate,r.walk=hum.AutoRotate,hum.WalkSpeed
	r.started,r.prompt.Enabled,r.held,r.tap=nil,false,false,nil
	p:SetAttribute("_CannonControl",true)
	r.m:SetAttribute("GunBusy",true)
	r.m:SetAttribute("GunnerId",p.UserId)
	hum.AutoRotate,hum.WalkSpeed=false,0
	if r.seat then
		r.seatGrace=os.clock()+.5
		r.seat:Sit(hum)
	else
		local height=hum.RigType==Enum.HumanoidRigType.R6 and 3 or hum.HipHeight+hrp.Size.Y/2
		-- стоит на поворотной площадке за рукоятками и ходит вместе с пушкой
		local spot=r.m.GunTurn
		hrp.CFrame=spot.CFrame*CFrame.new(0,.375+height,Acts.stand(r.d.model)+.45)
		local w=Instance.new("WeldConstraint")
		w.Part0,w.Part1,w.Parent=spot,hrp,spot
		r.weld=w
	end
	remote:FireClient(p,"gunEnter",r.m,r.yaw,r.pitch,math.max(0,(r.ready or 0)-os.clock()))
end

function Control.register(m)
	local d=Guns.byId[m:GetAttribute("GunId")]
	if not d or mounts[m] or not m.PrimaryPart or m.Parent~=workspace:FindFirstChild("Raft") then return end
	local r={m=m,d=d,seat=m:FindFirstChildOfClass("Seat"),show=m:GetAttribute("NoSave")==true,
		yaw=0,pitch=d.rest and 64 or 3,wantY=0,wantP=d.rest and 64 or 3,scan=0}
	mounts[m]=r
	r.motor,r.turn=m.GunAxis.CannonAim,m.GunTurn.GunYaw
	local prompt=Instance.new("ProximityPrompt")
	prompt.Name,prompt.ActionText,prompt.ObjectText="CannonControlPrompt","Навести",d.title
	prompt.KeyboardKeyCode,prompt.GamepadKeyCode=Enum.KeyCode.E,Enum.KeyCode.ButtonX
	prompt.RequiresLineOfSight,prompt.MaxActivationDistance,prompt.Enabled=false,9,not r.show
	prompt.Parent=m.PrimaryPart.wp_Gunner
	prompt.Triggered:Connect(function(p) enter(r,p) end)
	r.prompt=prompt
	m.Destroying:Connect(function()
		if r.player then leave(r.player) end
		mounts[m]=nil
	end)
end

local function automatic(r,now)
	if now<r.scan then return end
	r.scan=now+.16
	local d,root=r.d,r.m.PrimaryPart.CFrame
	local t=Shots.closest(root.Position,root.LookVector,d,r.show,d.yaw)
	r.held=false
	if not t then return end
	local dest=t.pos
	local velocity=t.velocity or Vector3.zero
	local yaw,pitch=r.yaw,r.pitch
	for _=1,3 do
		local from=Mount.pose(root,d,yaw,pitch)
		local delta=root:VectorToObjectSpace(dest-from)
		yaw=math.deg(math.atan2(-delta.X,-delta.Z))
		local x=Vector3.new(delta.X,0,delta.Z).Magnitude
		pitch=Guns.pitch(d.speed,d.gravity,x,delta.Y,d.rest~=nil)
		if not pitch then return end
		dest=t.pos+velocity*math.min(3.2,x/(d.speed*math.cos(math.rad(pitch))))
	end
	if not Guns.validAim(d,yaw,pitch) then return end
	r.wantY,r.wantP,r.held=yaw,pitch,true
	if not r.crew then sailor(r) end
end

local function update(r,dt,now)
	local d,m=r.d,r.m
	if not m.Parent or not m.PrimaryPart or not m.Parent.PrimaryPart or m.Parent~=workspace:FindFirstChild("Raft") then
		if r.player then leave(r.player) end
		mounts[m]=nil
		return
	end
	if r.player then
		if r.held and now>(r.nextInput or 0)+.5 then r.held=false end
		if not valid(r) then leave(r.player) return end
	elseif not r.show or m:GetAttribute("Rolling") then automatic(r,now)
	else return end
	if not r.player and not r.held and r.lastY and (not r.started or r.index>=d.count) then return end
	local step=math.min(.1,dt)*125
	r.yaw+=math.clamp(r.wantY-r.yaw,-step,step)
	r.pitch+=math.clamp(r.wantP-r.pitch,-step,step)
	local from,dir,pose=Mount.pose(m.PrimaryPart.CFrame,d,r.yaw,r.pitch)
	if r.lastY~=r.yaw or r.lastP~=r.pitch then
		r.lastY,r.lastP=r.yaw,r.pitch
		r.motor.C0=pose
		r.turn.C0=CFrame.new(0,0,-.45)*CFrame.Angles(0,math.rad(r.yaw),0)
		if r.show then m:SetAttribute("FilmYaw",r.yaw) m:SetAttribute("FilmPitch",r.pitch) end
	end
	local aimed=math.abs(r.wantY-r.yaw)<2 and math.abs(r.wantP-r.pitch)<2
	if (r.held or r.tap) and aimed and Guns.begin(r,d,now,r.yaw,r.pitch) then
		r.tap=nil
		r.full=true
		Shots.event:FireAllClients("charge",0,m,d.model,workspace:GetServerTimeNow(),r.cycle,r.hot)
		if r.player then remote:FireClient(r.player,"gunReload",r.cycle,r.hot) end
	end
	if d.freeze and r.player and not r.held and r.started and r.index==0 and now<r.started+d.charge then
		r.full=false
		r.started=now-d.charge
	end
	local index=Guns.nextRound(r,d,now)
	if index then
		local level=if r.player then Upgrade.starsOf(r.player,d.model) else m:GetAttribute("GunLevel") or 0
		local mult=Upgrade.multFor(level)*(r.player and Upgrade.survivorWeaponMult(r.player) or 1)
		Shots.launch(m,d,r.player,from,dir,index,mult,r.full)
	end
end

function Control.start(event)
	remote=event
	event.OnServerEvent:Connect(function(p,action,yaw,pitch,held)
		local r=drivers[p]
		if not r then return end
		if action=="gunExit" then leave(p) return end
		if action~="gunAim" or type(held)~="boolean" or not Guns.validAim(r.d,yaw,pitch) then return end
		local now=os.clock()
		if now<(r.nextInput or 0) and held==r.held then return end
		r.nextInput=now+.025
		if held and not r.held and now>=(r.ready or 0) then r.tap=true end
		r.wantY,r.wantP,r.held=yaw,pitch,held
	end)
	Players.PlayerRemoving:Connect(leave)
	Run.Heartbeat:Connect(function(dt)
		local now=os.clock()
		for _,r in mounts do update(r,dt,now) end
	end)
	require(script.Parent.GunShow)(event)
end
return Control
