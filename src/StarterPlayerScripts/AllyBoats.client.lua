local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local me=game:GetService("Players").LocalPlayer
local mouse=me:GetMouse()
local defs=require(RS:WaitForChild("AllyBoatDefs"))
local guns=require(RS:WaitForChild("GunDefs"))
local Mount=require(RS:WaitForChild("GunMount"))
local skins=RS:WaitForChild("AllyBoatVisuals")
local event=RS:WaitForChild("AllyBoats")
local views,shells={},{}
-- Используем тот же ствол и снаряд, что и на плоту. Вместо квадратного основания — фланец катера.
local function weapons(m,v)
	for i,key in defs.slots do
		local id=m:GetAttribute(key)
		if v[key]==id then continue end
		local suffix=i==1 and "" or "2"
		local yaw,pitch="TurretYaw"..suffix,"TurretPitch"..suffix
		if v.spins then v.spins[key]=nil end
		for _,k in {yaw,pitch} do
			if v.groups[k] then v.groups[k]:Destroy() v.groups[k]=nil end
		end
		local marker=m.PrimaryPart:FindFirstChild(key)
		if id and not marker then continue end
		v[key]=id
		local stand=v.groups["Pedestal"..i]
		if stand then stand.Parent=if guns.defense.pedestal(id) then v.folder else nil end
		if not id then continue end
		local model=Mount.make(guns.byId[id],0,true)
		model.Nest:Destroy()
		model:ScaleTo(defs.scale)
		local base=guns.defense.marker(marker.CFrame,id)*CFrame.new(Vector3.new(0,-.685,.45)*defs.scale)
		for _,k in {yaw,pitch} do
			local group=Instance.new("Model")
			group.Name,group.Parent=k,v.folder
			v.groups[k]=group
		end
		for _,p in model:GetDescendants() do
			if not p:IsA("BasePart") or p==model.PrimaryPart then continue end
			local n=p.Name
			if n=="Seat" or n=="stul" then continue end
			local lower=n=="carriage" or n=="main" or n:match("^Wheel")
			p.CanQuery,p.CFrame=false,base*p.CFrame
			p.Parent=v.groups[lower and yaw or pitch]
			if id=="Phalanx" and n=="Barrels" then
				v.spins=v.spins or {}
				local axis=base*CFrame.new(0,3.32*defs.scale,-1.25*defs.scale)
				v.spins[key]={p=p,axis=axis,rel=axis:ToObjectSpace(p.CFrame),pitch=pitch,untilTime=0}
			end
		end
		model:Destroy()
		v.groups[yaw].WorldPivot,v.groups[pitch].WorldPivot=CFrame.identity,CFrame.identity
	end
end

local function attach(m)
	if m.Name~="AllyBoat" or not m:IsA("Model") or views[m] then return end
	local id=m:GetAttribute("AllyId")
	local template=id and skins:FindFirstChild(id)
	if not template or not m.PrimaryPart or m.Parent~=workspace then return end
	local v={groups={},lights={}}
	views[m]=v
	local folder=Instance.new("Folder")
	folder.Name="Борт_"..id
	local copy=template:Clone()
	for _,part in copy:GetChildren() do
		local key=part:GetAttribute("Group")
		local group=v.groups[key]
		if not group then
			group=Instance.new("Model")
			group.Name,group.Parent=key,folder
			v.groups[key]=group
		end
		part.Parent=group
		if key=="Lantern" then
			local light=Instance.new("PointLight")
			light.Color,light.Range,light.Brightness=Color3.fromRGB(255,195,94),16,2
			light.Parent=part
			table.insert(v.lights,light)
		end
	end
	copy:Destroy()
	for _,group in v.groups do group.WorldPivot=CFrame.identity end
	local exhaust=Instance.new("Attachment")
	exhaust.Position=m:GetAttribute("MotorPivot")
	exhaust.Parent=m.PrimaryPart
	v.smoke=Instance.new("Smoke")
	v.smoke.Color,v.smoke.Size,v.smoke.RiseVelocity=Color3.fromRGB(76,84,98),5,7
	v.smoke.Parent=exhaust
	v.fire=Instance.new("Fire")
	v.fire.Size,v.fire.Heat,v.fire.Parent=7,9,exhaust
	folder.Parent=workspace
	v.folder,v.exhaust=folder,exhaust
end
workspace.ChildAdded:Connect(function(m)
	if m.Name=="AllyBoat" then task.defer(attach,m) end
end)
for _,m in workspace:GetChildren() do attach(m) end

local burstAt={}
event.OnClientEvent:Connect(function(id,p,velocity,gravity,duration,source,key)
	local v=views[source]
	if v and v.spins and v.spins[key] then v.spins[key].untilTime=os.clock()+.18 end
	local gun=guns.byId[id]
	local part=Mount.shell(gun)
	part:PivotTo(CFrame.new(p))
	part.Parent=workspace
	table.insert(shells,{part=part,p=p,v=velocity,g=gravity,duration=duration,t=0})
	require(RS.MuzzleFX).burst(p,velocity.Unit,{scale=.5,smoke=false})
	local sounds=require(RS.GunSounds)
	-- очередь одним куском: следующий кусок не раньше, чем кончится прошлый
	local now=os.clock()
	if not sounds.burst[id] or now>(burstAt[id] or 0) then
		burstAt[id]=now+gun.count*gun.interval+.2
		sounds.play(id,"fire",p)
	end
end)

local ui=Instance.new("ScreenGui")
ui.Name,ui.ResetOnSpawn,ui.Parent="AllyBoats",false,me:WaitForChild("PlayerGui")
local panel=Instance.new("Frame")
panel.AnchorPoint,panel.Position=Vector2.new(1,.5),UDim2.new(1,-12,.5,0)
panel.Size,panel.BackgroundColor3=UDim2.fromOffset(302,298),Color3.fromHex("142E46")
panel.Visible,panel.Parent=false,ui
Instance.new("UICorner",panel)
local function button(parent,x,y,w,label,fn)
	local b=Instance.new("TextButton")
	b.Position,b.Size=UDim2.fromOffset(x,y),UDim2.fromOffset(w,32)
	b.BackgroundColor3=Color3.fromHex("216479")
	b.TextColor3,b.TextSize,b.Font=Color3.fromHex("FFF3CD"),14,Enum.Font.GothamBold
	b.Text,b.Parent=label,parent
	Instance.new("UICorner",b)
	if fn then b.Activated:Connect(fn) else b.AutoButtonColor=false b.BackgroundTransparency=1 end
	return b
end
local expanded=false
local toggle=button(ui,0,0,112,"Катера",function() expanded=not expanded end)
toggle.AnchorPoint,toggle.Position=Vector2.new(1,.5),UDim2.new(1,-12,.5,-173)
toggle.Visible=false
local buttons,rows={},{}
local selected,refresh
local details=Instance.new("Frame")
details.Size,details.BackgroundTransparency,details.Parent=UDim2.fromOffset(302,177),1,panel
details.Position=UDim2.fromOffset(0,85)
local back=button(details,8,0,286,"",function() selected=nil refresh() end)
local mounts={}
for i,key in defs.slots do
	mounts[i]=button(details,8,i*38,286,"",function()
		if selected then event:FireServer(key,selected) end
	end)
end
local help=button(details,5,121,292,"")
help.TextSize,help.TextWrapped=13,true
for i,action in defs.commands do
	buttons[action]=button(panel,10+((i-1)%2)*143,10+math.floor((i-1)/2)*37,138,action,function()
		event:FireServer(action)
	end)
end
for i,id in defs.order do
	local y=85+(i-1)*36
	local row={}
	row.label=button(panel,5,y,132,"",function()
		if (event:GetAttribute(id) or 0)>0 then selected=id refresh() end
	end)
	row.label.TextScaled=true
	local size=Instance.new("UITextSizeConstraint",row.label)
	size.MaxTextSize=14
	row.primary=button(panel,139,y,82,"",function() event:FireServer(row.action,id) end)
	row.extra=button(panel,225,y,68,"",function() event:FireServer(row.second,id) end)
	rows[id]=row
end
local note=button(panel,4,263,294,"")
note.TextSize=12
refresh=function()
	local owner=event:GetAttribute("Captain")==me.UserId
	if selected and (event:GetAttribute(selected) or 0)==0 then selected=nil end
	details.Visible=selected~=nil
	local empty=false
	for name,b in buttons do
		b.Active=owner
		b.BackgroundColor3=if name==event:GetAttribute("Order") then Color3.fromHex("B76A26") else Color3.fromHex("216479")
	end
	for id,row in rows do
		local stars=event:GetAttribute(id) or 0
		local hp=event:GetAttribute(id.."HP")
		local dock=event:GetAttribute(id.."Dock")
		local out=event:GetAttribute(id.."Out")
		local d=defs.byId[id]
		local unarmed=stars>0 and not event:GetAttribute(id.."GunMount") and not event:GetAttribute(id.."GunMount2")
		empty=empty or unarmed
		row.label.Visible=not selected
		row.label.Text=(if unarmed then "○ " else "")..d.title..(if stars>0 then " "..stars.."★"..(if out and hp then " · "..hp else "") else "")
		row.action=if dock then "Руль" elseif stars==0 then "Купить" else "Вывести"
		row.second=if dock then "Турель" else "Улучшить"
		row.primary.Visible=owner or dock==true
		row.extra.Visible=dock==true or owner and stars>0 and stars<5
		row.primary.Text=if dock then "Руль" elseif stars==0 then "За "..d.price elseif hp==0 then "Затонул" elseif out then "В море" else "Вывести"
		row.extra.Text=if dock then "Турель" else "★ "..stars*100
		if selected then row.primary.Visible,row.extra.Visible=false,false end
	end
	if selected then
		local d=defs.byId[selected]
		back.Text="‹  Катера   /   "..d.title
		local dock=event:GetAttribute(selected.."Dock") or not event:GetAttribute(selected.."Out")
		local armed=false
		for i,b in mounts do
			local gun=guns.byId[event:GetAttribute(selected..defs.slots[i])]
			armed=armed or gun~=nil
			b.Visible=i<=d.mounts
			b.Active=owner and dock and (event:GetAttribute(selected.."HP") or 0)>0
			b.Text=(i==1 and "Нос" or "Корма").." · "..(gun and gun.title or "Пусто")
			if b.Active then b.Text..=gun and " · Снять" or " · Из рук" end
		end
		help.Text=if not owner then "Оружие меняет капитан" elseif not dock then "Вызовите катер командой «К борту»"
			else "Возьмите пушку и нажмите на место. «Вулкан» слишком тяжёл."
		note.Text=armed and "Малые и средние палубные пушки" or "Без пушки катер не стреляет."
		return
	end
	if empty then note.Text="○ Без пушки катер не стреляет. Нажмите имя." return end
	note.Text="Имя — пушки  |  Ремонт 2 доски + 1 руда  |  Подъём "..defs.returnPrice
end
if guns.defense.enabled then
	ui.Enabled=false
else
	event.AttributeChanged:Connect(refresh)
	refresh()
end
Input.TouchTapInWorld:Connect(function(position,used)
	if used then return end
	local hum=me.Character and me.Character:FindFirstChildOfClass("Humanoid")
	local seat=hum and hum.SeatPart
	if not seat or seat.Name~="GunnerSeat" or not seat.Parent:GetAttribute("AllyId") then return end
	local ray=workspace.CurrentCamera:ViewportPointToRay(position.X,position.Y)
	local filter=RaycastParams.new()
	filter.FilterDescendantsInstances={seat.Parent,me.Character}
	local hit=workspace:Raycast(ray.Origin,ray.Direction*350,filter)
	if hit then event:FireServer("Огонь",hit.Position) end
end)

local tickAt,fireAt=0,0
local function controls(now)
	local char=me.Character
	local hum=char and char:FindFirstChildOfClass("Humanoid")
	local seat=hum and hum.SeatPart
	if seat and seat.Parent and seat.Parent:GetAttribute("AllyId") then
		toggle.Visible,panel.Visible=false,false
		if now<fireAt then return end
		fireAt=now+.1
		if seat.Name=="DriverSeat" then
			event:FireServer("Ход",Vector3.new(seat.SteerFloat,0,seat.ThrottleFloat))
		elseif Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
			event:FireServer("Огонь",mouse.Hit.Position)
		end
	elseif not guns.defense.enabled and now>=tickAt then
		tickAt=now+.25
		local raft=workspace:FindFirstChild("Raft")
		local helm=raft and defs.helm(raft)
		local root=char and char:FindFirstChild("HumanoidRootPart")
		toggle.Visible=helm~=nil and root~=nil and (helm.Position-root.Position).Magnitude<=15
		panel.Visible=toggle.Visible and expanded
		toggle.Text=if panel.Visible then "Закрыть" else "Катера"
	end
end

Run:BindToRenderStep("AllyBoatVisuals",Enum.RenderPriority.First.Value+1,function(dt)
	controls(os.clock())
	for m,v in views do
		if not m.Parent or not m.PrimaryPart then
			for _,group in v.groups do group:Destroy() end
			v.folder:Destroy()
			v.exhaust:Destroy()
			views[m]=nil
			continue
		end
		weapons(m,v)
		local cf=m.PrimaryPart.CFrame
		for key,group in v.groups do group:PivotTo(cf*(m:GetAttribute(key) or CFrame.identity)) end
		if v.spins then
			for _,spin in v.spins do
				local angle=os.clock()<spin.untilTime and os.clock()*28 or 0
				spin.p.CFrame=cf*(m:GetAttribute(spin.pitch) or CFrame.identity)*spin.axis*CFrame.Angles(0,0,angle)*spin.rel
			end
		end
		local lit=m:GetAttribute("Lanterns")==true
		for _,light in v.lights do
			light.Enabled=lit
			light.Parent.Material=if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
		v.fire.Enabled=m:GetAttribute("Sinking")==true
		v.smoke.Enabled=v.fire.Enabled or m:GetAttribute("Smoke")==true
	end
	for i=#shells,1,-1 do
		local q=shells[i]
		q.t+=dt
		if q.t>=q.duration then q.part:Destroy() table.remove(shells,i) continue end
		local at=guns.arc(q.p,q.v,q.g,q.t)
		q.part:PivotTo(CFrame.lookAt(at,at+q.v-q.g*q.t))
	end
end)
