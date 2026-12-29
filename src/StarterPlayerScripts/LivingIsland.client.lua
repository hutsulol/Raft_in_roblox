-- На клиенте только позы, реквизит и сообщение. У интерфейса нет запроса награды.
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local Http=game:GetService("HttpService")
local player=game:GetService("Players").LocalPlayer
local Island=require(RS:WaitForChild("LivingIsland"))
if not Island.ENABLED then return end
local Theme=require(RS:WaitForChild("UITheme"))
local Pose=require(RS:WaitForChild("LivingPose"))
local motion
local current

local function announce(old,new)
	local gui=Instance.new("ScreenGui")
	gui.Name,gui.ResetOnSpawn,gui.DisplayOrder="QuarryFreed",false,30
	gui.IgnoreGuiInset=true
	gui.Parent=player:WaitForChild("PlayerGui")
	local panel=Theme.panel({parent=gui,name="Income",anchorPoint=Vector2.new(.5,.5),
		position=UDim2.fromScale(.5,.47),size=UDim2.fromOffset(490,256)})
	local scale=Instance.new("UIScale")
	scale.Parent=panel
	local function line(text,y,h,size,accent)
		return Theme.label({parent=panel,text=text,position=UDim2.fromOffset(0,y),size=UDim2.fromOffset(490,h),
			xAlign=Enum.TextXAlignment.Center,textSize=size,wrapped=false,font=Theme.FONT_TITLE,
			textColor=accent and Theme.Accent.top or Theme.TEXT})
	end
	line("ОСТРОВ СВОБОДЕН",10,46,36)
	line(Island.NAME,58,32,26)
	line("Доход в час",98,24,19)
	local amount=line("",123,72,54,true)
	line("Один рабочий стал охранником",207,35,22)
	local t=0
	repeat
		local size=workspace.CurrentCamera.ViewportSize
		local fade=math.min(1,t/.22,(Island.DURATION-t)/.22)
		local hud=gui.Parent:FindFirstChild("RaftHealthHUD")
		local health=hud and hud:FindFirstChildWhichIsA("Frame")
		local bottom=health and health.Visible and health.AbsolutePosition.Y+health.AbsoluteSize.Y or 0
		local factor,y=Island.layout(size.X,size.Y,bottom)
		panel.Position=UDim2.new(.5,0,0,y)
		scale.Scale=factor*math.max(.001,fade)
		amount.Text=("%d   +%d"):format(Island.counter(old,new,t),new-old)
		t+=Run.RenderStepped:Wait()
	until t>=Island.DURATION
	gui:Destroy()
end

local function prop(parent,d)
	local p=Instance.new("Part")
	p.Name,p.Size=d[1],Vector3.new(d[3],d[4],d[5])
	p.Anchored,p.CanCollide,p.CanQuery,p.CanTouch=true,false,false,false
	p.Material,p.Color=Enum.Material.SmoothPlastic,Color3.fromHex(d[2])
	if d[10] then p.Shape=Enum.PartType.Ball end
	p.Transparency,p.Parent=1,parent
	return {p,CFrame.new(d[6],d[7],d[8])*CFrame.Angles(0,0,d[9] or 0)}
end
local function attach(model)
	local scene={model=model,parts={},tools={},words={},flash={},meta=Http:JSONDecode(model.Costumes.Value)}
	for i=1,11 do
		local parts={}
		for _,p in model.Cast[tostring(i)]:GetChildren() do
			local joint=scene.meta[tostring(i)].parts[p.Name]
			table.insert(parts,{p,joint[1],CFrame.new(joint[2],joint[3],joint[4])})
		end
		scene.parts[i]=parts
		if i<=6 or i==11 then
			local p=prop(model,{"Flash","ffbf40",.38,.38,.84,0,0,0,0,true})[1]
			p.Material=Enum.Material.Neon
			scene.flash[i]=p
		end
	end
	for _,d in Pose.props do
		table.insert(scene.tools,prop(model,d))
		if d[1]=="Wheel" then
			local wheel=prop(model,d)
			wheel[1].Name="Wheel2"
			table.insert(scene.tools,wheel)
		end
	end
	return scene
end

local function speak(scene,i,words,head)
	local bubble=scene.words[i]
	if not words then
		if bubble then bubble.Enabled=false end
		return
	end
	if not bubble then
		bubble=Instance.new("BillboardGui")
		bubble.Size=UDim2.fromOffset(220,48)
		bubble.StudsOffset=Vector3.new(0,2.1,0)
		bubble.MaxDistance=65
		bubble.Parent=head
		Theme.label({parent=bubble,name="Words",size=UDim2.fromScale(1,1),xAlign=Enum.TextXAlignment.Center,textSize=18})
		scene.words[i]=bubble
	end
	bubble.Words.Text,bubble.Enabled=words,true
end

local function draw(s)
	local u=math.clamp((os.clock()-s.at)/.2,0,1)
	local base=s.model.Surfaces.Datum.CFrame
	local goods=Pose.goods(s.previous,s.frame,u)
	local seen={}
	for i,a in s.a do
		if a[9] then continue end
		local slot=a[8] and 11 or i
		seen[slot]=true
		local pose,face=Pose.draw(motion,i,a,s.b[i],u,s.previous.free)
		local textures=s.meta[tostring(slot)].faces
		local flash=s.flash[slot]
		if flash then
			flash.Transparency=(a[12]+u*.2<.09) and 0 or 1
			flash.CFrame=base*pose.Rifle*CFrame.new(0,.2,3.2)
		end
		for _,entry in s.parts[slot] do
			local p,key,offset=table.unpack(entry)
			p.CFrame=base*pose[key]*offset
			p.Transparency=0
			if p.Name=="FacePlate" then
				local id=textures[face] or textures.Idle_0
				if p.TextureID~=id then p.TextureID=id end
				speak(s,slot,a[11],p)
			end
		end
		for _,key in {"Stone","Sack","Pick"} do if pose[key] then goods[key]=pose[key] end end
	end
	for i,parts in s.parts do
		if seen[i] then continue end
		for _,entry in parts do entry[1].Transparency=1 end
		if s.words[i] then s.words[i].Enabled=false end
		if s.flash[i] then s.flash[i].Transparency=1 end
	end
	for _,tool in s.tools do
		local p,offset=tool[1],tool[2]
		local cf=goods[p.Name]
		p.Transparency=cf and 0 or 1
		if cf then p.CFrame=base*cf*offset end
	end
end

local function receive(kind,model,frame,cast)
	if kind=="free" then announce(model,frame) return end
	if not model or not model.Parent or not model:FindFirstChild("Cast") then return end
	if not motion then motion=require(RS:WaitForChild("LivingClips"):WaitForChild("WorkerMotion")) end
	if not current or current.model~=model then current=attach(model) end
	local s=current
	s.previous,s.frame=s.frame or frame,frame
	s.a,s.b,s.at=s.b or cast,cast,os.clock()
end
-- Событие появляется только при первой постановке острова.
local function connect(event)
	if event.Name=="LivingUpdate" then event.OnClientEvent:Connect(receive) end
end
local event=RS:FindFirstChild("LivingUpdate")
if event then connect(event) else
	local listener
	listener=RS.ChildAdded:Connect(function(child)
		if child.Name=="LivingUpdate" then listener:Disconnect() connect(child) end
	end)
end
Run.RenderStepped:Connect(function()
	if not current then return end
	if not current.model.Parent then current=nil return end
	if os.clock()-current.at<.5 then draw(current) end
end)
