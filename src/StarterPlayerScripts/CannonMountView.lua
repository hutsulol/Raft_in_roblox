-- Камера и ввод для гнёзд. Отправляем только желаемые углы и состояние спуска.
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local player=game:GetService("Players").LocalPlayer
local Guns=require(RS:WaitForChild("GunDefs"))
local Mount=require(RS:WaitForChild("GunMount"))
local FX=require(script.Parent:WaitForChild("GunEffects"))
local Sounds=require(RS:WaitForChild("GunSounds"))
local ctrl=RS:WaitForChild("CannonControl")
local white,cyan,red=Color3.fromRGB(247,251,255),Color3.fromRGB(65,234,248),Color3.fromRGB(255,97,48)
local function widget(class,parent,pos,width,height,color)
	local w=Instance.new(class)
	w.AnchorPoint,w.Position,w.Size=Vector2.one*.5,pos,UDim2.fromOffset(width,height)
	w.BackgroundColor3,w.BorderSizePixel,w.Parent=color,0,parent
	Instance.new("UICorner",w).CornerRadius=UDim.new(1,0)
	return w
end
local gui=Instance.new("ScreenGui")
gui.Name,gui.DisplayOrder,gui.ResetOnSpawn,gui.IgnoreGuiInset,gui.Enabled="GunSight",45,false,true,false
gui.Parent=player:WaitForChild("PlayerGui")
local center=widget("Frame",gui,UDim2.fromScale(.5,.5),5,5,white)
local ticks={}
for i=1,36 do
	local a=math.rad(i*10)
	local v=widget("Frame",center,UDim2.new(.5,math.sin(a)*26,.5,-math.cos(a)*26),3,6,white)
	v.Rotation=i*10
	ticks[i]=v
end
local mark=widget("TextLabel",center,UDim2.fromScale(.5,.5),40,40,white)
mark.BackgroundTransparency,mark.Text,mark.TextSize,mark.TextColor3=1,"×",36,white
local function button(text,x,y,size,color)
	local b=widget("TextButton",gui,UDim2.fromScale(x,y),size,size,color)
	b.Text,b.Font,b.TextSize,b.TextColor3,b.BackgroundTransparency=text,Enum.Font.GothamBold,23,white,.18
	local stroke=Instance.new("UIStroke")
	stroke.ApplyStrokeMode,stroke.Color,stroke.Thickness,stroke.Parent=Enum.ApplyStrokeMode.Border,white,2,b
	return b
end
local fire=button("",.85,.64,72,red)
local exit=button("",.93,.44,48,Color3.fromRGB(21,46,74))
local kick=button("≈",.075,.42,44,Color3.fromRGB(21,46,74))
-- Знаки рисуем рамками: стрелки в шрифте нет, вместо неё был пустой квадрат.
local Glyph=require(RS:WaitForChild("HudGlyph"))
Glyph.draw(fire,"aim",40,white)
Glyph.draw(exit,"exit",22,white)
-- На компьютере кнопок нет, только короткая подсказка.
local hint=Instance.new("TextLabel")
hint.Name,hint.AnchorPoint,hint.Position,hint.Size="Hint",Vector2.new(.5,1),UDim2.new(.5,0,1,-22),UDim2.fromOffset(300,26)
hint.BackgroundTransparency,hint.Font,hint.TextSize,hint.TextColor3=1,Enum.Font.GothamBold,18,white
hint.Text="ЛКМ — огонь     E — выйти"
local ring=Instance.new("UIStroke")
ring.Thickness,ring.Transparency,ring.Parent=1.5,.35,hint
hint.Parent=gui
local function byDevice()
	local touch=Input.TouchEnabled
	fire.Visible,exit.Visible,kick.Visible,hint.Visible=touch,touch,touch,not touch and Input.MouseEnabled
end
byDevice()
Input:GetPropertyChangedSignal("TouchEnabled"):Connect(byDevice)
local current,d,original,film,held,finger,trigger
local yaw,pitch,goalY,goalP,ready,last,started=0,0,0,0,0,0,0
local cycle,hot=1,false
local lastTouch
local stick=Vector2.zero
local dots={}
for i=1,46 do
	local p=Instance.new("Part")
	p.Name,p.Anchored,p.CanCollide,p.CanQuery,p.CanTouch,p.CastShadow="ArcDot",true,false,false,false,false
	p.Material,p.Color,p.Size,p.Shape=Enum.Material.Neon,cyan,Vector3.one*.36,Enum.PartType.Ball
	dots[i]=p
end

local function arc(pos,dir,sea)
	local params=RaycastParams.new()
	params.FilterDescendantsInstances={current.Parent,player.Character}
	local lastPos,at=pos,nil
	for i=1,30 do
		local t=i*(d.rest and .122 or .108)
		local point=Guns.arc(pos,dir*d.speed,Vector3.yAxis*d.gravity,t)
		if not at then
			local res=workspace:Raycast(lastPos,point-lastPos,params)
			if res then at=res.Position
			elseif point.Y<=sea then at=lastPos:Lerp(point,(lastPos.Y-sea)/(lastPos.Y-point.Y))
			elseif (point-pos).Magnitude>=d.range then at=pos+(point-pos).Unit*d.range end
		end
		local dot=dots[i]
		dot.Position,dot.Parent=point,not at and workspace or nil
		lastPos=point
	end
	for i=31,46 do
		local a=i*math.pi/8
		local dot=dots[i]
		dot.Position=(at or lastPos)+Vector3.new(math.cos(a),.04,math.sin(a))*(d.radius or 3)
		dot.Color,dot.Parent=white,workspace
	end
	return at or lastPos
end
local function reset()
	if not original then return end
	local cam=workspace.CurrentCamera
	cam.CameraType,cam.FieldOfView=original.kind,original.fov
	-- Всегда отпускаем мышь: сохранённое состояние само бывало «заперто», и курсор застревал в центре.
	-- От первого лица её тут же запрёт сама камера.
	Input.MouseBehavior,Input.MouseIconEnabled=Enum.MouseBehavior.Default,true
	for _,p in dots do p.Parent=nil end
	gui.Enabled=false
	current,FX.current,original,film,held,finger,trigger=nil,nil,nil,false,false,nil,nil
	stick=Vector2.zero
	player:SetAttribute("OnTurret",false)
end
local function leave()
	if current and not film then ctrl:FireServer("gunExit") end
	reset()
end
local function send(on)
	if not current or film then return end
	if on and not held and ready-os.clock()>.12 then Sounds.play("Common","empty",current:FindFirstChild("GunTurn") or current.PrimaryPart) end
	held=on
	last=os.clock()
	ctrl:FireServer("gunAim",yaw,pitch,held)
end
local function cycleKick()
	local k=player:GetAttribute("GunCameraKick") or 1
	k=k==1 and .45 or k==0 and 1 or 0
	player:SetAttribute("GunCameraKick",k)
	kick.Text=k==0 and "–" or k==1 and "≈" or "~"
end
kick.Activated:Connect(cycleKick)
exit.Activated:Connect(leave)
fire.InputBegan:Connect(function(i)
	if i.UserInputType==Enum.UserInputType.Touch or i.UserInputType==Enum.UserInputType.MouseButton1 then
		trigger=i
		send(true)
	end
end)
Input.InputBegan:Connect(function(i,gp)
	if not current or film or Input:GetFocusedTextBox() then return end
	local k=i.KeyCode
	if k==Enum.KeyCode.E or k==Enum.KeyCode.Space or k==Enum.KeyCode.ButtonX or k==Enum.KeyCode.ButtonA or k==Enum.KeyCode.ButtonB then
		if os.clock()-started>.16 then leave() end
	elseif k==Enum.KeyCode.V or k==Enum.KeyCode.ButtonY then cycleKick()
	elseif not gp and (i.UserInputType==Enum.UserInputType.MouseButton1 or k==Enum.KeyCode.ButtonR2) then send(true)
	elseif not gp and i.UserInputType==Enum.UserInputType.Touch and i.Position.X>workspace.CurrentCamera.ViewportSize.X*.42 then finger,lastTouch=i,i.Position end
end)
Input.InputEnded:Connect(function(i)
	if i==finger then finger=nil end
	if i==trigger or i.UserInputType==Enum.UserInputType.MouseButton1 or i.KeyCode==Enum.KeyCode.ButtonR2 then trigger=nil send(false) end
	if i.KeyCode==Enum.KeyCode.Thumbstick2 then stick=Vector2.zero end
end)
Input.InputChanged:Connect(function(i)
	if not current or film then return end
	if i.KeyCode==Enum.KeyCode.Thumbstick2 then stick=Vector2.new(i.Position.X,i.Position.Y)
	elseif i==finger or i.UserInputType==Enum.UserInputType.MouseMovement then
		local scale=i==finger and .24 or .14
		local delta=i.Delta
		if i==finger then delta=i.Position-lastTouch lastTouch=i.Position end
		goalY-=delta.X*scale
		goalP-=delta.Y*scale*(d.rest and -1 or 1)
	end
end)
Input.JumpRequest:Connect(function() if current and not film then leave() end end)
Input.WindowFocusReleased:Connect(function() send(false) end)
player.CharacterRemoving:Connect(leave)
ctrl.OnClientEvent:Connect(function(action,m,y,p,remaining)
	if action=="gunReload" then cycle,hot=m,y ready=os.clock()+m return end
	if action=="gunExit" or action=="filmEnd" then
		if (action=="filmEnd")==film then reset() end
		return
	end
	if action~="gunEnter" and action~="film" then return end
	if not m or not m.PrimaryPart then return end
	local cam=workspace.CurrentCamera
	original=original or {kind=cam.CameraType,fov=cam.FieldOfView}
	current,FX.current,d=m,m,Guns.byId[m:GetAttribute("GunId")]
	film,held,started=action=="film",false,os.clock()
	yaw,pitch,goalY,goalP=y or 0,p or 0,y or 0,p or 0
	cycle,hot=math.max(d.reload,remaining or 0),false
	ready=started+(remaining or 0)
	player:SetAttribute("OnTurret",true)
	if not film then Sounds.play("Common","grab",m:FindFirstChild("GunTurn") or m.PrimaryPart) end
	gui.Enabled=not film
	cam.CameraType=Enum.CameraType.Scriptable
	cam.FieldOfView=film and 55 or 64
end)

Run:BindToRenderStep("CannonMountView",Enum.RenderPriority.Camera.Value+2,function(dt)
	if not current then return end
	if not current.Parent or not current.PrimaryPart or not current.Parent.PrimaryPart then reset() return end
	local root=current.PrimaryPart.CFrame
	local now=os.clock()
	local cam=workspace.CurrentCamera
	local scale=math.clamp(tonumber(player:GetAttribute("GunCameraKick")) or 1,0,1)
	if film then
		local t=now-started
		local cf=root*CFrame.Angles(0,math.rad(current:GetAttribute("FilmYaw") or 0),0)
		local side=7.5*math.cos(.76*t)
		local view=cf:PointToWorldSpace(Vector3.new(side,6.6+math.sin(t),8.8+FX.kick*scale))
		cam.CFrame=CFrame.lookAt(view,cf:PointToWorldSpace(Vector3.new(0,d.rest and 8 or 2.5,-11)))
		return
	end
	if Input.MouseEnabled and not Input.TouchEnabled then
		Input.MouseBehavior=Enum.MouseBehavior.LockCenter
		Input.MouseIconEnabled=false
	end
	if stick.Magnitude>.12 then
		goalY-=stick.X*85*dt
		goalP+=stick.Y*55*dt*(d.rest and -1 or 1)
	end
	goalY,goalP=math.clamp(goalY,-d.yaw,d.yaw),math.clamp(goalP,d.low,d.high)
	local k=1-math.exp(-dt*12)
	yaw+=math.clamp((goalY-yaw)*k,-115*dt,115*dt)
	pitch+=math.clamp((goalP-pitch)*k,-115*dt,115*dt)
	if now-last>.055 then send(held) end
	local origin,dir=Mount.pose(root,d,yaw,pitch)
	local aim=origin+dir*80
	if d.gravity>0 then
		local at=arc(origin,dir,current.Parent.PrimaryPart.Position.Y)
		if d.rest then aim=at else aim=origin+dir*math.min(80,(at-origin).Magnitude) end
	end
	local base=root*CFrame.Angles(0,math.rad(yaw),0)
	local eye=base:PointToWorldSpace(Vector3.new(0,6.5,7+scale*FX.kick))
	cam.CFrame=CFrame.lookAt(eye,aim)*CFrame.Angles(.025*FX.kick*scale,0,0)
	local fraction=math.clamp(1-(ready-now)/cycle,0,1)
	for i,tick in ticks do
		tick.BackgroundColor3=i<=fraction*36 and cyan or (hot and red or white)
		tick.BackgroundTransparency=i<=fraction*36 and 0 or .68
	end
	mark.Visible=FX.mark>0
end)
return true
