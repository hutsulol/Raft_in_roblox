local RS = game:GetService("ReplicatedStorage")
local Gui = game:GetService("GuiService")
local Input = game:GetService("UserInputService")
local player = game:GetService("Players").LocalPlayer
local hourRemote = RS:WaitForChild("HourShop")
local remote = RS:WaitForChild("ShopRequest")
local C = require(RS:WaitForChild("ShopConfig"))
local Rules = require(RS:WaitForChild("ShopRules"))
local Layout = require(RS:WaitForChild("ShopLayout"))
local V = require(RS:WaitForChild("ShopVisuals"))
local opening = require(RS:WaitForChild("ShopOpening"))
local px = UDim2.fromOffset

local gui = V.new("ScreenGui",player:WaitForChild("PlayerGui"),{Name="HourShopGui",ResetOnSpawn=false,
	IgnoreGuiInset=true, DisplayOrder=100, Enabled=false, ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
gui:SetAttribute("ModalUI",true)
_G.HourShopGui = gui
local dim = V.new("TextButton",gui,{Size=UDim2.fromScale(1,1),Text="",AutoButtonColor=false,Selectable=false,
	BackgroundColor3=Color3.fromHex("0D2A4F"),BackgroundTransparency=.36,BorderSizePixel=0})
local layer = V.new("Frame",gui,{Size=dim.Size,BackgroundTransparency=1,ZIndex=2})
local fx = V.new("Frame",gui,{Size=dim.Size,BackgroundTransparency=1,ZIndex=3})
local toast = V.box(gui,0,0,400,44,"1C4F8F",nil,12,"A9D6F7",2)
toast.AnchorPoint,toast.Position,toast.ZIndex,toast.Visible = Vector2.new(.5,1),UDim2.new(.5,0,1,-10),9,false
local message = V.text(toast,6,0,388,44,"",13)
local tab, refs, state, hour, modal = 1,{}
local version, serial, busy, retryAt, dirty = 0,0,false,0,false
local render, click, refresh, request
local function now() return workspace:GetServerTimeNow() end
local function hourTime() return now() + (workspace:GetAttribute("ShopOffset") or 0) end

local function flash(value)
	serial += 1
	local stamp = serial
	message.Text,toast.Visible = value,true
	task.delay(2.2,function() if serial==stamp then toast.Visible=false end end)
end

local function deny(reason)
	V.sound("sold")
	if reason and reason:find("хватает") and refs.wallet then V.shake(refs.wallet) end
	flash(reason or "Покупка пока недоступна")
end

local function gamepad()
	return Input:GetLastInputType().Name:match("^Gamepad") ~= nil
end

local function focus(button)
	if button and gamepad() then Gui.SelectedObject = button end
end

local function group(frame)
	frame.SelectionGroup = true
	for _, side in {"Up","Down","Left","Right"} do frame["SelectionBehavior"..side] = Enum.SelectionBehavior.Stop end
end

local function dismiss()
	if modal then modal:Destroy() modal = nil end
	layer.Visible = true
	focus(refs["tab"..tab])
end

local function close()
	version += 1
	gui.Enabled,toast.Visible,busy = false,false,false
	if Gui.SelectedObject and Gui.SelectedObject:IsDescendantOf(gui) then Gui.SelectedObject = nil end
	if modal then modal:Destroy() modal = nil end
	layer.Visible = true
	layer:ClearAllChildren()
	fx:ClearAllChildren()
	state,hour,refs = nil,nil,{}
end

local function dialog(title,dark)
	local screen = dim.AbsoluteSize
	local w = math.min(dark and 960 or 630,screen.X-34)
	local h = math.min(dark and w*.5625+48 or 510,screen.Y-24)
	modal = V.box(gui,(screen.X-w)/2,(screen.Y-h)/2,w,h,dark and "11151D" or "54A7EC",
		dark and "26232B" or "3A7FD0",18,dark and "D6AE51" or "1C4F8F",3)
	modal.Active,modal.ZIndex,modal.ClipsDescendants = true,5,true
	group(modal)
	layer.Visible = false
	V.text(modal,18,4,w-80,44,title,19,dark and "FFE18C" or nil).TextXAlignment = Enum.TextXAlignment.Left
	local closeBtn = V.box(modal,w-53,7,44,44,"FF7A6A","E84A3A",12,"A82E2E",2,true)
	V.text(closeBtn,0,0,44,44,"×",28)
	closeBtn.Activated:Connect(dismiss)
	focus(closeBtn)
	return modal,w,h
end

local function showPack(demo)
	local panel,w,h = dialog(demo and "SWAP 7 · Предпросмотр" or "SWAP 7 · Pirate Event",true)
	local contents = demo and {cards={{id="Log",amount=10},{id="rose",amount=1},{id="Raft_farmer_hut",amount=1}}} or state.pending
	opening(panel,w,h,contents,focus,function(token)
		if demo then dismiss() return true end
		if panel ~= modal then return false end
		return request("open",token)
	end)
end

local function scrollPanel(title,bottom)
	local panel,w,h = dialog(title)
	local list = V.new("ScrollingFrame",panel,{Position=px(14,58),Size=px(w-28,h-58-bottom),
		BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=6,Selectable=true,ScrollingDirection=Enum.ScrollingDirection.Y})
	focus(list)
	return list,w-40,h
end

local function confirm(item)
	local panel,w = dialog("Подтверждение покупки")
	local line = item.card and "Карточка для коллекции ×1" or ""
	local amount = (item.coins or 0)+(item.pirate or 0)
	if amount > 0 then line ..= "  +"..Layout.number(amount).." Pirate" end
	if item == C.pass then line = "Один раз на 30 дней. Продление недоступно." end
	V.text(panel,16,76,w-32,42,item.name,20)
	V.text(panel,16,125,w-32,65,line,16,"FFF3C9")
	local button = V.box(panel,w/2-115,210,230,48,"5EE07A","34B84E",12,"1F7A33",2,true)
	V.text(button,0,0,230,48,"Купить  ⬡ "..item.price,16)
	button.Activated:Connect(function()
		if not busy then dismiss() request("prompt",item.id) end
	end)
	focus(button)
end

local function collection()
	local list,w = scrollPanel("Карточки SWAP 7",12)
	local y = 0
	for id,count in state.cards do
		local item = C.cards[id]
		if not item then continue end
		local row = V.box(list,2,y+2,w-4,56,item.color,nil,11)
		local stage = V.box(row,2,1,55,54)
		if not V.model(stage,{id=id}) and C.valid(item.image) then V.image(stage,0,0,55,54,item.image) end
		V.text(row,60,0,w-70,56,item.name.."  ×"..count,15)
		y += 64
	end
	list.CanvasSize = px(0,y)
end

local function odds(quote)
	local list,w,h = scrollPanel("SWAP 7 · Шансы наград",67)
	local info = "2 или 3 карточки с равными шансами (50% / 50%). Повторы возможны. Карточки остаются в коллекции, Pirate зачисляются на баланс. Количество равновероятно в указанном диапазоне."
	V.text(list,4,0,w-8,56,info,13)
	local function row(y,name,a,b,bg)
		local line = V.box(list,1,y,w-2,33,bg,nil,7)
		V.text(line,9,0,w-252,33,name,13).TextXAlignment = Enum.TextXAlignment.Left
		V.text(line,w-240,0,115,33,a,12,"FFF3C9")
		V.text(line,w-125,0,120,33,b,12,"FFF3C9")
	end
	row(61,"Карточка","До последней","Последняя","143A6B")
	local y = 98
	for _, g in C.groups do
		for _, item in g.items do
			local qty = g.max>1 and " ×1–"..g.max or " ×1"
			row(y,item[2]..qty,("%.5f%%"):format(Rules.odds(g,false)),("%.5f%%"):format(Rules.odds(g,true)),g.color)
			y += 36
		end
	end
	list.CanvasSize = px(0,y)
	local button = V.box(modal,w/2-130,h-56,260,44,quote and "5EE07A" or "5D7D9E",quote and "34B84E" or "45627F",12,"1C4F8F",2,true)
	V.text(button,0,0,260,44,quote and "Купить пак  ◉ "..Layout.number(C.pack.price) or "Пример открытия · без наград",15)
	button.Activated:Connect(function()
		if quote then request("pack",quote) elseif state.preview then dismiss() showPack(true) end
	end)
end

local function timer(seconds,full)
	local t = math.max(0,math.ceil(seconds))
	if full then return ("%02d:%02d:%02d"):format(t//3600,t//60%60,t%60) end
	return ("%02d:%02d"):format(t//60,t%60)
end

local function tickLabels()
	if refs.balance then refs.balance.Text = "◉ "..Layout.number(player:GetAttribute("Pirate") or 0) end
	if refs.hour and hour then refs.hour.Text = "◷ "..timer((hour.hour+1)*3600-hourTime()) end
	if refs.reset then refs.reset.Text = "Сброс через "..timer(state.resetAt-now(),true) end
	if refs.claim and state.nextFree > now() then refs.claim.Text = timer(state.nextFree-now(),true) end
end

function render(reset,drop)
	if not gui.Enabled then return end
	local screen = dim.AbsoluteSize
	if screen.X < 1 or screen.Y < 1 then return end
	local old = refs.scroll
	local scroll = not reset and old and old.CanvasPosition.Y or 0
	local selected = Gui.SelectedObject
	local name = selected and selected:IsDescendantOf(layer) and selected.Name
	layer:ClearAllChildren()
	refs = {}
	state.now,state.balance = now(),player:GetAttribute("Pirate") or 0
	local tree = Layout.build(screen.X,screen.Y,tab,state,hour)
	local root = V.render(layer,tree,refs,click,flash,drop)
	group(root)
	root.Active = true
	refs.scroll.CanvasPosition = Vector2.new(0,scroll)
	if not modal then focus(not reset and refs[name] or refs["tab"..tab]) end
	tickLabels()
end

local function call(r,...)
	local ok, data = pcall(r.InvokeServer,r,...)
	if ok and type(data)=="table" then return data end
	return {why="Нет ответа сервера"}
end

function refresh()
	if busy or not gui.Enabled then dirty = true return end
	local epoch = version
	busy, dirty = true,false
	local data = call(hourRemote,"state")
	if version ~= epoch then return end
	local shop = call(remote,"state")
	if version ~= epoch then return end
	busy = false
	local drop = data.offers and (not hour or hour.hour ~= data.hour)
	if data.offers then hour = data _G.ShopSeenHour = hour.hour end
	if shop.resetAt then state = shop end
	if not data.offers or not shop.resetAt then
		retryAt = os.clock()+2
		dirty = true
		flash(data.why or shop.why or "Загрузка…")
	end
	render(false,drop)
end

function request(action,arg,button)
	if busy then return false end
	local epoch = version
	local offer = action=="buy" and hour.offers[arg]
	local source = action=="free" and refs.faucet or button
	busy = true
	local result
	if offer then
		result = call(hourRemote,"buy",hour.hour,arg,offer.id,offer.price)
	else
		result = call(remote,action,arg)
	end
	if version ~= epoch then return false end
	busy = false
	if result.quote then odds(result.quote) return true end
	if result.offers then hour = result _G.ShopSeenHour = hour.hour end
	if result.resetAt then state = result end
	if not result.ok then
		deny(result.why)
		if result.offers or result.resetAt then render(false) end
		return false
	end
	if action=="prompt" then return true end
	if modal then dismiss() end
	if source and source.Parent then
		V.flight(fx,source,offer and refs["tab1"] or refs.wallet,offer)
		if offer then V.flight(fx,source,refs.wallet) end
	end
	V.sound("purchase")
	render(false)
	if action=="pack" and state.pending then showPack()
	elseif action=="open" then flash("Карточки получены!")
	elseif action=="free" then flash("+"..C.free.amount.." Pirate Coins получено!")
	else flash(result.why or "Куплено: "..offer.name) end
	return true
end

function click(id,button)
	if modal then return end
	if id == "close" then close() return end
	if id:match("^tab") then tab = tonumber(id:sub(4)) render(true) return end
	if busy then return end
	if id == "refresh" then refresh()
	elseif id == "cards" then collection()
	elseif id == "event" then
		if state.pending then showPack()
		elseif state.left <= 0 then deny("Лимит на сегодня")
		elseif C.ready(C.pack) then request("odds")
		else odds() end
	elseif id == "free" then
		if state.nextFree > now() then deny("Награда ещё не готова") else request("free",nil,button) end
	elseif id:match("^hour") and hour then
		local i = tonumber(id:sub(5))
		local o = hour.offers[i]
		if o.bought or o.locked then deny(o.locked or "Этот предмет уже куплен")
		else request("buy",i,button) end
	else
		local item = id == C.pass.id and C.pass or C.products[id]
		if not C.ready(item) then deny("Только предпросмотр")
		elseif state.sold[id] or item == C.pass and state.freeAdUntil > 0 then deny("Уже куплено")
		else confirm(item) end
	end
end

_G.CloseShop = close
_G.OpenShop = function()
	if gui.Enabled then close() return end
	for _, fn in {"CloseInventory","CloseMerchantShop","CloseSurvivors"} do
		if _G[fn] then _G[fn]() end
	end
	version += 1
	tab,retryAt = 1,0
	state = {now=now(),cards={},sold={},nextFree=0,freeAdUntil=0,resetAt=math.huge}
	gui.Enabled = true
	render(true)
	refresh()
end

dim.Activated:Connect(function() if modal then dismiss() else close() end end)
player.CharacterAdded:Connect(close)
player:GetAttributeChangedSignal("Pirate"):Connect(tickLabels)
dim:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	if not gui.Enabled then return end
	if modal then dismiss() end
	render(false)
end)
Input.InputBegan:Connect(function(input)
	if not gui.Enabled then return end
	if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB then
		if modal then dismiss() else close() end
	elseif gamepad() and not Gui.SelectedObject then
		if modal then Gui:Select(modal) else focus(refs["tab"..tab]) end
	end
end)
RS:WaitForChild("ShopChanged").OnClientEvent:Connect(function(id)
	if not gui.Enabled then return end
	V.sound("purchase")
	if refs[id] then
		V.flight(fx,refs[id],refs.wallet)
		V.confetti(fx,refs[id].AbsolutePosition+refs[id].AbsoluteSize*.5-fx.AbsolutePosition)
	end
	dirty = true
	flash("Покупка получена!")
end)

while true do
	task.wait(.25)
	if not gui.Enabled then continue end
	tickLabels()
	if state.now < state.nextFree and now() >= state.nextFree
		or state.now < state.freeAdUntil and now() >= state.freeAdUntil then render(false) end
	if not busy and not modal and os.clock() >= retryAt
		and (dirty or not hour or hour.hour ~= math.floor(hourTime()/3600) or now() >= state.resetAt) then refresh() end
end
