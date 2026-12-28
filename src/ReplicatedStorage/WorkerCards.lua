local Cards = {}
local at = UDim2.fromOffset

function Cards.portrait(parent, trade, size, pos)
	local folder = game:GetService("ReplicatedStorage"):FindFirstChild("MarineModels")
	local source = folder and folder:FindFirstChild("Crew_"..trade)
	if not source then return end
	local view = Instance.new("ViewportFrame")
	view.Size, view.Position = at(size,size),pos
	view.BackgroundTransparency = 1
	view.Ambient, view.LightColor = Color3.fromRGB(205,205,212),Color3.fromRGB(255,244,218)
	view.LightDirection = Vector3.new(.45,-.6,1)
	view.ZIndex = parent.ZIndex+1
	local face = source:FindFirstChild("FaceTextures")
	local smile = face and face:FindFirstChild("Happy_0")
	local head = source:FindFirstChild("Head")
	if not head then view:Destroy() return end
	for _, part in source:GetDescendants() do
		if not part:IsA("BasePart") or part.Transparency==1 or part.Name=="Crate" or part.Name=="Wrench" then continue end
		local copy = part:Clone()
		for _, d in copy:GetChildren() do if d:IsA("JointInstance") or d:IsA("BaseScript") then d:Destroy() end end
		copy.CFrame = head.CFrame:ToObjectSpace(part.CFrame)
		if copy.Name=="FacePlate" and smile then copy.TextureID = smile.Value end
		copy.Anchored,copy.Parent = true,view
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 32
	camera.CFrame = CFrame.lookAt(Vector3.new(-1,.16,-5.7),Vector3.new(0,-.3,0))
	camera.Parent,view.CurrentCamera = view,camera
	view.Parent = parent
end

function Cards.draw(ui, data, selected, choose, assign, back)
	local C,new,label = ui.colors,ui.new,ui.label
	local function text(parent,x,y,w,h,value,size,color)
		return label(parent,{Position=at(x,y),Size=at(w,h),Text=value,TextSize=size,TextColor3=color or C.white,
			TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd})
	end
	local function button(parent,x,y,w,h,title,fn)
		local b = new("TextButton",{Position=at(x,y),Size=at(w,h),BackgroundColor3=C.white},parent)
		ui.grad(b,C.gold1,C.gold2)
		ui.corner(b,10)
		ui.stroke(b,C.goldEdge,2)
		ui.caption(b,title,15,C.goldText)
		b.Activated:Connect(fn)
	end
	local function list(parent)
		local f = new("ScrollingFrame",{Position=at(12,66),Size=UDim2.new(1,-24,1,-82),BackgroundTransparency=1,
			BorderSizePixel=0,ScrollBarThickness=5,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y},parent)
		new("UIPadding",{PaddingLeft=UDim.new(0,4),PaddingTop=UDim.new(0,4),PaddingBottom=UDim.new(0,4)},f)
		new("UIListLayout",{Padding=UDim.new(0,10),SortOrder=Enum.SortOrder.LayoutOrder},f)
		return f
	end
	local function row(parent,height,active,index)
		local f = new("Frame",{Size=UDim2.new(1,-12,0,height),LayoutOrder=index,BackgroundColor3=active and C.dark or C.darkRow},parent)
		ui.corner(f,12)
		ui.stroke(f,active and C.gold1 or C.darkRowEdge,active and 3 or 1)
		return f
	end
	local function income(coins,oil)
		local ml = oil>0 and (" · %.2f мл"):format(oil) or ""
		return ("%.2f мон.%s"):format(coins,ml)
	end
	local left,right = ui.window(ui.root,386,560,0),ui.window(ui.root,450,560,400)
	button(left,15,16,112,36,"Капитаны",back)
	text(left,145,16,233,36,("Рабочие  %d / %d"):format(#data.list,data.limit),19)
	text(right,18,16,360,36,"Острова · в среднем за час",18)
	ui.closeButton(right,_G.CloseSurvivors)
	local workers,sites = list(left),list(right)
	local byId, member = {},data.list[1]
	for i,b in data.sites do
		b.display = ("%d. %s"):format(i,b.name)
		byId[b.id] = b
	end
	for _, w in data.list do if w.uid == selected then member = w end end
	if not member then text(workers,0,0,350,60,"Освободи рабочего на катере",16) end
	for i,w in data.list do
		local r = row(workers,109,w==member,i)
		Cards.portrait(r,w.trade,89,at(2,8))
		local job, extra = byId[w.site],w.rates[w.site]
		text(r,94,8,253,26,w.name.." · "..w.title,17)
		text(r,94,37,248,20,job and job.display or "Свободен",14,C.caption)
		text(r,94,66,249,30,job and job.kind=="business" and "Расчёт при продаже" or extra and ("+"..income(extra.coins,extra.oil).."/ч") or "Выбрать остров",14,C.value)
		local hit = new("TextButton",{Size=UDim2.fromScale(1,1),Text="",BackgroundTransparency=1,ZIndex=4},r)
		hit.Activated:Connect(function() choose(w.uid) end)
		if member==w then workers.CanvasPosition=Vector2.new(0,math.max(0,(i-3)*119)) end
	end
	if #data.sites == 0 then text(sites,0,0,398,60,"Нужна островная ферма, вышка или маяк",15) end
	for i,b in data.sites do
		local here = member and member.site == b.id
		local r = row(sites,140,here,i)
		text(r,14,7,310,25,b.display,17)
		text(r,327,7,70,25,("%d / %d"):format(b.used,b.cap),16,C.value)
		text(r,14,36,388,22,b.kind=="business" and "Скупщик приходит в полдень" or "Без рабочих   "..income(b.base,b.oil),15,C.caption)
		text(r,14,60,388,22,b.reason or ("Сейчас   "..income(b.coinsNow,b.oilNow)),15,C.white)
		if not member then continue end
		local extra = member.rates[b.id]
		text(r,14,93,238,30,b.kind=="business" and member.name or member.name.."  +"..income(extra.coins,extra.oil),13,C.value)
		if here or b.used<b.cap then
			button(r,256,89,136,38,here and "Отозвать" or member.site and "Перевести" or "Назначить",function()
				assign(member.uid,if here then nil else b.id)
			end)
		else text(r,264,92,135,32,"Мест нет",15,C.caption) end
	end
end
return Cards
