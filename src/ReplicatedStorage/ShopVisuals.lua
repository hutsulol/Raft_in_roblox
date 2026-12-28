local RS = game:GetService("ReplicatedStorage")
local Tween = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local C = require(RS:WaitForChild("ShopConfig"))
local Preview = require(RS:WaitForChild("HourShopPreview"))
local Art = require(RS:WaitForChild("NewCharacterAssets"))
local px, hex = UDim2.fromOffset, Color3.fromHex
local V = {}

function V.new(class,parent,props)
	local obj = Instance.new(class)
	for k,v in props do obj[k] = v end
	obj.Parent = parent
	return obj
end

function V.tween(obj,seconds,props,style,loop,reverse)
	local tween = Tween:Create(obj,TweenInfo.new(seconds,style or Enum.EasingStyle.Quad,
		Enum.EasingDirection.Out,loop and -1 or 0,reverse or false),props)
	tween:Play()
	return tween
end

function V.box(parent,x,y,w,h,top,bottom,radius,edge,stroke,button)
	local f = V.new(button and "TextButton" or "Frame",parent,{
		Position=px(x,y), Size=px(w,h), BorderSizePixel=0, BackgroundTransparency=top and 0 or 1,
		BackgroundColor3=hex(bottom and "FFFFFF" or top or "FFFFFF"),
	})
	if button then f.Text = "" end
	if radius then V.new("UICorner",f,{CornerRadius=UDim.new(0,radius)}) end
	if bottom then V.new("UIGradient",f,{Rotation=90,Color=ColorSequence.new(hex(top),hex(bottom))}) end
	if edge then V.new("UIStroke",f,{Color=hex(edge),Thickness=stroke or 2,ApplyStrokeMode=Enum.ApplyStrokeMode.Border}) end
	return f
end

function V.text(parent,x,y,w,h,caption,size,color)
	local label = V.new("TextLabel",parent,{Position=px(x,y), Size=px(w,h), BackgroundTransparency=1,
		Text=caption, TextColor3=hex(color or "FFFFFF"), Font=size < 12 and Enum.Font.GothamBold or Enum.Font.GothamBlack,
		TextScaled=true, TextWrapped=true, TextStrokeTransparency=color and 1 or .58, TextStrokeColor3=hex("143A6B")})
	V.new("UITextSizeConstraint",label,{MinTextSize=7,MaxTextSize=size})
	return label
end

function V.image(parent,x,y,w,h,id)
	return V.new("ImageLabel",parent,{Position=px(x,y),Size=px(w,h),BackgroundTransparency=1,
		Image=type(id)=="number" and "rbxassetid://"..id or id, ScaleType=Enum.ScaleType.Fit})
end

function V.rays(stage,w,h)
	local size = math.max(w,h)*1.32
	local glow = V.image(stage,(w-size)/2,(h-size)/2,size,size,Art.GlowRays)
	glow.ImageTransparency = .68
	V.tween(glow,36,{Rotation=360},Enum.EasingStyle.Linear,true)
end

function V.model(stage,offer)
	local ok, wave = pcall(Preview.show,stage,offer)
	if not ok then warn("[Магазин] "..tostring(wave)) return end
	return wave
end

local function picture(f,n)
	if n.offer and n.offer.id then
		local wave = V.model(f,n.offer)
		if wave then f.MouseEnter:Connect(wave) return end
	end
	local id = n.image
	-- Заглушки в тестовой витрине до загрузки баннеров.
	if not C.valid(id) and n.art == "pirate" and V.model(f,{id="rose"}) then return end
	if not C.valid(id) and n.art == "product" then
		local foil = V.box(f,n.w*.1,17,n.w*.41,100,"352336","111113",5,"D6AE51",2)
		foil.Rotation = -6
		V.image(foil,3,14,n.w*.41-6,43,C.coin)
		V.text(foil,1,62,n.w*.41-2,21,"PIRATE",14,"FFE18C")
		local example = V.box(f,n.w*.47,29,n.w*.45,85,"DEAC4F","452134",6,"FFDA59",2)
		example.Rotation = 6
		if not V.model(example,{id="Raft_farmer_hut"}) then V.text(example,0,0,n.w*.45,85,"✦",26,"FFE18C") end
		return
	end
	if not C.valid(id) and n.offer and n.offer.id and _G.GetItemIcon then
		local ok, icon = pcall(_G.GetItemIcon,n.offer.id)
		if ok and type(icon)=="string" and icon ~= "" then id = icon end
	end
	if C.valid(id) or type(id)=="string" and id:match("^rbxassetid://%d+$") then
		local img = V.image(f,0,0,n.w,n.h,id)
		if n.crop then img.ScaleType = Enum.ScaleType.Crop end
		if n.stretch then img.ScaleType = Enum.ScaleType.Stretch end
		if n.motion == "float" then
			local shine = V.image(f,0,0,n.w,n.h,id)
			shine.ImageColor3 = hex("FFF6DD")
			local gradient = V.new("UIGradient",shine,{Rotation=20,Transparency=NumberSequence.new({
				NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.45,1),
				NumberSequenceKeypoint.new(.5,.4),NumberSequenceKeypoint.new(.55,1),NumberSequenceKeypoint.new(1,1)})})
			gradient.Offset = Vector2.new(-1,0)
			V.tween(gradient,5.5,{Offset=Vector2.new(1,0)},Enum.EasingStyle.Sine,true)
			img.ImageColor3 = hex("E6E0E0")
		end
	elseif n.fallback then
		V.text(f,0,0,n.w,n.h,n.fallback,n.art=="badge" and 16 or 24,"FFDE8D")
	end
end

function V.render(parent,n,refs,click,hint,drop)
	local f
	if n.key == "scroll" then
		f = V.new("ScrollingFrame",parent,{Position=px(n.x,n.y),Size=px(n.w+13,n.h),CanvasSize=px(0,n.canvas),
			BackgroundTransparency=1,BorderSizePixel=0,ScrollingDirection=Enum.ScrollingDirection.Y,
			ScrollBarThickness=7,ScrollBarImageColor3=hex("2E6BB4"),Selectable=false})
	elseif n.text then
		f = V.text(parent,n.x,n.y,n.w,n.h,n.text,n.size,n.color)
		if n.left or n.right then f.TextXAlignment = n.left and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right end
	else
		f = V.box(parent,n.x,n.y,n.w,n.h,n.top,n.bottom,n.radius,n.edge,n.stroke,n.action)
	end
	if n.action then
		refs[n.action] = f
		f.Name = n.action
		f.Activated:Connect(function() click(n.action,f) end)
	end
	if n.key then refs[n.key] = f end
	if n.clip then f.ClipsDescendants = true end
	if n.rotation then f.Rotation = n.rotation end
	if n.hint then
		f.MouseEnter:Connect(function() hint(n.hint) end)
		f.SelectionGained:Connect(function() hint(n.hint) end)
		f.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch then hint(n.hint) end
		end)
	end
	if n.rays then V.rays(f,n.w,n.h) end
	if n.art then picture(f,n) end
	if n.faded then
		local shade = V.box(f,0,0,n.w,n.h,"466787")
		shade.BackgroundTransparency,shade.ZIndex = .42,9
	end
	if n.motion == "twinkle" then
		V.tween(f,1.3,{TextTransparency=.9},Enum.EasingStyle.Sine,true,true)
	elseif n.motion then
		V.tween(f,n.motion=="idle" and 3.5 or 3,{Position=px(n.x,n.y-4),Rotation=1.2},Enum.EasingStyle.Sine,true,true)
	end
	for _, child in n.children do V.render(f,child,refs,click,hint,drop) end
	if n.drop and drop then
		f.Position = px(n.x,n.y-34)
		f.Visible = false
		task.delay((n.drop-1)*.085,function()
			if f.Parent then
				f.Visible = true
				V.tween(f,.32,{Position=px(n.x,n.y)},Enum.EasingStyle.Back)
			end
		end)
	end
	return f
end

local lastSold = -1
function V.sound(kind)
	local id = C.sounds[kind]
	if not C.valid(id) then return end
	if kind == "sold" then
		if os.clock()-lastSold < .3 then return end
		lastSold = os.clock()
	end
	local s = V.new("Sound",game:GetService("SoundService"),{SoundId="rbxassetid://"..id,Volume=kind=="sold" and .25 or .75})
	s:Play()
	Debris:AddItem(s,6)
end

function V.shake(wallet)
	local start = wallet.Position
	task.spawn(function()
		for _, x in {6,-6,5,-4,2,0} do
			if not wallet.Parent then return end
			V.tween(wallet,.045,{Position=start+px(x,0)}).Completed:Wait()
		end
	end)
end

local colors = {"FFDA59","FFF0A5","FF9F43","FFFFFF","82D9FF"}
function V.confetti(host,point)
	for i=1,32 do
		local bit = V.box(host,point.X,point.Y,6,9,colors[i%5+1],nil,i%3==0 and 5 or 2)
		local dx, t = math.random(-125,125),.85+math.random()*.35
		V.tween(bit,t*.45,{Position=px(point.X+dx*.7,point.Y-math.random(70,170)),Rotation=i*25}).Completed:Once(function()
			if bit.Parent then V.tween(bit,t*.55,{Position=px(point.X+dx,point.Y+math.random(40,100)),Rotation=i*50,BackgroundTransparency=1}) end
		end)
		Debris:AddItem(bit,t+.1)
	end
end

function V.flight(host,source,target,offer)
	local a = source.AbsolutePosition+source.AbsoluteSize*.5-host.AbsolutePosition
	local b = target.AbsolutePosition+target.AbsoluteSize*.5-host.AbsolutePosition
	if offer then
		local tile = V.box(host,a.X-35,a.Y-35,70,70,"6FB5EE",nil,14,"FFDA59",2)
		if not V.model(tile,offer) then V.text(tile,0,0,70,70,offer.name,12) end
		V.tween(tile,.65,{Position=px(b.X-18,b.Y-18),Size=px(36,36),Rotation=12})
		Debris:AddItem(tile,.66)
		if offer.stars == 5 then V.confetti(host,a) end
		return
	end
	for i=1,8 do
		task.delay((i-1)*.065,function()
			if not host.Parent then return end
			local coin = V.image(host,a.X-12,a.Y-12,24,24,C.coin)
			V.tween(coin,.21,{Position=px(a.X-18+(i-4.5)*15,a.Y-63),Size=px(36,36)}).Completed:Once(function()
				if coin.Parent then V.tween(coin,.74,{Position=px(b.X-8,b.Y-8),Size=px(16,16),Rotation=330}) end
			end)
			Debris:AddItem(coin,.96)
		end)
	end
end

return V
