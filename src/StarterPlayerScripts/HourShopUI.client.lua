local RS = game:GetService("ReplicatedStorage")
local Tween = game:GetService("TweenService")
local player = game:GetService("Players").LocalPlayer
local remote = RS:WaitForChild("HourShop")
local D = require(RS:WaitForChild("SurvivorDefs"))
local Art = require(RS:WaitForChild("NewCharacterAssets"))
local Preview = require(RS:WaitForChild("HourShopPreview"))
local COIN = "rbxassetid://93617165412571"
local hex, px = Color3.fromHex, UDim2.fromOffset
local white, edge = hex("FFFFFF"), hex("1C4F8F")

local function new(class, parent, props)
	local obj = Instance.new(class)
	for k,v in props do obj[k] = v end
	obj.Parent = parent
	return obj
end

local function box(parent, pos, size, radius, top, bottom, border, thickness, button)
	local f = new(button and "TextButton" or "Frame",parent,{
		Position=pos, Size=size, BackgroundColor3=bottom and white or hex(top), BorderSizePixel=0})
	if button then f.Text = "" end
	new("UICorner",f,{CornerRadius=UDim.new(0,radius)})
	if bottom then new("UIGradient",f,{Rotation=90,Color=ColorSequence.new(hex(top),hex(bottom))}) end
	if border then
		new("UIStroke",f,{Color=hex(border),Thickness=thickness,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})
	end
	return f
end

local function label(parent, text, size, pos, bounds, color)
	local l = new("TextLabel",parent,{BackgroundTransparency=1, Text=text, Position=pos, Size=bounds,
		Font=Enum.Font.GothamBlack, TextSize=size, TextColor3=color or white, ZIndex=4})
	if not color then new("UIStroke",l,{Color=hex("143A6B"),Transparency=.42,Thickness=1.6}) end
	return l
end

local function image(parent, asset, pos, size, z)
	return new("ImageLabel",parent,{BackgroundTransparency=1,Image=asset,Position=pos,Size=size,
		AnchorPoint=Vector2.new(.5,.5),ScaleType=Enum.ScaleType.Fit,ZIndex=z or 3})
end

local function shade(b)
	local foot = box(b,UDim2.new(0,0,1,-5),UDim2.new(1,0,0,5),10,"000000")
	foot.BackgroundTransparency = .82
end

local gui = new("ScreenGui",player:WaitForChild("PlayerGui"),{Name="HourShopGui",ResetOnSpawn=false,
	IgnoreGuiInset=true, DisplayOrder=100, Enabled=false, ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
gui:SetAttribute("ModalUI",true)
_G.HourShopGui = gui
local dim = new("TextButton",gui,{Size=UDim2.fromScale(1,1),Text="",AutoButtonColor=false,
	BackgroundColor3=hex("0D2A4F"),BackgroundTransparency=.36,BorderSizePixel=0})
local root = box(gui,UDim2.fromScale(.5,.5),px(824,456),18,"54A7EC","3A7FD0","1C4F8F",4)
root.AnchorPoint, root.Active = Vector2.new(.5,.5), true
local title = label(root,"Лавка часа",26,px(18,6),px(210,38))
title.TextXAlignment = Enum.TextXAlignment.Left
local hint = label(root,"",14,px(18,42),px(310,19))
hint.TextXAlignment, hint.Font = Enum.TextXAlignment.Left, Enum.Font.GothamBold
local timer = label(root,"",17,px(0,0),px(200,40))
local wallet = box(root,UDim2.new(1,-184,0,18),px(120,30),15,"2E6BB4",nil,"1C4F8F",2)
image(wallet,COIN,px(17,15),px(22,22))
local balance = label(wallet,"",16,px(30,0),UDim2.new(1,-35,1,0))
local closeBtn = box(root,UDim2.new(1,-50,0,16),px(34,34),10,"FF7A6A","E84A3A","A82E2E",3,true)
shade(closeBtn)
for _, angle in {45,-45} do
	local bar = box(closeBtn,UDim2.fromScale(.5,.45),px(16,4),2,"FFFFFF")
	bar.AnchorPoint,bar.Rotation = Vector2.new(.5,.5),angle
end
local line = label(root,"",16,UDim2.new(0,6,1,-42),UDim2.new(1,-12,0,38))
line.Font = Enum.Font.GothamBold
local cards = new("Frame",root,{BackgroundTransparency=1,Size=UDim2.fromScale(1,1)})
local state, selected, running, retryAt
local request

local function now()
	return workspace:GetServerTimeNow() + (workspace:GetAttribute("ShopOffset") or 0)
end

local function coins()
	local amount = math.floor(player:GetAttribute("Pirate") or 0)
	balance.Text = amount >= 1000000 and ("%.1f млн"):format(amount/1000000) or tostring(amount)
end
player:GetAttributeChangedSignal("Pirate"):Connect(coins)
coins()

local function fly(slot)
	local target = wallet.ImageLabel.AbsolutePosition + wallet.ImageLabel.AbsoluteSize*.5 - root.AbsolutePosition
	for i=1,7 do
		local origin = slot.AbsolutePosition+slot.AbsoluteSize*.5-root.AbsolutePosition
		local coin = image(root,COIN,px(origin.X+(i-4)*6,origin.Y),px(23,23),12)
		Tween:Create(coin,TweenInfo.new(.48,Enum.EasingStyle.Quad,Enum.EasingDirection.In,0,false,(i-1)*.045),
			{Position=px(target.X,target.Y), Size=px(12,12)}):Play()
		game:GetService("Debris"):AddItem(coin,.49+(i-1)*.045)
	end
end

local function render(drop)
	cards:ClearAllChildren()
	local screen = dim.AbsoluteSize
	local w, h = math.min(824,screen.X-24), math.min(456,screen.Y-24)
	if w < 500 then h = math.min(h,360) end
	local small, short = w < 600, h < 364
	local gap = small and 8 or 14
	local pad = small and 9 or 18
	local head = short and 56 or 72
	local bottom = small and 40 or 46
	local cw, ch = (w-pad*2-gap*2)/3, h-head-bottom
	root.Size = px(w,h)
	title.TextSize = small and 18 or 26
	title.Position = px(pad,short and -2 or 3)
	title.Size = px(small and 126 or 210,38)
	hint.Text = w < 700 and "Личный подбор" or "В центре — товар для тебя"
	hint.Position = px(pad,short and 28 or 39)
	hint.Size = px(small and 130 or 310,19)
	timer.Position = small and px(w-148,short and 3 or 9) or px(w-386,short and 7 or 13)
	timer.Size = small and px(84,23) or px(190,40)
	wallet.Position = small and px(w-149,short and 28 or 36) or px(w-184,short and 12 or 18)
	wallet.Size = px(small and 90 or 120,small and 22 or 30)
	wallet.ImageLabel.Position = px(small and 12 or 17,small and 11 or 15)
	wallet.ImageLabel.Size = small and px(17,17) or px(22,22)
	balance.Position, balance.Size = px(small and 21 or 30,0),UDim2.new(1,small and -24 or -35,1,0)
	balance.TextSize = small and 14 or 16
	closeBtn.Position = px(w-(small and 44 or 50),short and 10 or 16)
	line.TextSize = small and 14 or 16
	line.TextWrapped = true
	line.Position = px(6,h-bottom+1)
	line.Size = px(w-12,bottom-2)
	if not state then return end
	local outlines = {}
	local function selectCard(index)
		selected = index
		local o = state.offers[index]
		line.Text = o and o.bonus or ""
		for i,stroke in outlines do
			stroke.Color = (i == index) and hex("FFD95A") or edge
		end
	end
	for i,o in state.offers do
		local tier = D.STAR_TIERS[o.stars]
		local x = pad+(i-1)*(cw+gap)
		local card = box(cards,px(x,head),px(cw,ch),14,"2E6BB4","143A6B","1C4F8F",small and 2 or 3,true)
		card.AutoButtonColor = false
		outlines[i] = card.UIStroke
		local nameH = cw < 136 and 50 or 40
		local starSize = math.min(short and 17 or 24,math.floor((cw-10)/5))
		local buttonH = h < 310 and 35 or 44
		local y = nameH+starSize
		local stage = new("Frame",card,{Position=px(2,y),Size=px(cw-4,ch-y-buttonH-14),BackgroundTransparency=1, ZIndex=2})
		local glow = image(stage,Art.GlowSoft,UDim2.fromScale(.5,.5),UDim2.fromScale(1.05,1.05),1)
		glow.ImageColor3, glow.ImageTransparency = tier.glow,.12
		local name = label(card,o.name,cw<210 and 14 or 19,px(4,3),px(cw-8,nameH))
		name.TextWrapped, name.TextScaled = true,true
		new("UITextSizeConstraint",name,{MinTextSize=14,MaxTextSize=cw<210 and 14 or 19})
		for k=1,o.stars do
			image(card,Art.Star,px(cw/2+(k-(o.stars+1)/2)*starSize,nameH+starSize/2),px(starSize,starSize))
		end
		local ok, wave = pcall(Preview.show,stage,o)
		if not ok then warn("[Лавка часа] "..tostring(wave)) wave = nil end
		if o.stars >= 3 and not o.bought then
			local sweep = new("UIGradient",glow,{Rotation=22,Transparency=NumberSequence.new({
				NumberSequenceKeypoint.new(0,.35),NumberSequenceKeypoint.new(.5,0),NumberSequenceKeypoint.new(1,.35)}),
				Offset=Vector2.new(-1,0)})
			Tween:Create(sweep,TweenInfo.new(1.1,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,-1,false,2.4),
				{Offset=Vector2.new(1,0)}):Play()
		end
		local function focus()
			selectCard(i)
			if wave then wave() end
		end
		card.MouseEnter:Connect(focus)
		card.Activated:Connect(focus)
		local disabled = o.bought or o.locked or not wave
		local inset = small and 6 or 16
		local b = box(card,px(inset,ch-buttonH-9),px(cw-2*inset,buttonH),small and 9 or 12,
			disabled and "5D7D9E" or "5EE07A",disabled and "45627F" or "34B84E",
			disabled and "143A6B" or "1F7A33",small and 2 or 3,true)
		shade(b)
		if disabled then
			local text = o.bought and "Куплено" or o.locked or "Загрузка"
			label(b,text,small and 14 or 18,px(0,-2),UDim2.fromScale(1,1)).TextWrapped = true
			if o.bought then
				local stamp = box(card,UDim2.fromScale(.5,.61),px(math.min(146,cw*.88),31),8,"1F7A33",nil,"FFFFFF",2)
				stamp.AnchorPoint,stamp.Rotation,stamp.ZIndex = Vector2.new(.5,.5),-9,6
				label(stamp,"Куплено",small and 14 or 20,px(0,0),UDim2.fromScale(1,1))
				b.Visible = false
			elseif not wave and not o.locked then retryAt = os.clock()+2 end
		else
			local coinSize = small and 17 or 25
			local value = tostring(o.price)
			local group = (small and 10 or 14)*#value+coinSize+4
			image(b,COIN,UDim2.new(.5,(-group+coinSize)/2,.5,-2),px(coinSize,coinSize))
			label(b,value,small and 16 or 22,px(coinSize+4,-2),UDim2.new(1,-coinSize-4,1,0))
			b.Activated:Connect(function()
				if not running then request("buy",i,b) end
			end)
		end
		if drop then
			card.Position = px(x,head-38)
			card.Visible = false
			task.delay((i-1)*.085,function()
				if card.Parent then
					card.Visible = true
					Tween:Create(card,TweenInfo.new(.32,Enum.EasingStyle.Back,Enum.EasingDirection.Out),{Position=px(x,head)}):Play()
				end
			end)
		end
	end
	selectCard(selected)
end

function request(action,i,b)
	if running then return end
	running, retryAt = true,nil
	local o = i and state.offers[i]
	local ok,result = pcall(function()
		if o then return remote:InvokeServer(action,state.hour,i,o.id,o.price) end
		return remote:InvokeServer(action)
	end)
	running = false
	if not gui.Enabled then return end
	if not ok or not result or not result.offers then
		line.Text = ok and result and result.why or "Лавка пока недоступна"
		retryAt = os.clock()+2
		return
	end
	local drop = not state or state.hour ~= result.hour
	if drop then selected = nil end
	if result.ok and b and b.Parent then fly(b) end
	state = result
	_G.ShopSeenHour = result.hour
	render(drop)
	if result.why then line.Text = result.why end
end

local function close()
	gui.Enabled = false
	cards:ClearAllChildren()
	state, selected, retryAt = nil,nil,nil
end
_G.CloseShop = close
_G.OpenShop = function()
	if gui.Enabled then close() return end
	for _, fn in {"CloseInventory","CloseMerchantShop","CloseSurvivors"} do
		if _G[fn] then _G[fn]() end
	end
	gui.Enabled = true
	line.Text = "Загрузка…"
	render(false)
	request("state")
end
dim.Activated:Connect(close)
closeBtn.Activated:Connect(close)
dim:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() if gui.Enabled then render(false) end end)
game:GetService("UserInputService").InputBegan:Connect(function(input)
	if gui.Enabled and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then close() end
end)
player.CharacterAdded:Connect(close)
while true do
	task.wait(.25)
	if not gui.Enabled then continue end
	local t = now()
	local h = math.floor(t/3600)
	local left = math.ceil((h+1)*3600-t)
	local prefix = root.AbsoluteSize.X < 600 and "" or "Обновление "
	timer.Text = prefix..("%02d:%02d"):format(left//60,left%60)
	if not running and (retryAt and os.clock() >= retryAt or not retryAt and (not state or state.hour ~= h)) then
		request("state")
	end
end
