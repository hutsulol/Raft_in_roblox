-- Общий пост CannonControl для новых гнёзд. Старые орудия карты остаются у своих обработчиков.
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Guns = require(RS:WaitForChild("GunDefs"))
local Mount = require(RS:WaitForChild("GunMount"))
local Upgrade = require(RS:WaitForChild("WeaponUpgradeConfig"))
local Shots = require(script.Parent.GunShots)
local Stars=Guns.defense.enabled and not Guns.defense.range and require(RS.StarCrewDefs)
local Control = {}
local mounts, drivers = {}, {}
local remote

-- Матрос — часть поста, без Humanoid и наград за найм.
local function sailor(rec)
	local root = rec.m.PrimaryPart
	local post = root.wp_Gunner.Position
	if rec.d.seat then post -= Vector3.yAxis*1.6 end
	local crew = Instance.new("Folder")
	crew.Name, crew.Parent = "Gunner",rec.m
	local function piece(size,x,y,z,color)
		local part=Instance.new("Part")
		part.Size,part.Color=size,Color3.fromHex(color)
		part.CFrame=root.CFrame*CFrame.new(post+Vector3.new(x,y,z))
		part.Massless,part.CanQuery,part.CanCollide,part.CanTouch=true,false,false,false
		local weld=Instance.new("WeldConstraint")
		weld.Part0,weld.Part1,weld.Parent=root,part,part
		part.Parent=crew
	end
	piece(Vector3.new(1.7,1.7,1),0,2.4,0,"266ba1")
	piece(Vector3.new(1.2,1.15,1.1),0,3.8,0,"edb572")
	piece(Vector3.new(1.48,.42,1.35),0,4.35,0,"fff1cf")
	piece(Vector3.new(1.3,.16,1.25),0,4.12,0,"d84531")
	for _,side in {-1,1} do
		piece(Vector3.new(.15,.16,.12),side*.27,3.8,-.56,"202333")
		piece(Vector3.new(.55,.65,1.55),side,2.75,-.53,"edb572")
		piece(Vector3.new(.7,1.6,.8),side*.42,.8,rec.d.seat and -.85 or 0,"26334e")
	end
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
	hum.AutoRotate,hum.WalkSpeed=false,0
	if r.seat then
		r.seatGrace=os.clock()+.5
		r.seat:Sit(hum)
	else
		local height=hum.RigType==Enum.HumanoidRigType.R6 and 3 or hum.HipHeight+hrp.Size.Y/2
		hrp.CFrame=root.wp_Gunner.WorldCFrame*CFrame.new(0,height,0)
		local w=Instance.new("WeldConstraint")
		w.Part0,w.Part1,w.Parent=root,hrp,root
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
	r.motor=m.GunAxis.CannonAim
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

local function automatic(r,now,d)
	if now<r.scan then return end
	r.scan=now+.16
	local root=r.m.PrimaryPart.CFrame
	local t=Shots.closest(root.Position,root.LookVector,d,r.show,d.yaw)
	r.held=false
	if not t then return end
	if Guns.defense.enabled and Guns.defense.RAFT_AMMO and r.m:GetAttribute("LowAmmo")
		and (t.pos-root.Position).Magnitude>d.range*.72 then return end
	r.target=t.key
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
	if d.receiptOnly and not Guns.defense.range and not (_G.DefenseVerifiedModel and _G.DefenseVerifiedModel(m)) then return end
	if not m.Parent or not m.PrimaryPart or not m.Parent.PrimaryPart or m.Parent~=workspace:FindFirstChild("Raft") then
		if r.player then leave(r.player) end
		mounts[m]=nil
		return
	end
	local npc=Stars and not r.show and not r.player
	local id=npc and m:GetAttribute("StarSoldier")
	local soldier=id and Stars.byId[id]
	if r.postId~=id then
		if r.crew then r.crew:Destroy() r.crew=nil end
		r.postId,r.lastTarget,r.scan,r.started,r.extended=id,nil,0,nil,nil
	end
	if soldier then
		local hour=game:GetService("Lighting").ClockTime
		d=Stars.gun(d,soldier,hour>=18 or hour<6)
		if not r.crew and _G.StarFigure then r.crew=_G.StarFigure(m,soldier,d.seat) end
	end
	if r.player then
		if r.held and now>(r.nextInput or 0)+.5 then r.held=false end
		if not valid(r) then leave(r.player) return end
	elseif Guns.defense.enabled and not r.show and not m:GetAttribute("DefenseGunner") then
		if r.crew then r.crew:Destroy() r.crew=nil end
		r.held,r.started=false,nil
		return
	elseif not r.show or m:GetAttribute("Rolling") then automatic(r,now,d)
	else return end
	if not r.player and not r.held and r.lastY and (not r.started or r.index>=d.count) then return end
	local step=math.min(.1,dt)*125
	r.yaw+=math.clamp(r.wantY-r.yaw,-step,step)
	r.pitch+=math.clamp(r.wantP-r.pitch,-step,step)
	local from,dir,pose=Mount.pose(m.PrimaryPart.CFrame,d,r.yaw,r.pitch)
	if r.lastY~=r.yaw or r.lastP~=r.pitch then
		r.lastY,r.lastP=r.yaw,r.pitch
		r.motor.C0=pose
		if r.show then m:SetAttribute("FilmYaw",r.yaw) m:SetAttribute("FilmPitch",r.pitch) end
	end
	local aimed=math.abs(r.wantY-r.yaw)<2 and math.abs(r.wantP-r.pitch)<2
	if (r.held or r.tap) and aimed and Guns.begin(r,d,now,r.yaw,r.pitch) then
		if Guns.defense.enabled and Guns.defense.RAFT_AMMO and not r.show
			and not (_G.DefenseShot and _G.DefenseShot(m)) then
			r.started,r.ready=nil,now+.3
			return
		end
		if Guns.defense.enabled and Guns.defense.RAFT_AMMO and not r.show and m:GetAttribute("LowAmmo") then
			r.cycle=d.reload*2
			r.ready=now+r.cycle
		end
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
		if Guns.defense.enabled then level=math.max(level,m:GetAttribute("GunLevel") or 0) end
		local mult=Upgrade.multFor(level)*(r.player and Upgrade.survivorWeaponMult(r.player) or 1)
		if npc and r.target and d.effect~="aa" then
			local first=r.lastTarget~=r.target
			r.lastTarget=r.target
			local chance=Stars.aim(soldier,Shots.isBoat(r.target),first)
			if chance==1 or math.random()>chance then
				d=table.clone(d)
				d.miss=chance<1
				if not d.miss and d.effect~="ice" then d.spread=0 end
			end
		end
		Shots.launch(m,d,r.player,from,dir,index,mult*(d.crewDamage or 1),r.full)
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
