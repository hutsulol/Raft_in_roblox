--------------------------------------------------------------------
-- PirateBalanceHUD.client.lua (лобби)
-- Постоянный счётчик баланса «Pirate» слева снизу (иконка
-- пират-монеты + число), как в референсе. Значение — атрибут
-- игрока, его грузит WeaponUpgradeService из общей с игрой базы.
--------------------------------------------------------------------

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Layout = require(ReplicatedStorage:WaitForChild("LobbyLayout"))

local Config = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local COIN_IMG = "rbxassetid://91804834134790"

local function fmtNum(n)
	local s, out, count = tostring(n), "", 0
	for i = #s, 1, -1 do
		out = s:sub(i, i) .. out
		count += 1
		if count % 3 == 0 and i > 1 then out = " " .. out end
	end
	return out
end

local gui = Instance.new("ScreenGui")
gui.Name = "PirateBalanceHud"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
gui.DisplayOrder = 50
gui.Parent = playerGui

-- раскладка: [монета][число][+] — UIListLayout сам держит «+» вплотную
-- к последней цифре при любой длине числа (0 или 100 000)
local holder = Instance.new("Frame")
holder.Name = "Counter"
holder.BackgroundTransparency = 1
holder.AnchorPoint = Vector2.new(0, 1)
holder.Position = UDim2.new(0, 24, 1, -24)
holder.AutomaticSize = Enum.AutomaticSize.X
holder.Size = UDim2.fromOffset(0, 52)
holder.Parent = gui

--[[ ⚠️ СЧЁТЧИК ТЯНЕТСЯ ЗА РАЗМЕРОМ ОКНА.
     Всё внутри задано в пикселях под большой экран: на маленьком число
     наезжало на «+» и уходило за кромку. Правим одним UIScale на весь блок —
     иначе пришлось бы пересчитывать каждый шрифт и отступ по отдельности, и
     они всё равно разъехались бы при первой же правке.
     Насколько крупно рисовать — отдельный множитель ниже, чтобы не путать
     «влезает ли» с «какого размера задумано». ]]
local hudScale = Instance.new("UIScale")
hudScale.Parent = holder

local function refitHud()
	if gui.AbsoluteSize.X < 2 or gui.AbsoluteSize.Y < 2 then return end
	local m = Layout.metrics(gui.AbsoluteSize)
	local s = m.scale
	hudScale.Scale = 1.18 * s
	local x = m.pad + 18 * s
	if m.portrait then
		-- Above the thumbstick, on its own row on narrow screens.
		holder.Position = UDim2.fromOffset(x, m.pad + 64 + 54 * s)
	else
		holder.Position = UDim2.new(0, x, 1, -m.navBottom)
	end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refitHud)
refitHud()

-- ⚠️ Счётчик прячется, когда открыто меню: он лежит в своём ScreenGui и о
-- панелях ничего не знает, поэтому рисовался поверх них. Своего баланса меню
-- и так хватает — в магазине и прокачке он нарисован в шапке.
_G.SetLobbyBalanceVisible = function(v)
	gui.Enabled = v and true or false
end

local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.VerticalAlignment = Enum.VerticalAlignment.Center
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 10)
layout.Parent = holder

local coin = Instance.new("ImageLabel")
coin.Name = "Coin"
coin.BackgroundTransparency = 1
coin.Image = COIN_IMG
coin.ScaleType = Enum.ScaleType.Fit
coin.Size = UDim2.fromOffset(44, 44)
coin.LayoutOrder = 1
coin.Parent = holder

-- число: белое с чёрной обводкой и жёсткой тенью (стиль лобби-меню);
-- контейнер авторастягивается под текст
local textHolder = Instance.new("Frame")
textHolder.Name = "AmountHolder"
textHolder.BackgroundTransparency = 1
textHolder.AutomaticSize = Enum.AutomaticSize.X
textHolder.Size = UDim2.fromOffset(0, 52)
textHolder.LayoutOrder = 2
textHolder.Parent = holder

local shadow = Instance.new("TextLabel")
shadow.Name = "AmountShadow"
shadow.BackgroundTransparency = 1
shadow.FontFace = Font.fromEnum(Enum.Font.GothamBlack)
shadow.TextSize = 34
shadow.TextColor3 = Color3.new(0, 0, 0)
shadow.TextXAlignment = Enum.TextXAlignment.Left
shadow.AutomaticSize = Enum.AutomaticSize.X
shadow.Size = UDim2.fromOffset(0, 52)
shadow.Position = UDim2.fromOffset(0, 3)
shadow.Parent = textHolder

local strokeSh = Instance.new("UIStroke")
strokeSh.Thickness = 2
strokeSh.Color = Color3.new(0, 0, 0)
strokeSh.Parent = shadow

local amount = shadow:Clone()
amount.Name = "Amount"
amount.TextColor3 = Color3.new(1, 1, 1)
amount.Position = UDim2.fromOffset(0, 0)
amount.Parent = textHolder

-- «+» сразу за последней цифрой (позицию держит UIListLayout) —
-- открывает меню «Купить пираты»
local plusBtn = Instance.new("TextButton")
plusBtn.Name = "PlusButton"
plusBtn.Size = UDim2.fromOffset(36, 36)
plusBtn.BackgroundColor3 = Color3.fromHex("0d0d0d")
plusBtn.BorderSizePixel = 0
plusBtn.FontFace = Font.fromEnum(Enum.Font.GothamBlack)
plusBtn.Text = "+"
plusBtn.TextSize = 28
plusBtn.TextColor3 = Color3.new(1, 1, 1)
plusBtn.AutoButtonColor = false
plusBtn.LayoutOrder = 3
plusBtn.Parent = holder

local plusCorner = Instance.new("UICorner")
plusCorner.CornerRadius = UDim.new(0, 10)
plusCorner.Parent = plusBtn

local plusStroke = Instance.new("UIStroke")
plusStroke.Thickness = 3
plusStroke.Color = Color3.new(0, 0, 0)
plusStroke.Parent = plusBtn

plusBtn.MouseEnter:Connect(function() plusBtn.BackgroundColor3 = Color3.fromHex("2a2a2a") end)
plusBtn.MouseLeave:Connect(function() plusBtn.BackgroundColor3 = Color3.fromHex("0d0d0d") end)

plusBtn.Activated:Connect(function()
	local shopGui = playerGui:FindFirstChild("PirateShopGui")
	local overlay = shopGui and shopGui:FindFirstChild("Overlay")
	if overlay then
		overlay.Visible = true
	end
end)

-- «Набегание» числа при изменении баланса.
-- Длительность ФИКСИРОВАННАЯ: раньше догоняние было экспоненциальным (diff * dt*6)
-- и сходилось до разницы <1, поэтому время росло с числом разрядов — миллиардный
-- баланс крутился секунд по пять. Теперь любая сумма набегает за ANIM_TIME.
local ANIM_TIME = 0.35

local displayed, target = 0, 0
local animFrom, animT = 0, 0
local animConn
local gotFirstValue = false

local function setText(v)
	local text = fmtNum(math.floor(v + 0.5))
	amount.Text = text
	shadow.Text = text
end

local function applyBalance(v, instant)
	target = v
	if instant then
		if animConn then animConn:Disconnect() animConn = nil end
		displayed = v
		setText(v)
		return
	end
	animFrom, animT = displayed, 0
	if animConn then return end
	animConn = RunService.Heartbeat:Connect(function(dt)
		animT = math.min(ANIM_TIME, animT + dt)
		local a = animT / ANIM_TIME
		a = 1 - (1 - a) * (1 - a) -- ease-out
		displayed = animFrom + (target - animFrom) * a
		setText(displayed)
		if animT >= ANIM_TIME then
			displayed = target
			setText(displayed)
			animConn:Disconnect()
			animConn = nil
		end
	end)
end

player:GetAttributeChangedSignal(Config.BALANCE_ATTR):Connect(function()
	local v = player:GetAttribute(Config.BALANCE_ATTR) or 0
	-- ПЕРВОЕ значение — это загрузка из базы, а не заработок: показываем сразу.
	-- Иначе на каждом заходе баланс демонстративно «набегал» с нуля.
	applyBalance(v, not gotFirstValue)
	gotFirstValue = true
end)

-- атрибут мог успеть прийти до старта скрипта — тогда сразу рисуем настоящее число
local initial = player:GetAttribute(Config.BALANCE_ATTR)
if initial then
	gotFirstValue = true
	applyBalance(initial, true)
else
	setText(0)
end

print("[PirateBalanceHUD] started")
