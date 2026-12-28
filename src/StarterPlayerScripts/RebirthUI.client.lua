local RS = game:GetService("ReplicatedStorage")
local player = game:GetService("Players").LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local Tween = game:GetService("TweenService")
local D = require(RS:WaitForChild("RebirthDefs"))
local Hud = require(RS:WaitForChild("HudScale"))
local Sound = require(RS:WaitForChild("QuestSounds"))
local remote = RS:WaitForChild("Rebirth")
local gold, white, ice = Color3.fromHex("ffd23a"), Color3.new(1,1,1), Color3.fromHex("b6daf4")
local navy, blue, green = Color3.fromHex("0a2238"), Color3.fromHex("224c69"), Color3.fromHex("258a42")
local function new(kind, parent, props)
	local o = Instance.new(kind)
	for k,v in props do o[k] = v end
	o.Parent = parent
	return o
end

local function decorate(o, color)
	o.BackgroundColor3, o.BorderSizePixel = color, 0
	new("UICorner",o,{CornerRadius=UDim.new(0,12)})
	new("UIStroke",o,{ApplyStrokeMode=Enum.ApplyStrokeMode.Border,Thickness=2,Color=Color3.fromHex("020e1a")})
end

local pos = UDim2.fromOffset
local function label(parent,x,y,w,h,body,size,color,left)
	local t = new("TextLabel",parent,{
		Position=pos(x,y), Size=pos(w,h), BackgroundTransparency=1, Text=body,
		Font=Enum.Font.GothamBold, TextScaled=true, TextWrapped=true, TextColor3=color or white,
		TextXAlignment=left and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center,
	})
	new("UITextSizeConstraint",t,{MaxTextSize=size})
	return t
end

local function button(parent,x,y,w,h,body,fn,color)
	local b = new("TextButton",parent,{Position=pos(x,y),Size=pos(w,h),Text="",Active=fn ~= nil})
	decorate(b,fn and (color or green) or navy)
	new("UIGradient",b,{Rotation=90,Color=ColorSequence.new(white,Color3.fromHex("b3cde5"))})
	local title = label(b,5,4,w-10,h-8,body,18,fn and white or ice)
	if fn then b.Activated:Connect(fn) end
	return title
end

local gui = new("ScreenGui",pg,{Name="RebirthUI",DisplayOrder=9500,ResetOnSpawn=false,
	ZIndexBehavior=Enum.ZIndexBehavior.Sibling,Enabled=false})
gui:SetAttribute("ModalUI",true)
local dim = new("TextButton",gui,{Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.new(),Text="",
	BackgroundTransparency=.28,AutoButtonColor=false,Modal=true})
local panel = new("Frame",dim,{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5)})
decorate(panel,navy)
local scale = new("UIScale",panel,{})
local header = label(panel,18,10,295,36,"Ребёрты",28,gold,true)
header.Font = Enum.Font.GothamBlack
local bank = label(panel,319,11,172,34,"",21,white)
new("Frame",panel,{Position=pos(497,20),Size=pos(15,15),BackgroundColor3=gold,Rotation=45,BorderSizePixel=0})
local note = label(panel,18,49,504,39,"",17,ice,true)
local list = new("ScrollingFrame",panel,{Position=pos(12,96),Size=UDim2.new(1,-24,1,-166),
	ScrollBarThickness=6,ScrollBarImageColor3=ice,BorderSizePixel=0,BackgroundTransparency=1,
	ScrollingDirection=Enum.ScrollingDirection.Y})
local foot = new("Frame",panel,{Size=pos(512,52),Position=UDim2.new(0,14,1,-60),BackgroundTransparency=1})
local function fit()
	local v = dim.AbsoluteSize
	if v.X <= 0 or v.Y <= 0 then return end
	scale.Scale = math.min(math.max(.78,Hud.factor()),(v.X-16)/540,(v.Y-16)/354)
	panel.Size = pos(540, math.min(618,(v.Y-16)/scale.Scale))
end
dim:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
local state, timer, shopping, shown, selected
local function hide()
	gui.Enabled, shopping = false, false
end

local function enterShop()
	if not state.result then return end
	shopping = true
	remote:FireServer("shop")
end

local function summary(r, animate)
	local card = new("Frame",list,{Position=pos(4,4),Size=pos(500,210)})
	decorate(card,blue)
	label(card,15,7,250,36,"Прожито дней: "..r.days,21,white,true)
	local total = label(card,261,5,228,40,"+"..r.total.." ◆",32,gold)
	total.AnchorPoint = Vector2.new(.5,.5)
	total.Position = pos(375,25)
	local lines = {
		{"Пережитые ночи",r.nights},{"Капитанские ночи",r.bosses},
		{"Минимум с дня "..D.minDay,r.minimum},{"Шторм "..state.storm,r.storm},
		{"Первый забег",r.first},
	}
	for i, row in lines do
		label(card,15,45+i*30-30,362,28,row[1],17,ice,true)
		row[3] = label(card,384,45+i*30-30,100,28,"+"..row[2],19,gold)
	end
	if not animate then return end
	local start = os.clock()
	task.spawn(function()
		while card.Parent do
			local elapsed, sum = os.clock()-start, 0
			for i,row in lines do
				local n = math.round(row[2]*math.clamp((elapsed-(i-1)*.16)/.24,0,1))
				row[3].Text = "+"..n
				sum += n
			end
			total.Text = "+"..sum.." ◆"
			if elapsed >= .92 then break end
			task.wait()
		end
		if not card.Parent or r.total == 0 then return end
		Sound.play("Quest_RewardPop")
		local pop = new("UIScale",total,{Scale=1.18})
		Tween:Create(pop,TweenInfo.new(.4,Enum.EasingStyle.Back),{Scale=1}):Play()
	end)
end

local function render(reset)
	local a = state
	if not a then return end
	gui.Enabled = true
	fit()
	local scroll = reset and 0 or list.CanvasPosition.Y
	list:ClearAllChildren()
	foot:ClearAllChildren()
	timer = nil
	header.Text = a.result and "Итоги плавания" or "Ребёрты"
	bank.Text = "Баланс   "..a.balance
	note.Text = if a.result then "Постоянные бонусы начнут действовать в следующем забеге."
		elseif not a.buy then "Только просмотр. Покупки доступны в итогах и в первый день нового забега."
		elseif a.intro then "Ребёрты дают за пережитые ночи с третьего дня, на них покупают постоянные бонусы."
		else "День 1 • Купленные сейчас бонусы действуют уже в этом забеге."
	local y = 4
	if a.confirm or a.offer then
		local restart = a.confirm ~= nil
		header.Text = restart and "Начать заново?" or "Финал пройден!"
		note.Text = restart and "Забег завершится для всей команды. Каждый получит свои ребёрты." or
			"Вы пережили 30 ночей. В следующем забеге можно выбрать шторм до уровня "..a.unlocked.."."
		label(list,8,2,492,94,a.captain and "Закрыть все сохранения этого путешествия и подвести итоги?" or
			"Капитан решает, продолжать ли путешествие.",22,white)
		if a.captain then
			button(foot,0,0,206,48,"Продолжить",function() remote:FireServer("cancel") end,blue)
			button(foot,218,0,294,48,restart and "Да, начать заново" or "Завершить путешествие",
				function() remote:FireServer(restart and "confirm" or "finish",a.confirm) end)
		else
			button(foot,0,0,512,48,"Понятно",hide,blue)
		end
		list.CanvasSize = pos(0,100)
		return
	end
	if a.result then
		summary(a.result,not shown)
		shown = true
		y = 228
		timer = button(foot,0,0,246,48,"В лобби",function() remote:FireServer("lobby") end,blue)
		button(foot,258,0,254,48,"К бонусам  ↓",function()
			enterShop()
			list.CanvasPosition = Vector2.new(0,220)
		end)
	else
		if a.restart then
			button(foot,0,0,248,48,"Начать заново",function() remote:FireServer("restart") end,blue)
		end
		button(foot,a.restart and 260 or 0,0,a.restart and 252 or 512,48,a.buy and "В путь!" or "Закрыть",hide)
	end
	if a.choose and a.unlocked > 0 then
		selected = selected or 0
		local box = new("Frame",list,{Position=pos(4,y),Size=pos(500,104)})
		decorate(box,blue)
		local desc = label(box,10,5,480,34,"",16,ice)
		local val = label(box,78,43,80,48,"",23,gold)
		local function step(delta)
			selected = math.clamp(selected+delta,0,a.unlocked)
			val.Text = tostring(selected)
			desc.Text = ("Шторм • враги +%d%% с дня 4 • ребёрты +%d%%"):format(
				math.round(selected*D.storm.k*100),math.round(selected*D.storm.pts*100))
		end
		step(0)
		button(box,12,43,62,48,"−",function() step(-1) end,navy)
		button(box,162,43,62,48,"+",function() step(1) end,navy)
		button(box,239,43,249,48,"Выбрать на весь забег",function() remote:FireServer("storm",selected) end)
		y += 116
	end
	for _,u in D.up do
		local lv = a.levels[u.id]
		local price = u.cost[lv+1]
		local card = new("Frame",list,{Position=pos(4,y),Size=pos(500,99)})
		decorate(card,blue)
		label(card,14,5,250,29,u.n,20,white,true)
		label(card,263,7,103,23,string.rep("●",lv)..string.rep("○",#u.cost-lv),16,gold)
		label(card,14,36,350,24,u.e,16,ice,true)
		local effect = D.effect(u.id,lv)
		if price then effect ..= "  →  "..D.effect(u.id,lv+1) end
		label(card,14,62,350,29,effect,17,gold,true)
		local buy = a.buy and price and a.balance >= price
		button(card,367,21,121,58,price and ((a.buy and "Купить\n" or "")..price.." ◆") or "Макс.",
			buy and function()
				shopping = a.result ~= nil
				remote:FireServer("buy",u.id,lv)
			end or nil)
		y += 110
	end
	list.CanvasSize = pos(0,y)
	list.CanvasPosition = Vector2.new(0,scroll)
end

local function toast(body)
	local overlay = new("ScreenGui",pg,{DisplayOrder=12600,ResetOnSpawn=false})
	local box = new("Frame",overlay,{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.4),
		Size=UDim2.new(.9,0,0,76)})
	new("UISizeConstraint",box,{MaxSize=Vector2.new(490,76)})
	decorate(box,blue)
	local t = label(box,10,6,460,64,body,23,gold)
	t.Size = UDim2.new(1,-20,1,-12)
	local sc = new("UIScale",box,{Scale=.65})
	Tween:Create(sc,TweenInfo.new(.32,Enum.EasingStyle.Back),{Scale=1}):Play()
	task.delay(3,function() overlay:Destroy() end)
end

list:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
	if gui.Enabled and not shopping and state and state.result and list.CanvasPosition.Y > 30 then enterShop() end
end)
task.spawn(function()
	local refresh = 0
	while gui.Parent do
		if gui.Enabled and timer and state.deadline then
			local now = workspace:GetServerTimeNow()
			timer.Text = "В лобби  •  "..math.max(0,math.ceil(state.deadline-now)).." с"
			if shopping and now > refresh then
				refresh = now+10
				remote:FireServer("shop")
			end
		end
		task.wait(.3)
	end
end)

_G.OpenRebirth = function()
	if not state then toast("Данные ребёртов ещё не загружены") return end
	render(true)
end
remote.OnClientEvent:Connect(function(mode, data)
	if mode == "deadline" then state.deadline = data return end
	if mode == "results" then
		local wreck = pg:FindFirstChild("RaftGameOverGui")
		if wreck then wreck.Enabled = false end
	end
	if mode == "wind" then
		toast("Второе дыхание!\nПлот спасён и временно неуязвим")
		return
	elseif mode == "denied" then toast("Покупка не прошла. Проверь баланс.") return
	elseif mode == "error" then toast("Не удалось записать итоги. Проверь баланс при следующем входе.") return
	elseif mode == "failed" then toast("Переход не удался. Попробуй ещё раз.") return end
	if data then state = data end
	if mode == "hide" then hide() return end
	if mode == "state" and not gui.Enabled then return end
	render(mode ~= "state")
end)
remote:FireServer("ready")
