-- Панель молотка. В режим стройки передаём только подтверждённую деталь.
local RS=game:GetService("ReplicatedStorage")
local UIS=game:GetService("UserInputService")
local CAS=game:GetService("ContextActionService")
local Run=game:GetService("RunService")
local Tween=game:GetService("TweenService")
local ModelIcon=require(RS:WaitForChild("ModelIcon"))
local HudScale=require(RS:WaitForChild("HudScale"))
local resourceName=require(RS:WaitForChild("ResourceNamesRu"))
local art=require(RS:WaitForChild("IronArt"))
local rgb,xy=Color3.fromHex,UDim2.fromOffset
local ink,white,gold="103965","FFFFFF","FFDA62"
local RECIPE_KEY=Enum.KeyCode.B
local body=Font.new(Font.fromEnum(Enum.Font.Nunito).Family,Enum.FontWeight.Bold)
local bold=Font.new(body.Family,Enum.FontWeight.Heavy)
local function new(kind,parent,props)
	local o=Instance.new(kind)
	for k,v in props do o[k]=v end
	o.Parent=parent
	return o
end
local function rect(p,name,x,y,w,h,color,r,kind)
	local b=new(kind or "Frame",p,{Name=name,Position=xy(x,y),Size=xy(w,h),BorderSizePixel=0,
		BackgroundColor3=rgb(color or white),BackgroundTransparency=color and 0 or 1})
	if kind=="TextButton" then b.Text="" b.AutoButtonColor=false end
	if r then new("UICorner",b,{CornerRadius=UDim.new(0,r)}) end
	return b
end
local function edge(o,col,weight)
	return new("UIStroke",o,{Color=rgb(col),Thickness=weight,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})
end
local function gradient(o,a,b)
	return new("UIGradient",o,{Color=ColorSequence.new(rgb(a),rgb(b)),Rotation=90})
end
local function text(p,s,x,y,w,h,size,color,align,light)
	local l=new("TextLabel",p,{Name="Label",Text=s,FontFace=light and body or bold,TextScaled=true,
		TextColor3=rgb(color or white),Position=xy(x,y),Size=xy(w,h),BackgroundTransparency=1,
		TextXAlignment=align or Enum.TextXAlignment.Center})
	new("UITextSizeConstraint",l,{MaxTextSize=math.round(size*1.25),MinTextSize=9})
	return l
end
local function ease(o,props)
	Tween:Create(o,TweenInfo.new(.13,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),props):Play()
end
local function drawItem(p,item,template)
	local model=template(item)
	if model and ModelIcon.take(p,model) then return end
	if item.icon and item.icon~="" then
		new("ImageLabel",p,{BackgroundTransparency=1,Image=item.icon,ScaleType=Enum.ScaleType.Fit,Size=UDim2.fromScale(1,1)})
	else
		text(p,item.name,0,0,p.Size.X.Offset,p.Size.Y.Offset,13,ink)
	end
end

local TILE,GAP=76,14
local PITCH=TILE+GAP
local COLUMN=PITCH+GAP
local CARD_W,CARD_H=269,324
local function slot(parent,x,y,item,template)
	local b=rect(parent,item.id,x,y,TILE,TILE,white,13,"TextButton")
	local rim=edge(b,"215B98",2)
	local grad=gradient(b,"AEDCFA","6DACE6")
	local holder=rect(b,"Art",5,5,TILE-10,TILE-10)
	drawItem(holder,item,template)
	if item.id=="reinforce" then
		local up=rect(b,"Upgrade",TILE-24,TILE-25,23,23,"176842",7)
		edge(up,"ADF7AF",1.5)
		text(up,"+",0,-1,23,23,21)
	end
	return b,function(active)
		grad.Color=active and ColorSequence.new(rgb("FFF1A4"),rgb("FFBB39"))
			or ColorSequence.new(rgb("B1DDFC"),rgb("6CABE4"))
		rim.Color=rgb(active and "FFF1BE" or "235E9C")
		rim.Thickness=active and 3 or 2
	end
end

local Menu={}
function Menu.mount(gui,opts)
	local groups=opts.groups
	local phone=HudScale.isPhone() or (UIS.TouchEnabled and not UIS.MouseEnabled)
	local active,selected,preview=1,opts.item,nil
	local groupIndex=1
	local pad,open=false,false
	local pg=gui.Parent
	local function blocked()
		local death=pg:FindFirstChild("DeathScreenGui")
		return not gui.Enabled or (death and death:GetAttribute("Blocking"))
			or (_G.IsInventoryOpen and _G.IsInventoryOpen())
			or (_G.PhoneScreenGui and _G.PhoneScreenGui.Enabled)
			or (_G.QuestMenuScreenGui and _G.QuestMenuScreenGui.Enabled)
			or (_G.MapMenuScreenGui and _G.MapMenuScreenGui.Enabled)
	end
	local listeners,counts,rows,choices,icons={},{},{},{},{}
	local function listen(sig,fn) table.insert(listeners,sig:Connect(fn)) end
	local api={}
	local hint=rect(gui,"Controls",0,0,275,32,ink,10)
	hint.BackgroundTransparency=.22
	hint.AnchorPoint=Vector2.new(.5,1)
	local help=text(hint,"",10,0,255,32,16)
	local chips=rect(gui,"Cost",0,0,200,66)
	chips.AnchorPoint=Vector2.new(.5,0)
	local toast=rect(gui,"Notice",0,0,480,38,ink,12)
	toast.ZIndex=3
	toast.AnchorPoint=Vector2.new(.5,0)
	toast.Position=UDim2.fromScale(.5,.2)
	local message=text(toast,"",12,0,456,38,18)
	toast.Visible=false
	local shade=rect(gui,"Picker",0,0,0,0,"041E42",nil,"TextButton")
	shade.Size=UDim2.fromScale(1,1)
	shade.Visible=false
	shade.Modal=true
	shade.Selectable=false
	shade.BackgroundTransparency=.84
	local longest=0
	for _,group in groups do longest=math.max(longest,#group.items) end
	local width=CARD_W+COLUMN+longest*PITCH
	local center=CARD_W+COLUMN/2
	local root=rect(shade,"Recipe",0,0,width,CARD_H)
	root.AnchorPoint=Vector2.new(center/width,.5)
	local scale=new("UIScale",root,{})
	local small=new("UIScale",chips,{})
	local helpScale=new("UIScale",hint,{})
	local toastScale=new("UIScale",toast,{})
	-- Общий контур за обеими заливками. Ряд заходит до середины колонки,
	-- поэтому в месте стыка нет вертикальной обводки и двух скруглений.
	local outline=rect(root,"Outline",-4,-4,CARD_W+COLUMN+8,CARD_H+8,ink,22)
	local card=rect(root,"Card",0,0,CARD_W+COLUMN,CARD_H,white,18)
	card.ZIndex=2
	gradient(card,"439CE8","235EA8")
	local rail=rect(card,"Categories",CARD_W,0,COLUMN,CARD_H,white,18)
	local function railFill(frame,y,h)
		local top,bottom=rgb("3079BC"),rgb("1B4D86")
		local grad=frame:FindFirstChildOfClass("UIGradient") or new("UIGradient",frame,{Rotation=90})
		grad.Color=ColorSequence.new(top:Lerp(bottom,y/CARD_H),top:Lerp(bottom,(y+h)/CARD_H))
	end
	railFill(rail,0,CARD_H)
	local hero=rect(card,"Preview",77,3,115,90)
	local name=text(card,"",10,90,249,32,25)
	local line=rect(card,"Rule",22,126,226,2,"B4E5FF",1)
	line.BackgroundTransparency=.4
	local description=text(card,"",21,133,227,42,18,"E2F3FF",Enum.TextXAlignment.Left,true)
	description.TextWrapped=true
	description.TextYAlignment=Enum.TextYAlignment.Top
	local costs=rect(card,"Resources",16,178,237,136)
	local button,phoneSlot,rotate
	local rest=UDim2.fromScale(.5,.5)
	local function fit()
		local v=gui.AbsoluteSize
		local fitX=(v.X-36)/width
		scale.Scale=math.max(.1,math.min(fitX,v.Y*.74/CARD_H,1.18))
		-- Колонка не прыгает при смене ряда. Справа всегда помещаются все пять стен.
		rest=UDim2.new(0,math.min(v.X/2,v.X-18-(width-center)*scale.Scale),.5,0)
		root.Position=rest
		local ui=math.clamp(math.min(v.X/1050,v.Y/680),.68,1.15)
		small.Scale=ui
		toastScale.Scale=ui
		helpScale.Scale=ui
		-- Хотбар занимает до 126 пикселей с отступом снизу и уменьшается на низких экранах.
		local aboveHotbar=math.clamp(math.round(v.Y*.2),86,142)
		hint.Position=UDim2.new(.5,0,1,-math.max(aboveHotbar,math.floor(v.Y*.15)))
	end
	listen(gui:GetPropertyChangedSignal("AbsoluteSize"),fit)
	fit()
	local function update()
		for _,c in counts do
			local have=opts.count(c.key,c.item)
			c.label.Text=have.." / "..c.need
			c.label.TextColor3=rgb(have>=c.need and "CEFFA7" or "FFB6A9")
		end
	end
	local function costIcons(item,details)
		local host=details and costs or chips
		host:ClearAllChildren()
		table.clear(counts)
		local prices=opts.costs(item)
		local keys={}
		for k in prices do table.insert(keys,k) end
		local order={Log=1,Plastic=2,Rope=3,Leaves=4}
		table.sort(keys,function(a,b) return (order[a] or 9)<(order[b] or 9) end)
		if not details then host.Size=xy(#keys*70-6,64) end
		for i,k in keys do
			local box=details and rect(host,k,0,(i-1)*47,237,42,"103E78",9)
				or rect(host,k,(i-1)*70,0,64,64,"092D55",12)
			box.BackgroundTransparency=details and .44 or .28
			local id=opts.icon(k)
			local img=rect(box,"Resource",details and 6 or 14,3,36,36,nil,nil,"ImageLabel")
			img.ScaleType=Enum.ScaleType.Fit
			if id~="" then img.ImageContent=art(id)
			elseif not details then text(box,resourceName(k),2,3,60,35,13) end
			if details then
				text(box,item.tool and item.name or resourceName(k),51,0,105,42,19,white,Enum.TextXAlignment.Left,true)
			end
			local label=details and text(box,"",151,0,76,42,21,white,Enum.TextXAlignment.Right)
				or text(box,"",3,37,58,24,17)
			table.insert(counts,{label=label,key=k,need=prices[k],item=item})
		end
		update()
	end
	local function showHUD()
		chips.Visible=true
		hint.Visible=not phone
		if button then button.Visible=true phoneSlot.Visible=true end
		local canTurn=selected.id=="stairs" or selected.island==true
		if rotate then rotate.Visible=canTurn end
		local gamepad=UIS:GetLastInputType().Name:match("Gamepad")~=nil
		help.Text=(gamepad and "LT  ·  Выбрать деталь" or RECIPE_KEY.Name.."  ·  Рецепты")
			..(canTurn and (gamepad and "     Y  ·  Повернуть" or "     R  ·  Повернуть") or "")
		hint.Size=xy(canTurn and 362 or 240,32)
		help.Size=UDim2.new(1,-20,1,0)
		costIcons(selected,false)
	end
	local function inspect(row,item)
		if item==preview then return end
		active,preview=row,item
		for i,r in rows do
			r.bar.Visible=i==row
			r.border.Visible=i==row
			r.mark(i==row)
			for _,v in choices[i] do v.mark(v.item==item) end
		end
		for k,v in icons do v.Visible=k==item end
		if not icons[item] then
			local o=rect(hero,item.id,0,0,115,90)
			icons[item]=o
			drawItem(o,item,opts.template)
			o.Position=xy(0,5)
			ease(o,{Position=xy(0,0)})
		end
		name.Text=item.name
		description.Text=opts.hints[item.id] or groups[row].name
		costIcons(item,true)
	end
	local function selectItem(row,item)
		groupIndex,selected=row,item
		opts.pick(item)
	end
	local function dismiss(commit)
		if not open then return end
		open=false
		shade.Visible=false
		local item=commit and preview
		if item and not item.tool then selectItem(active,item) end
		preview=nil
		opts.open(false)
		showHUD()
		-- Смена тула закрывает панель вместе с молотком.
		if item and item.tool then opts.equip(item) end
	end
	local function reveal(gamepad)
		if open or blocked() or UIS:GetFocusedTextBox() then return end
		open,pad=true,gamepad
		opts.open(true)
		shade.Visible=true
		hint.Visible=false
		chips.Visible=false
		if button then button.Visible=false phoneSlot.Visible=false rotate.Visible=false end
		inspect(groupIndex,selected)
		api.highlightTabs()
		root.Position=rest-xy(8,0)
		ease(root,{Position=rest})
	end
	local function addRow(i,group)
		local category,mark=slot(rail,GAP,0,group.items[1],opts.template)
		category.ZIndex=2
		if group.hidden~=nil then
			local caption=rect(category,"Title",0,TILE-21,TILE,21,ink,7)
			text(caption,group.name,2,0,TILE-4,21,13)
			category.Art.Size=xy(TILE-10,TILE-28)
		end
		local span=COLUMN/2+#group.items*PITCH
		local border=rect(outline,group.name,center,0,span+8,0,ink,22)
		local bar=rect(rail,group.name,COLUMN/2,0,span,0,white,18)
		border.Visible=false
		bar.Visible=false
		rows[i]={bar=bar,border=border,mark=mark,category=category}
		choices[i]={}
		local function hover()
			if active~=i then inspect(i,group.items[1]) end
		end
		category.MouseEnter:Connect(function() if open and not pad and not phone then hover() end end)
		category.Activated:Connect(hover)
		for j,item in group.items do
			local b,highlight=slot(bar,COLUMN/2+(j-1)*PITCH,0,item,opts.template)
			table.insert(choices[i],{item=item,mark=highlight,art=b.Art})
			b.MouseEnter:Connect(function() if open and not pad and not phone then inspect(i,item) end end)
			b.Activated:Connect(function()
				if not open then return end
				inspect(i,item)
				dismiss(true)
			end)
		end
	end
	function api.highlightTabs()
		if not open then return end
		for i,group in groups do
			if not group.fresh then continue end
			group.fresh=false
			local ring=rect(rows[i].category,"Glow",0,0,TILE,TILE,nil,13)
			local glow=edge(ring,gold,5)
			local fade=Tween:Create(glow,TweenInfo.new(1.6),{Transparency=1})
			fade.Completed:Once(function() ring:Destroy() end)
			fade:Play()
			if not group.announced then api.toast("Новая вкладка: "..group.name) end
		end
	end
	function api.refreshTabs()
		local count=0
		for _,group in groups do if not group.hidden then count+=1 end end
		local rowH=CARD_H/count
		local size=math.min(TILE,rowH-10)
		local inset=(rowH-size)/2
		local function fitSlot(button,x,y)
			local s=button:FindFirstChildOfClass("UIScale") or new("UIScale",button,{})
			s.Scale=size/TILE
			button.Position=xy(x+(TILE-size)/2,y+inset)
		end
		local y=0
		for i,group in groups do
			if group.hidden then continue end
			if not rows[i] then addRow(i,group) end
			local r=rows[i]
			fitSlot(r.category,GAP,y)
			r.bar.Position=xy(COLUMN/2,y)
			r.bar.Size=xy(r.bar.Size.X.Offset,rowH)
			r.border.Position=xy(center,y)
			r.border.Size=xy(r.border.Size.X.Offset,rowH+8)
			railFill(r.bar,y,rowH)
			for j,v in choices[i] do fitSlot(v.art.Parent,COLUMN/2+(j-1)*PITCH,0) end
			y+=rowH
		end
		api.highlightTabs()
	end
	api.refreshTabs()
	shade.Activated:Connect(function() dismiss(false) end)
	local function cycle(delta)
		local row=open and active or groupIndex
		local items=groups[row].items
		local item=items[((table.find(items,preview or selected) or 1)-1+delta)%#items+1]
		if open then inspect(row,item) else selectItem(row,item) showHUD() end
	end
	local function input(_,phase,key)
		if blocked() or UIS:GetFocusedTextBox() then return Enum.ContextActionResult.Pass end
		local code=key.KeyCode
		if code==RECIPE_KEY then
			if phase==Enum.UserInputState.Begin then
				if open then dismiss(true) else reveal(false) end
			end
		elseif code==Enum.KeyCode.ButtonL2 then
			if phase==Enum.UserInputState.Begin then reveal(true)
			elseif pad and phase==Enum.UserInputState.End then dismiss(true)
			elseif pad and phase==Enum.UserInputState.Cancel then dismiss(false) end
		elseif not open then return Enum.ContextActionResult.Pass
		elseif phase==Enum.UserInputState.Begin then
			local n=code.Value-Enum.KeyCode.Zero.Value
			if code==Enum.KeyCode.ButtonB then dismiss(false)
			elseif code==Enum.KeyCode.ButtonA then dismiss(true)
			elseif code==Enum.KeyCode.Q or code==Enum.KeyCode.E or code==Enum.KeyCode.DPadUp or code==Enum.KeyCode.DPadDown then
				local dir=(code==Enum.KeyCode.Q or code==Enum.KeyCode.DPadUp) and -1 or 1
				local row=active
				repeat row=(row-1+dir)%#groups+1 until rows[row]
				inspect(row,groups[row].items[1])
			elseif code==Enum.KeyCode.DPadLeft or code==Enum.KeyCode.DPadRight then
				cycle(code==Enum.KeyCode.DPadLeft and -1 or 1)
			elseif groups[active].items[n] then inspect(active,groups[active].items[n]) end
		end
		return Enum.ContextActionResult.Sink
	end
	CAS:BindActionAtPriority("HammerParts",input,false,3200,RECIPE_KEY,Enum.KeyCode.ButtonL2,
		Enum.KeyCode.Q,Enum.KeyCode.E,Enum.KeyCode.ButtonB,Enum.KeyCode.ButtonA,Enum.KeyCode.DPadUp,Enum.KeyCode.DPadDown,
		Enum.KeyCode.DPadLeft,Enum.KeyCode.DPadRight,Enum.KeyCode.One,Enum.KeyCode.Two,Enum.KeyCode.Three,
		Enum.KeyCode.Four,Enum.KeyCode.Five)
	listen(UIS.WindowFocusReleased,function() dismiss(false) end)
	listen(gui:GetPropertyChangedSignal("Enabled"),function() if not gui.Enabled then dismiss(false) end end)
	listen(UIS.InputChanged,function(io)
		if open and io.UserInputType==Enum.UserInputType.MouseWheel then cycle(io.Position.Z>0 and -1 or 1) end
	end)
	if phone then
		local function touch(name,s,x)
			local t=rect(gui,name,0,0,110,40,"205E9E",12,"TextButton")
			t.AnchorPoint=Vector2.new(1,.5)
			t.Position=UDim2.new(1,x,.28,0)
			edge(t,ink,2)
			text(t,s,3,1,104,38,17)
			return t
		end
		button=touch("Choose","Детали",-14)
		button.Activated:Connect(function() reveal(false) end)
		rotate=touch("Rotate","Повернуть",-132)
		rotate.Activated:Connect(opts.rotate)
		phoneSlot=rect(gui,"BuildSlot",0,0,90,90)
		HudScale.actionSlot(phoneSlot)
		local place=new("ImageButton",phoneSlot,{Name="BuildNow",Size=UDim2.fromScale(1,1),BackgroundTransparency=1,
			Image="rbxassetid://116668456372183",ImageTransparency=.17,ScaleType=Enum.ScaleType.Fit})
		place.Activated:Connect(opts.place)
	end
	local serial=0
	function api.toast(s,color,seconds)
		serial+=1
		local id=serial
		toast.Visible=true
		toast.Position=UDim2.fromScale(.5,open and .02 or .2)
		toast.BackgroundColor3=color or rgb(ink)
		message.Text=s
		task.delay(seconds or 1.8,function() if serial==id and toast.Parent then toast.Visible=false end end)
	end
	-- Укреплённая клетка может загрузиться уже после открытия меню.
	-- Обновляем и кнопку, и ранее показанную карточку без смены выбора.
	function api.refreshTemplate(id)
		local function redraw(container,item)
			ModelIcon.reclaim(container)
			container:ClearAllChildren()
			drawItem(container,item,opts.template)
		end
		for _,variants in choices do
			for _,v in variants do
				if v.item.id==id then
					redraw(v.art,v.item)
					if icons[v.item] then redraw(icons[v.item],v.item) end
					return
				end
			end
		end
	end
	function api.destroy()
		for _,c in listeners do c:Disconnect() end
		CAS:UnbindAction("HammerParts")
		Run:UnbindFromRenderStep("HammerAim")
		opts.open(false)
		ModelIcon.reclaim(gui)
		gui:Destroy()
	end
	api.update=update
	api.busy=function() return open or blocked() end
	local suspended=false
	Run:BindToRenderStep("HammerAim",Enum.RenderPriority.Camera.Value+2,function()
		if blocked() then
			if not suspended then
				dismiss(false)
				suspended=true
				chips.Visible=false
				hint.Visible=false
				if button then button.Visible=false phoneSlot.Visible=false rotate.Visible=false end
			end
			return
		elseif suspended then
			suspended=false
			showHUD()
		end
		if open then
			if not pad and not phone then UIS.MouseBehavior=Enum.MouseBehavior.Default end
			return
		end
		local view=gui.AbsoluteSize
		local at=phone and opts.aim() or (UIS:GetLastInputType().Name:match("Gamepad") and view*.5 or UIS:GetMouseLocation())
		if at.X<=0 or at.Y<=0 or at.X>view.X or at.Y>view.Y then at=view*.5 end
		local half=chips.Size.X.Offset*small.Scale/2+6
		local y=at.Y+43*small.Scale
		if y+65*small.Scale>view.Y*.79 then y=at.Y-100*small.Scale end
		chips.Position=xy(math.clamp(at.X,half,math.max(half,view.X-half)),math.max(6,y))
	end)
	showHUD()
	return api
end
return Menu
