local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local me=game:GetService("Players").LocalPlayer
local mouse=me:GetMouse()
local defs=require(RS:WaitForChild("AllyBoatDefs"))
local guns=require(RS:WaitForChild("GunDefs"))
local skins=RS:WaitForChild("AllyBoatVisuals")
local event=RS:WaitForChild("AllyBoats")
local views,shells={},{}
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

event.OnClientEvent:Connect(function(id,p,velocity,gravity,duration)
	local gun=guns.byId[defs.byId[id].gun]
	local part=Instance.new("Part")
	part.Name="Трасса"
	part.Material,part.Color=Enum.Material.Neon,Color3.fromHex(("%06x"):format(gun.tint))
	part.Anchored,part.CanCollide,part.CanQuery,part.CanTouch=true,false,false,false
	part.Size=if id=="Raskat" then Vector3.one*.91 else Vector3.new(.15,.15,2.4)
	if id=="Raskat" then part.Shape=Enum.PartType.Ball end
	part.CFrame,part.Parent=CFrame.new(p),workspace
	table.insert(shells,{part=part,p=p,v=velocity,g=gravity,duration=duration,t=0})
	require(RS.MuzzleFX).burst(p,velocity.Unit,{scale=.5,smoke=false})
	require(RS.CombatSounds).play(gun.sound,p)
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
for i,action in defs.commands do
	buttons[action]=button(panel,10+((i-1)%2)*143,10+math.floor((i-1)/2)*37,138,action,function()
		event:FireServer(action)
	end)
end
for i,id in defs.order do
	local y=85+(i-1)*36
	local row={}
	row.label=button(panel,5,y,132,"")
	row.primary=button(panel,139,y,82,"",function() event:FireServer(row.action,id) end)
	row.extra=button(panel,225,y,68,"",function() event:FireServer(row.second,id) end)
	rows[id]=row
end
local note=button(panel,4,263,294,"")
note.TextSize=12
local function refresh()
	local owner=event:GetAttribute("Captain")==me.UserId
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
		row.label.Text=d.title..(if stars>0 then " "..stars.."★"..(if out and hp then " · "..hp else "") else "")
		row.action=if dock then "Руль" elseif stars==0 then "Купить" else "Вывести"
		row.second=if dock then "Турель" else "Улучшить"
		row.primary.Visible=owner or dock==true
		row.extra.Visible=dock==true or owner and stars>0 and stars<5
		row.primary.Text=if dock then "Руль" elseif stars==0 then "За "..d.price elseif hp==0 then "Затонул" elseif out then "В море" else "Вывести"
		row.extra.Text=if dock then "Турель" else "★ "..stars*100
	end
	note.Text="Ремонт · 2 доски + 1 руда  |  Подъём · "..defs.returnPrice
end
event.AttributeChanged:Connect(refresh)
refresh()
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
	elseif now>=tickAt then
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
			v.folder:Destroy()
			v.exhaust:Destroy()
			views[m]=nil
			continue
		end
		local cf=m.PrimaryPart.CFrame
		for key,group in v.groups do group:PivotTo(cf*(m:GetAttribute(key) or CFrame.identity)) end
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
		q.part.CFrame=CFrame.lookAt(at,at+q.v-q.g*q.t)
	end
end)
