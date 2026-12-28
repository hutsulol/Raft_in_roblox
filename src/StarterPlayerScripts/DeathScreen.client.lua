-- Afterlife • общий запас жизней, личное возвращение на плот.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Tween = game:GetService("TweenService")
local Run = game:GetService("RunService")
local Actions = game:GetService("ContextActionService")
local player = Players.LocalPlayer
local hud = player:WaitForChild("PlayerGui")
local assets = require(RS:WaitForChild("AfterlifeAssets"))
local remote = RS:WaitForChild("DeathScene")
local action = RS:WaitForChild("DeathSceneAction")

local rgb, pos = Color3.fromHex, UDim2.fromOffset
local white, ice, gold, navy = "FFFFFF","D6F1FF","FFDB58","062449"
local font = Font.new(Font.fromEnum(Enum.Font.Nunito).Family, Enum.FontWeight.Heavy)
local function make(class, parent, props)
	local obj = Instance.new(class)
	for key, val in props do obj[key] = val end
	obj.Parent = parent
	return obj
end
local function animate(obj, speed, props, style)
	Tween:Create(obj, TweenInfo.new(speed,style or Enum.EasingStyle.Quad,Enum.EasingDirection.Out),props):Play()
end
local function paint(o, a, b)
	o.BackgroundColor3 = rgb(white)
	make("UIGradient", o, {Rotation=90, Color=ColorSequence.new(rgb(a),rgb(b))})
end
local function box(parent,x,y,w,h,color,r)
	local f = make("Frame",parent,{Position=pos(x,y), Size=pos(w,h), BorderSizePixel=0,
		BackgroundTransparency=color and 0 or 1, BackgroundColor3=rgb(color or white)})
	if r then make("UICorner",f,{CornerRadius=UDim.new(0,r)}) end
	return f
end
local function text(p,s,x,y,w,h,size,color)
	local t = make("TextLabel",p,{Text=s,FontFace=font,TextSize=size,BackgroundTransparency=1,
		Size=pos(w,h), Position=pos(x,y),TextColor3=rgb(color or white),TextScaled=true})
	make("UITextSizeConstraint",t,{MaxTextSize=math.round(size*1.35), MinTextSize=9})
	return t
end
local function sprite(p,id,cx,cy,w)
	local a=assets.rects[id]
	return make("ImageLabel",p,{Name=id,BackgroundTransparency=1,Image=assets.art,
		AnchorPoint=Vector2.new(.5,.5),Position=pos(cx,cy),Size=pos(w,w*a[4]/a[3]),
		ImageRectOffset=Vector2.new(a[1],a[2]), ImageRectSize=Vector2.new(a[3],a[4])})
end
local gui = make("ScreenGui",hud,{Name="DeathScreenGui",IgnoreGuiInset=true,ResetOnSpawn=false,
	ZIndexBehavior=Enum.ZIndexBehavior.Sibling,DisplayOrder=12000})
gui:SetAttribute("KeepEnabled",true)
local soundService=game:GetService("SoundService")
local bank=make("Sound",soundService,{Name="Afterlife",SoundId=assets.audio,Volume=.88,PlaybackRegionsEnabled=true})
task.spawn(function()
	pcall(function() game:GetService("ContentProvider"):PreloadAsync({bank,assets.art}) end)
end)
local playing
local function stopSound()
	if playing then
		local old=playing
		playing=nil
		animate(old,.045,{Volume=0})
		game:GetService("Debris"):AddItem(old,.05)
	end
end
local function cue(which)
	stopSound()
	local span=assets.cues[which]
	local s=bank:Clone()
	playing=s
	s.Name="Afterlife_"..which
	s.PlaybackRegion=NumberRange.new(span[1],span[2])
	s.Parent=soundService
	task.spawn(function()
		local limit=os.clock()+.55
		while playing==s and not s.IsLoaded and os.clock()<limit do task.wait() end
		if playing~=s then return end
		if s.IsLoaded then
			s.TimePosition=span[1]
			s:Play()
			task.wait(span[2]-span[1])
		end
		if playing==s then stopSound() end
	end)
end

local panel, scale, overlay, blur, toast, state, timer, progress, data
local hidden={}
local fade
local function block()
	if overlay then return end
	overlay=make("TextButton",gui,{Name="OceanShade",Text="",Modal=true,AutoButtonColor=false,
		Size=UDim2.fromScale(1,1),BorderSizePixel=0, BackgroundColor3=rgb("061D3D"),BackgroundTransparency=1})

	blur=make("BlurEffect",game:GetService("Lighting"),{Name="AfterlifeBlur",Size=0})
	animate(blur,.22,{Size=10})
	for _,other in hud:GetChildren() do
		if other:IsA("ScreenGui") and other.Enabled and other~=gui and not other:GetAttribute("KeepEnabled")
			and other.Name~="TouchGui" and other.Name~="ControlGui" then
			hidden[other]=true
			other.Enabled=false
		end
	end
	_G.DeathScreenGui=gui
	gui:SetAttribute("Blocking",true)
	Actions:BindActionAtPriority("AfterlifeMovement",function() return Enum.ContextActionResult.Sink end,
		false,3500,table.unpack(Enum.PlayerActions:GetEnumItems()))
end
local function clearPanel()
	if panel then panel:Destroy() end
	panel,scale,progress,timer=nil,nil,nil,nil
end
local function close()
	clearPanel()
	state,data=nil,nil
	if not overlay then return end
	_G.DeathScreenGui=nil
	gui:SetAttribute("Blocking",false)
	Actions:UnbindAction("AfterlifeMovement")
	fade=nil
	overlay:Destroy()
	overlay=nil
	animate(blur,.14,{Size=0})
	game:GetService("Debris"):AddItem(blur,.15)
	for g in hidden do if g.Parent==hud then g.Enabled=true end end
	table.clear(hidden)
end

local function fit()
	if not panel then return end
	local size=gui.AbsoluteSize
	scale.Scale=math.min(1.16,size.X/(panel.Size.X.Offset+32),size.Y/(panel.Size.Y.Offset+124))
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
local function screen(mode,w,h)
	local entering=not overlay
	clearPanel()
	if toast then toast:Destroy() toast=nil end
	block()
	state=mode
	if fade then fade:Cancel() end
	fade=Tween:Create(overlay,TweenInfo.new(entering and .17 or .08),{BackgroundTransparency=(mode=="lobby" or mode=="failed") and .22 or .48})
	fade:Play()
	panel=box(overlay,0,0,w,h)
	panel.Name=mode
	panel.AnchorPoint=Vector2.new(.5,.5)
	local offset=(mode=="lobby" or mode=="failed") and 0 or 36
	scale=make("UIScale",panel,{})
	fit()
	panel.Position=UDim2.new(.5,0,.5,(offset+14)*scale.Scale)
	animate(panel,.2,{Position=UDim2.new(.5,0,.5,offset*scale.Scale)})
	if offset==0 then return end
	box(panel,0,6,w,h,"03182E",32)
	box(panel,0,0,w,h,navy,32)
	paint(box(panel,5,5,w-10,h-10,white,27),"90E4FF","1663AE")
	local enamel=box(panel,9,10,w-18,h-22,white,24)
	paint(enamel,mode=="revive" and "168AB1" or "2B84D4","113F7D")
	for _,x in {30,w-30} do
		for _,y in {32,h-34} do
			box(panel,x-6,y-5,12,12,navy,6)
			paint(box(panel,x-4,y-4,9,9,white,5),"FFF1AB","FFA31B")
			box(panel,x-2,y-2,3,3,white,2)
		end
	end
	if mode=="revive" then sprite(panel,"Full",w/2,-10,122)
	else sprite(panel,"Pirate",w/2,-13,245) end
end
local function title(s,size,y)
	local w=panel.Size.X.Offset
	text(panel,s,13,y+4,w-26,74,size,navy)
	text(panel,s,13,y,w-26,74,size)
end
local function caption(s,width)
	local c=panel.Size.X.Offset/2
	text(panel,s,c-width/2,129,width,36,23,gold)
	for _,dir in {-1,1} do
		local x=c+dir*(width/2+12)
		box(panel,x-4,143,8,8,gold,1).Rotation=45
		local stripe=box(panel,x+dir*34-21,146,42,3,gold,2)
		make("UIGradient",stripe,{Rotation=dir==1 and 0 or 180,Transparency=NumberSequence.new(.2,1)})
	end
end
local function hearts(parent,n,rem,c,y,tiny,animateLoss)
	if n>7 then
		sprite(parent,"Full",c-(tiny and 32 or 70),y,tiny and 30 or 65)
		text(parent,rem.." / "..n,c-(tiny and 10 or 23),y-18,tiny and 71 or 135,36,tiny and 18 or 30)
		return
	end
	local size=tiny and math.min(30,math.floor(142/n)-3) or (n<=3 and 80 or n<=5 and 70 or 56)
	local stride=size+(tiny and 3 or n<=3 and 16 or 9)
	for i=1,n do
		local x=c+(i-(n+1)*.5)*stride
		sprite(parent,i<=rem and "Full" or i==rem+1 and "Cracked" or "Empty",x,y,size)
		if animateLoss and i==rem+1 then
			local old=sprite(parent,"Full",x,y,size)
			task.delay(.28,function()
				if not old:IsDescendantOf(gui) then return end
				animate(old,.36,{ImageTransparency=1,Size=pos(size*1.22,size*1.13),Rotation=-8})
			end)
		end
	end
end
local function button(s,x,y,w,main,cb)
	local host=box(panel,x,y,w,64,navy,16)
	box(host,3,3,w-6,58,main and "BA620B" or "123E71",13)
	box(host,3,3,w-6,52,main and "FFF3AC" or "73B6EE",13)
	paint(box(host,4,6,w-8,49,white,11),main and "FFE366" or "3D87CA",main and "FFB42D" or "2566AB")
	text(host,s,7,2,w-14,54,23,main and "5B330D" or white)
	local target=make("TextButton",host,{Text="",Name="Action",BackgroundTransparency=1,Size=UDim2.fromScale(1,1)})
	local at=host.Position
	target.MouseEnter:Connect(function() animate(host,.1,{Position=at-pos(0,2)}) end)
	target.MouseLeave:Connect(function() animate(host,.1,{Position=at}) end)
	target.Activated:Connect(cb)
end
local function note(d)
	if toast then toast:Destroy() end
	local t=box(gui,0,0,453,104,navy,22)
	toast=t
	t.Name="Teammate"
	local factor=math.min(1,gui.AbsoluteSize.X/540,gui.AbsoluteSize.Y/570)
	make("UIScale",t,{Scale=factor})
	t.AnchorPoint=Vector2.new(1,0)
	t.Position=UDim2.new(1,50,0,148*factor)
	animate(t,.2,{Position=UDim2.new(1,-24,0,148*factor)})
	paint(box(t,3,3,447,98,white,19),"55B5F8","2261AA")
	paint(box(t,5,6,443,93,white,17),"1A589C","10396F")
	sprite(t,"Pirate",45,51,135)
	local name=#d.who>13 and d.who:sub(1,12).."…" or d.who
	text(t,"@"..name.." потерял жизнь",111,11,330,38,24).TextXAlignment=Enum.TextXAlignment.Left
	text(t,"Жизни команды",111,49,167,38,20,ice).TextXAlignment=Enum.TextXAlignment.Left
	hearts(t,d.livesTotal,d.livesBefore-1,361,68,true,true)
	cue("mate")
	task.delay(2.6,function() if toast==t then t:Destroy() toast=nil end end)
end
local function loss(d,quiet)
	screen("loss",544,366)
	title("Вы погибли",54,d.source and 34 or 53)
	if d.source then text(panel,"Причина гибели — "..d.source,12,99,520,30,20,ice) end
	local rem=d.livesBefore-1
	caption(rem==1 and "Последняя жизнь команды" or "Жизни команды",rem==1 and 334 or 208)
	hearts(panel,d.livesTotal,rem,272,211,false,true)
	timer=text(panel,"",104,265,336,36,22,ice)
	box(panel,104,310,336,15,"458AD1",8)
	box(panel,104,308,336,15,navy,8)
	progress=box(panel,107,311,0,9,white,5)
	paint(progress,"FFF295","FFBB25")
	if not quiet then cue(rem==1 and "last" or "loss") end
end
local function leave()
	action:FireServer("decline",data.generation)
end
local function finish(confirm,first)
	local offer=data.price~=nil
	screen(confirm and "confirm" or "over",600,confirm and 342 or 394)
	if confirm then
		title("Завершить забег?",44,58)
		text(panel,"Вся команда вернётся в лобби.",12,129,576,38,24,ice)
		button("Назад",44,196,200,true,function() finish(false,false) end)
		button("Всем в лобби",260,196,296,false,leave)
	else
		local cause=data.who==player.Name and data.source
		title(offer and "Жизни закончились" or "Забег окончен",offer and 44 or 49,cause and 34 or 55)
		if cause then text(panel,"Причина гибели — "..cause,12,99,576,30,20,ice) end
		text(panel,offer and "Ещё одна жизнь для всей команды" or "У команды не осталось жизней",15,128,570,38,24,ice)
		hearts(panel,data.livesTotal,0,300,207,false,first)
		if offer then
			button("+1 жизнь за "..data.price.." Robux",33,260,307,true,function()
				if data.buying then return end
				data.buying=true
				action:FireServer("buy",data.generation)
			end)
			button("Всем в лобби",351,260,216,false,function() finish(true,false) end)
		else
			button("Всем в лобби",149,260,302,true,leave)
		end
	end
	timer=text(panel,"",20,confirm and 271 or 333,560,34,19,ice)
	if first then cue(offer and "offer" or "end") end
end
local function lobby(d)
	stopSound()
	screen(d.scene,600,280)
	sprite(panel,"Raft",300,65,112)
	if d.scene=="lobby" then
		title("Возвращаемся в лобби",40,126)
	elseif d.studio then
		title("Забег окончен",40,104)
		text(panel,"В Studio переход в лобби недоступен",0,169,600,40,22,ice)
		button("Закрыть",160,220,280,true,close)
	else
		title("Переход не удался",40,118)
		local host=panel
		task.delay(1.05,function()
			if host==panel then
				button("Повторить",160,206,280,true,function() action:FireServer("retry",d.generation) end)
			end
		end)
	end
end

Run.RenderStepped:Connect(function()
	if not state then return end
	local now=workspace:GetServerTimeNow()
	if state=="loss" then
		local char=player.Character
		local hum=char and char:FindFirstChildOfClass("Humanoid")
		if char and hum and hum.Health>0 and char:FindFirstChild("HumanoidRootPart")
			and (char~=data.previous or now>=data.respawnAt) then
			close()
			return
		end
		local left=math.max(0,data.respawnAt-now)
		timer.Text=left>0 and "На плот через "..math.ceil(left).." с" or "Возвращаемся на плот…"
		progress.Size=pos(330*math.clamp(1-left/math.max(.1,Players.RespawnTime),0,1),9)
	elseif state=="over" or state=="confirm" then
		timer.Text="До итогов  ·  "..math.max(0,math.ceil(data.deadline-now)).." с"
	end
end)
remote.OnClientEvent:Connect(function(d)
	if d.scene=="results" then close() return end
	if d.scene=="cancel" then
		if data and data.generation==d.generation then data.buying=false end
		return
	end
	if d.scene=="death" and d.livesBefore>1 then
		if state=="lobby" or state=="failed" or state=="over" or state=="confirm" then return end
		if d.who~=player.Name then
			if state=="loss" then
				d.previous,d.respawnAt,d.source=data.previous,data.respawnAt,data.source
			elseif not state then note(d) return
			else return end
		else
			d.previous=player.Character
		end
		data=d
		loss(d,d.who~=player.Name)
	elseif d.scene=="death" then
		if data and data.generation==d.generation and (state=="confirm" or state=="over") then return end
		data=d
		finish(false,true)
	elseif d.scene=="revive" then
		data=d
		screen("revive",544,249)
		title("Забег продолжается!",41,52)
		caption("+1 жизнь команде",242)
		text(panel,"Возвращаемся на плот",12,176,520,36,22,ice)
		cue("revive")
		task.delay(1.85,function() if data==d then close() end end)
	elseif d.scene=="lobby" or d.scene=="failed" then
		data=d
		lobby(d)
	end
end)
action:FireServer("ready")