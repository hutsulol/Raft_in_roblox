local RS = game:GetService("ReplicatedStorage")
local Marine = require(RS.MarineCrew)
local Route = require(RS.MerchantRoute)
local Deck = require(script.Parent.WorkerDeck)
local Civilian = require(script.Parent.BoatCivilian)
local Brain = require(script.Parent.WorkerBrain)
local Motion = require(script.Parent.WorkerMotion)
local Tasks = require(script.Parent.BusinessMotion)
local Kit = require(script.Parent.BusinessKit)
local Clips = require(script.Parent.WorkerClips)
require(script.Parent.BusinessClips)(Clips)

local Scene = {}
local C,V,A = CFrame.new,Vector3.new,CFrame.Angles
local rgb = Color3.fromRGB
local pine,steel,gold = rgb(184,123,67),rgb(95,99,94),rgb(255,201,58)
local function prop(parent,name,size,color,cf,shape)
	local p = Instance.new("Part")
	p.Name,p.Size,p.Color,p.CFrame = name,size,color,cf
	p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery = true,false,false,false
	p.Material = Enum.Material.Wood
	if shape then p.Shape = shape end
	p.Parent = parent
	return p
end
local function fill(p,id)
	local pieces={}
	Kit.contents(id,function(cf,size,color,shape)
		table.insert(pieces,{part=prop(p,"Сырьё",size,color,p.CFrame*cf,shape),cf=cf})
	end)
	return pieces
end
local function place(p,cf,pieces)
	p.CFrame=cf
	for _,piece in pieces or {} do piece.part.CFrame=cf*piece.cf end
end

local function line(part,a,b)
	part.Size=V(.1,.1,math.max(.02,(b-a).Magnitude))
	if (b-a).Magnitude>.01 then part.CFrame=CFrame.lookAt((a+b)/2,b) end
end

local function actor(view,job)
	if not Civilian.islandRig then return end
	local w = job.worker
	local folder = RS:FindFirstChild("MarineModels")
	local template = w.def and _G.SurvivorWorkerTemplate and _G.SurvivorWorkerTemplate(w.def)
		or folder and folder:FindFirstChild("Crew_"..(w.trade or "loader"))
	local rig = template and Civilian.islandRig(template)
	if not rig and RS:FindFirstChild("SurvivorFisherman") then rig=Civilian.islandRig(RS.SurvivorFisherman) end
	if not rig then return end
	for _,name in Motion.order do
		if not rig.joints[name] then rig.model:Destroy() return end
	end
	for i=#rig.extras,1,-1 do
		local e = rig.extras[i]
		if e.part.Name=="Crate" or e.part.Name=="Wrench" then
			e.part:Destroy()
			table.remove(rig.extras,i)
		end
	end
	rig.model.Name = job.name
	rig.model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local c = {rig=rig,uid=w.uid,brain=Brain.new(#w.uid,w.trade=="loader")}
	view.actors[w.uid] = c
	return c
end

local function mist(part)
	local fx = Instance.new("ParticleEmitter")
	fx.Texture = "rbxassetid://121421148570095"
	fx.Lifetime,fx.Speed = NumberRange.new(.55,1.3),NumberRange.new(2,4)
	fx.Rate,fx.SpreadAngle = 0,Vector2.new(14,14)
	fx.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0,.35),NumberSequenceKeypoint.new(1,1)})
	fx.Size = NumberSequence.new(.35,2.4)
	fx.Parent = part
	return fx
end

local function create(plot)
	local folder = Instance.new("Folder")
	folder.Name,folder.Parent = "Промысел",workspace
	local view = {folder=folder,actors={},stock={},moving={}}
	for _,p in plot.model:GetDescendants() do
		if not p:IsA("BasePart") or not p.Name:match("^Move_") then continue end
		table.insert(view.moving,{part=p,cf=p.CFrame,color=p.Color,size=p.Size,alpha=p.Transparency})
	end
	local vent = prop(folder,"Steam",V(.15,.15,.15),steel,plot.origin*C(0,3.8,-1.7))
	vent.Transparency = 1
	view.smoke = mist(vent)
	if plot.state.id=="pearl" and plot.shallow then
		local at = C(plot.shallow)*plot.origin.Rotation
		for _,side in {-1,1} do
			prop(folder,"Float",V(1.3,1.3,1.3),pine,at*C(3.2*side,0,0),Enum.PartType.Ball)
			prop(folder,"Line",V(.16,5.3,.16),pine,at*C(3.2*side,-2.62,0))
			for j=1,4 do prop(folder,"Shell",V(.97,.82,.59),steel,at*C(3.2*side,-j,0),Enum.PartType.Ball) end
		end
	end
	view.sound = Instance.new("Sound")
	view.sound.SoundId,view.sound.Volume,view.sound.RollOffMaxDistance = "rbxasset://sounds/snap.mp3",.16,42
	view.sound.Parent = vent
	plot.view = view
	return view
end

function Scene.clear(plot)
	local v = plot.view
	if not v then return end
	for _,m in v.moving do
		m.part.CFrame,m.part.Color,m.part.Size,m.part.Transparency = m.cf,m.color,m.size,m.alpha
	end
	v.folder:Destroy()
	plot.view = nil
end

local function yacht(plot,v,now)
	local since = now-(plot.saleAt or -100)
	if not plot.berth or (not plot.loading and since>10) then
		if v.boat then v.boat:Destroy() v.boat=nil v.hull=nil end
		return
	end
	if not v.boat then
		local tpl = game:GetService("ServerStorage"):FindFirstChild("MerchantYacht")
		if not tpl then return end
		local boat = tpl:Clone()
		boat.Name = "Скупщик"
		for _,p in boat:GetDescendants() do
			if p:IsA("BaseScript") or p:IsA("ProximityPrompt") or p:IsA("Humanoid") then p:Destroy()
			elseif p:IsA("BasePart") then p.Anchored,p.CanCollide,p.CanQuery,p.CanTouch=true,false,false,false end
		end
		local hull = boat:FindFirstChild("HullRoot",true)
		if not hull then boat:Destroy() return end
		v.boat,v.off = boat,hull.CFrame:ToObjectSpace(boat:GetPivot())
		boat.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		boat.Parent = v.folder
	end
	local u = plot.loading and math.max(0,1-v.ship*4) or since/10
	local dir = plot.berth.LookVector
	local boat = v.boat
	boat:SetAttribute("LeaveFrom",plot.berth+dir*(u*45))
	boat:SetAttribute("LeaveVelocity",dir*(plot.loading and (u>0 and -4.5 or 0) or 4.5))
	boat:SetAttribute("LeaveT0",now)
	boat:SetAttribute("LeaveUntil",now+.21)
end

local function stack(plot,v)
	local n = #plot.state.stock
	for i=#v.stock,n+1,-1 do v.stock[i].part:Destroy() v.stock[i]=nil end
	for i=#v.stock+1,n do
		local j = i-1
		local cf = C(plot.points.Stock)*plot.origin.Rotation*C((j%3-1)*1.75,.71+math.floor(j/6)*1.43,3.3+math.floor(j/3)%2*1.65)
		if plot.marks then
			cf=C(plot.marks["Stock_Out_"..(j%12+1)]+V(0,.71+math.floor(j/12)*3.6,0))*plot.origin.Rotation
		end
		local part = prop(v.folder,"Ящик",V(1.7,1.4,1.6),pine:Lerp(steel,(i%3)*.1),cf)
		v.stock[i] = {part=part,cf=cf}
	end
end

-- Поддон забирает только зарезервированные ящики. Первый передаёт грузчик.
local function shipment(plot,v,hull,now)
	local ship = math.min(1,v.ship+math.min(.2,now-v.start)/40)
	local n = plot.reserved or 0
	if not plot.loading or n==0 then
		for _,item in v.stock do item.part.CFrame=item.cf end
		if v.pallet then v.pallet:Destroy() v.pallet=nil end
		return
	end
	local u = math.clamp((ship-.58)/.39,0,1)
	local stock = C(plot.points.Stock)*plot.origin.Rotation*C(0,0,4.125)
	local dock = C(plot.points.Dock)*plot.origin.Rotation*C(0,0,-3.6)
	local travel = math.clamp((ship-.32)/.23,0,1)
	local rail = stock:Lerp(dock,travel)+plot.origin.RightVector*(math.sin(travel*math.pi)*3.7)
	local dest = hull*C(0,2.25,8)
	local pallet = rail:Lerp(dest,u)+V(0,math.sin(u*math.pi)*10,0)
	if ship<.32 then
		local start = plot.points[v.phase.role]
		local at = start:Lerp(plot.points.Stock,math.min(ship/.24,1))
		local cart = CFrame.lookAt(at,at+plot.points.Stock-start)*C(0,.61,-3.15)
		pallet=cart:Lerp(stock+V(0,.61,0),math.clamp((ship-.24)/.08,0,1))
	else
		pallet+=V(0,.61,0)
	end
	if not v.pallet then
		v.pallet=prop(v.folder,"Поддон",V(5.5,.24,3.8),pine,pallet)
		v.line=prop(v.pallet,"Строп",V(.13,5.5,.13),steel,pallet)
		v.hook=prop(v.pallet,"Трос",V(.1,.1,1),steel,pallet)
		v.wheels={}
		for _,x in {-2.15,2.15} do
			for _,z in {-1.3,1.3} do
				local wheel=prop(v.pallet,"Колесо",V(.25,1.04,1.04),steel,pallet,Enum.PartType.Cylinder)
				table.insert(v.wheels,{part=wheel,cf=C(x,-.09,z)})
			end
		end
	end
	for _,wheel in v.wheels do wheel.part.CFrame=pallet*wheel.cf end
	v.pallet.CFrame=pallet*C(0,.12,0)
	v.line.CFrame=pallet*C(0,2.95,0)
	v.line.Transparency=ship<.32 and 1 or 0
	v.hook.Transparency=ship<.32 and 1 or 0
	local top = pallet.Position+V(0,5.7,0)
	local mast = hull*V(0,10,3)
	line(v.hook,top,mast)
	for i,item in v.stock do
		local j = #v.stock-i
		if j>=n then item.part.CFrame=item.cf continue end
		local destCF = pallet*C((j%3-1)*1.75,.95+math.floor(j/6)*1.43,(math.floor(j/3)%2-.5)*1.65)
		local held
		if j==0 then
			for _,c in v.actors do
				if c.action and c.action.prop=="shipment" and c.pose then held=c.frame*c.pose.Crate end
			end
		end
		item.part.CFrame=held or item.cf:Lerp(destCF,math.clamp((ship-.24)/.08,0,1))
	end
end

local function money(plot,v,now)
	if not plot.saleAt or now-plot.saleAt>2.5 or v.saleAt==plot.saleAt then return end
	v.saleAt = plot.saleAt
	local start = plot.berth and plot.berth.Position+V(0,5,0) or plot.points.Dock
	for i=1,7 do
		local coin = prop(v.folder,"Монета",V(.2,1.3,1.3),gold,C(start),Enum.PartType.Cylinder)
		coin.Material = Enum.Material.Neon
		task.delay(i*.1,function()
			if not coin.Parent then return end
			game:GetService("TweenService"):Create(coin,TweenInfo.new(1.35,Enum.EasingStyle.Quad),
				{CFrame=C(plot.points.Cash)*A(0,math.pi/2,0)}):Play()
			game:GetService("Debris"):AddItem(coin,1.4)
		end)
	end
end

local function plan(plot,v,role,c,now)
	local taskInfo = Tasks.task(plot,role,v,now)
	local face = taskInfo.face*V(1,0,1)
	local target = CFrame.lookAt(taskInfo.pos,taskInfo.pos+face.Unit)
	c.from,c.to,c.action = c.frame or target,target,taskInfo
	c.nearby = Deck.near(target,plot.obstacles,{c.from.Position})
	Brain.tick(c.brain,now,{force=taskInfo.clip,island=true},Motion.clips)
	if c.serial~=c.brain.serial then
		c.serial,c.start,c.previous,c.clip=c.brain.serial,now,c.pose,c.brain.clip
		local clip = Motion.clips[c.clip]
		c.grip,c.beat=nil,nil
		if clip.implement and clip.implement~="Cup" then
			local pose = Motion.pose(c.clip,clip.length*.5,true)
			c.grip,c.length=Tasks.grip(pose["Right Arm"],target:PointToObjectSpace(taskInfo.contact or plot.points.Contact))
		end
		c.rig.model:SetAttribute("WorkerClip",c.clip)
		Marine.mood(c.rig.model,Motion.clips[c.clip].mood)
	end
end

function Scene.sync(plot,staff,phase,now,ship,closest)
	local v = plot.view or create(plot)
	v.phase,v.staff,v.ship,v.start = phase,staff,math.clamp(ship,0,1),now
	if closest<26 and not v.close then v.wave=now+1.65 end
	v.close = closest<26
	v.danger = plot.island:GetAttribute("UnderAttack")
	local enemies = plot.island:FindFirstChild("Enemies")
	if enemies then
		for _,enemy in enemies:GetChildren() do
			local hum = enemy:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health>0 and enemy:GetAttribute("Detected") then v.danger=true break end
		end
	end
	local wanted = {}
	for role,job in staff do
		local c = v.actors[job.worker.uid] or actor(v,job)
		if c then
			wanted[c.uid] = true
			plan(plot,v,role,c,now)
		end
	end
	for uid,c in v.actors do
		if not wanted[uid] then c.rig.model:Destroy() v.actors[uid]=nil end
	end
	stack(plot,v)
	yacht(plot,v,now)
	money(plot,v,now)
end

local function hold(plot,c,p,frame)
	local info = c.action
	local tool = Motion.clips[c.clip].implement
	local name = info.prop or tool
	if name=="shipment" then name=nil end
	if name~=c.held then
		if c.prop then c.prop:Destroy() c.prop=nil end
		c.held=name
		if name then
			local size,color,shape = V(1.65,1.35,1.45),pine,nil
			if name=="timber" then
				size,shape=V(8.4,.94,.94),Enum.PartType.Cylinder
			elseif name=="raw" then
				size,color,shape=Kit.raw(plot.state.id)
			elseif tool then
				size,color = V(.23,.36,1.95),steel
				if tool=="Hammer" then size,color=V(.2,.2,1.65),pine end
				if tool=="Cup" then size=V(.63,.78,.62) end
			end
			c.prop=prop(c.rig.model,name,size,color,frame,shape)
			c.pieces=name=="raw" and fill(c.prop,plot.state.id) or nil
			c.tip=nil
			if tool and tool~="Cup" then
				local head = tool=="Hammer" and V(.73,.65,.53) or tool=="Rake" and V(1.25,.25,.3) or V(.4,.42,.29)
				c.tip=prop(c.prop,"Head",head,steel,frame)
			end
		end
	end
	if c.clip=="Sit" and not c.seat then
		c.seat=prop(c.rig.model,"Stool",V(1.75,1.2,1.22),pine,frame*C(0,.6,.81))
	elseif c.clip~="Sit" and c.seat then c.seat:Destroy() c.seat=nil end
	if c.prop then
		local pos = tool and p["Right Arm"]*C(0,-.8,-.52)*A(-.55,0,0) or p.Crate
		if c.grip then
			pos=p["Right Arm"]*c.grip
			if math.abs(c.prop.Size.Z-c.length)>.0001 then c.prop.Size=V(c.prop.Size.X,c.prop.Size.Y,c.length) end
		end
		if name=="timber" then pos*=C(-3,0,0) end
		place(c.prop,frame*pos,c.pieces)
		if c.tip then c.tip.CFrame=c.prop.CFrame*C(0,0,-c.length*.5) end
	end
end

-- В пути заготовка одна. На время переноса её заменяет реквизит в руках.
local function stage(plot,v)
	local f = plot.state.progress
	local points = plot.points
	local cf,raw
	if v.phase.object=="raw" then
		local who = v.staff.Intake and points.Intake or points.Work
		local face = (who-points.Source).Unit
		local pos = points.Source+face*1.35
		raw=true
		if plot.state.id=="pearl" and plot.shallow and v.staff.Intake then
			local t=math.clamp((f-.15)*10,0,1)
			pos = plot.shallow:Lerp(points.Intake,t)+V(0,math.sin(t*math.pi)*9,0)
		elseif plot.state.id=="tool" and plot.berth and f<.0875 then
			local t=math.clamp(f/.08,0,1)
			pos=(plot.berth*V(-5,0,9)):Lerp(pos,t)+V(0,math.sin(t*math.pi)*17,0)
		elseif f>.0875 then
			pos=nil
		end
		if pos then cf=C(pos+V(0,.66,0))*plot.origin.Rotation end
	elseif v.phase.object=="machine" and (f<.31 or f>.695) then
		raw=f<.31
		local t=raw and math.clamp((f-.25)/.06,0,1) or math.clamp((f-.695)/.055,0,1)
		local a=raw and v.staff.Intake and points.Intake or points.Work
		local b=not raw and v.staff.Dispatch and points.Dispatch or points.Work
		cf=C(a:Lerp(b,t))*plot.origin.Rotation*C(0,3.32,3.14)
	elseif v.phase.object=="box" and f>.9125 then
		cf=C(points.Stock)*plot.origin.Rotation*C(2.4,.69,1.3)
	end
	local hauled=cf and raw and v.phase.object=="raw" and (plot.state.id=="tool" or plot.state.id=="pearl" and v.staff.Intake)
	if not hauled and v.haul then v.haul:Destroy() v.haul=nil end
	if hauled then
		if not v.haul then v.haul=prop(v.folder,"Трос лебёдки",V(.1,.1,1),pine,cf) end
		line(v.haul,cf.Position,plot.origin*V(-19,10,0))
	end
	if v.staged and v.wasRaw~=raw then v.staged:Destroy() v.staged=nil end
	if not cf then
		if v.staged then v.staged:Destroy() v.staged=nil end
		return
	end
	if not v.staged then
		local size,color,shape = V(1.65,1.32,1.45),pine,nil
		if raw then size,color,shape=Kit.raw(plot.state.id) end
		v.staged=prop(v.folder,raw and "Сырьё" or "Партия",size,color,cf,shape)
		v.wasRaw,v.contents=raw,raw and fill(v.staged,plot.state.id) or nil
	end
	place(v.staged,cf,v.contents)
end

local function animate(plot,c,v,now)
	local frame = c.from:Lerp(c.to,math.clamp((now-v.start)/.2,0,1))
	local clip = Motion.clips[c.clip]
	local t = now-c.start
	local pose = Motion.pose(c.clip,t,true,c.previous,math.clamp(t/.28,0,1))
	local a = c.action
	if a.delta then
		local u = math.clamp(a.u+(frame.Position-a.pos):Dot(a.delta)/a.delta:Dot(a.delta),0,1)
		Motion.stride(pose,frame:VectorToObjectSpace(a.delta),u,math.max(2,math.ceil(a.delta.Magnitude/.72)))
	end
	if Deck.clearance(c.rig,frame,pose,c.nearby,.01)<.01 then return end
	for _,other in v.actors do
		if other~=c and other.frame and (other.frame.Position-frame.Position).Magnitude<4.2 then return end
	end
	c.pose,c.frame = pose,frame
	Motion.apply(c,frame,pose)
	hold(plot,c,pose,frame)
	c.rig.model.Parent = v.folder
	if clip.implement and clip.implement~="Cup" then
		local beat = math.floor(t/clip.length+.5)
		if beat>0 and c.beat~=beat then
			c.beat=beat
			v.sound.Parent.CFrame=c.tip.CFrame
			v.sound:Play()
			v.smoke:Emit(4)
			if clip.implement=="Hammer" then
				for i=-2,2 do
					local chip=prop(v.folder,"Chip",V(.12,.12,.28),gold,c.tip.CFrame)
					chip.Material=Enum.Material.Neon
					game:GetService("TweenService"):Create(chip,TweenInfo.new(.3),{Position=chip.CFrame.Position+V(i*.52,1.6-math.abs(i)*.4,.4*i),Transparency=1}):Play()
					game:GetService("Debris"):AddItem(chip,.32)
				end
			end
		end
	else c.beat=nil end
end

function Scene.frame(plot,now)
	local v = plot.view
	for _,c in v.actors do animate(plot,c,v,now) end
	stage(plot,v)
	if v.boat then
		local hull = Route.at(v.boat,now)
		if hull and v.hull~=hull then
			v.boat:PivotTo(hull*v.off)
			v.hull=hull
		end
		shipment(plot,v,hull,now)
	elseif v.pallet then
		shipment(plot,v,plot.berth,now)
	end
	local f = plot.state.progress
	local work = v.phase.object=="machine"
	local u = math.clamp((f-.25)*2,0,1)
	local id = plot.state.id
	if id=="smoked" or id=="salt" then
		v.smoke.Parent.CFrame=plot.marks and C(plot.marks[id=="salt" and "Steam" or "Smoke"]) or plot.origin*C(0,3.8,-1.7)
	end
	v.smoke.Rate = work and (id=="smoked" and 3+u*18 or id=="salt" and 13 or 0) or 0
	if plot.factory then plot.factory.animate(plot,v) return end
	local wave = math.sin(now*4)
	local step = v.phase.step
	local fill = math.clamp((u-.56)*2.5,0,1)
	local heat = math.clamp(1-math.abs(u-.61)*2.6,0,1)
	for _,m in v.moving do
		local p = m.part
		local name = p.Name
		if name=="Move_Fish" or name=="Move_Tail" then
			p.Transparency = work and u>.32 and 0 or 1
			p.Color = m.color:Lerp(rgb(158,71,29),math.clamp((u-.35)*2,0,1))
		elseif name=="Move_Heap" then
			p.Size = m.size*V(1,math.max(.02,u),1)
			p.CFrame = m.cf*C(0,m.size.Y*u*.5,0)
			p.Transparency = work and 0 or 1
		elseif name=="Move_Saw" or name=="Move_Tooth" then
			p.CFrame = m.cf*C(v.phase.step==3 and wave*.73 or 0,0,0)
		elseif name=="Move_Wheel" then
			p.CFrame = m.cf*A(work and u*math.pi*12 or 0,0,0)
		elseif name=="Move_Strand" then
			local length = work and math.clamp((u-.25)/.35,0,1) or 0
			p.Size = m.size+V(8.5*length,0,0)
			p.CFrame = m.cf*C(-4.25*length,math.sin(now*7+m.cf.Y*14)*.09*length,0)
		elseif name=="Move_Press" then
			p.CFrame = m.cf*A(0,math.clamp((u-.25)*2,0,1)*math.pi*6,0)
		elseif name=="Move_Juice" then
			p.Transparency = work and u>.48 and u<.95 and 0 or 1
		elseif name=="Move_Fill" then
			p.Size=m.size*V(1,math.max(.02,fill),1)
			p.CFrame=m.cf*C(0,(fill-1)*m.size.Y/2,0)
		elseif name=="Move_Cable" or name=="Move_Block" then
			local lift = 2.85*math.sin(math.clamp((u-.23)*3.1,0,1)*math.pi)
			if name=="Move_Cable" then
				p.Size=m.size-V(0,lift,0)
				lift*=.5
			end
			p.CFrame=m.cf*C(0,lift,0)
		elseif name=="Move_Bellows" then
			p.Size=m.size*V(1,step==2 and .7+.3*wave or 1,1)
		elseif name=="Move_Ingot" then
			p.Color=steel:Lerp(rgb(255,131,22),work and heat or 0)
			p.Material=work and heat>.28 and Enum.Material.Neon or Enum.Material.Metal
		elseif name=="Move_Shell" then
			local open = math.clamp((u-.53)*6,0,1)
			p.CFrame=m.cf*C(0,0,1.19)*A(open*1.35,0,0)*C(0,0,-1.19)
		elseif name=="Move_Pearl" then
			p.Transparency = work and u>.64 and 0 or 1
			p.Color = plot.state.made%17==8 and rgb(26,24,41) or m.color
		elseif name=="Move_Board" then
			p.CFrame = m.cf*C(4*math.clamp((u-.75)*4,0,1),0,0)
			p.Transparency = work and 0 or 1
		end
	end
end
return Scene
