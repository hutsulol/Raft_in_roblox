--------------------------------------------------------------------
-- ClassMenuUI.client.lua (лобби)
-- Экран классов: слева живой персонаж по пояс, справа имя, три коротких
-- бонуса и одна кнопка, ниже карточки всех классов в два ряда.
-- Персонаж стоит в самом лобби (SpawnHero), камера подлетает к нему.
-- Кто есть и что даёт — WeaponUpgradeConfig.Classes; фигуры — ClassFigure.

local Players           = game:GetService("Players")
local TweenService      = game:GetService("TweenService")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Layout = require(ReplicatedStorage:WaitForChild("LobbyLayout"))
local Theme = require(ReplicatedStorage:WaitForChild("LobbyMenuTheme"))
local Config = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local Figure = require(ReplicatedStorage:WaitForChild("ClassFigure"))
local Windows = require(ReplicatedStorage:WaitForChild("LobbyWindows"))
local classRemote = ReplicatedStorage:WaitForChild("ClassAction")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera    = workspace.CurrentCamera

local COIN_IMG = "rbxassetid://91804834134790"
local ROBUX    = "\u{E002}"          -- значок Robux в шрифте Roblox
local WHITE    = Color3.new(1, 1, 1)
local NAVY     = Color3.fromHex("16324f")
local RIM      = Color3.fromHex("2f5478")
local INK      = Color3.fromHex("0a1a2c")
local GREEN, BLUE, ORANGE = Color3.fromHex("35b93f"), Color3.fromHex("2a8fe0"), Color3.fromHex("f2a01d")
local STEEL    = Color3.fromHex("4a6076")

local classes = Config.Classes
local selected = 1
local isOpen = false

---------------------------------------------------------------- хелперы

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local function edge(parent, thickness, color, isText)
	return new("UIStroke", {
		Thickness = thickness, Color = color, LineJoinMode = Enum.LineJoinMode.Round,
		ApplyStrokeMode = isText and Enum.ApplyStrokeMode.Contextual or Enum.ApplyStrokeMode.Border,
	}, parent)
end
local function round(parent, r) new("UICorner", { CornerRadius = UDim.new(0, r) }, parent) end
local function text(parent, size, pos, box, align, color)
	local l = new("TextLabel", {
		BackgroundTransparency = 1, FontFace = Theme.numberFont, TextColor3 = color or WHITE,
		TextScaled = true, Position = pos, Size = box, ZIndex = 4, Text = "",
		TextXAlignment = align or Enum.TextXAlignment.Center,
	}, parent)
	new("UITextSizeConstraint", { MaxTextSize = size }, l)
	edge(l, math.max(2, size / 14), INK, true)
	return l
end
local function price(n)
	local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1 "):reverse()
	return (s:gsub("^ ", ""))
end
local function findFirstNamed(root, name)
	return root:FindFirstChild(name, true)
end

---------------------------------------------------------------- экран

local gui = new("ScreenGui", {
	Name = "ClassMenuGui", ResetOnSpawn = false, DisplayOrder = 110,
	ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)
-- затемнение под текстом лежит ниже нижней панели (её порядок 55), чтобы не гасить кнопки
local shadeGui = new("ScreenGui", {
	Name = "ClassMenuShade", ResetOnSpawn = false, DisplayOrder = 54, Enabled = false,
	ScreenInsets = Enum.ScreenInsets.None, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)
local shade = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromHex("08182c"), BorderSizePixel = 0 }, shadeGui)
local shadeGrad = new("UIGradient", {}, shade)

local root = new("Frame", { Name = "Root", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, gui)

-- персонажа можно крутить пальцем или мышью
local spinArea = new("TextButton", { Name = "Spin", Text = "", BackgroundTransparency = 1, AutoButtonColor = false, Selectable = false, ZIndex = 1 }, root)

-- правая колонка в эталонных пикселях, под экран её тянет один UIScale
local COL_W, COL_H = 560, 454
local column = new("Frame", { Name = "Column", BackgroundTransparency = 1, Size = UDim2.fromOffset(COL_W, COL_H) }, root)
local columnScale = new("UIScale", {}, column)
local LEFT = Enum.TextXAlignment.Left

local info = {}   -- строки, которые влетают по очереди
local function slot(y, h)
	local f = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(COL_W, h) }, column)
	table.insert(info, { frame = f, y = y })
	return f
end
local title = text(slot(0, 62), 54, UDim2.new(), UDim2.new(1, -56, 1, 0), LEFT)
local perks = {}
for i = 1, 3 do
	local f = slot(70 + (i - 1) * 45, 42)
	perks[i] = {
		value = text(f, 36, UDim2.new(), UDim2.fromOffset(170, 42), Enum.TextXAlignment.Right),
		what = text(f, 23, UDim2.fromOffset(188, 3), UDim2.fromOffset(COL_W - 188, 36), LEFT),
	}
end

local actionSlot = slot(216, 62)
local action = new("TextButton", {
	Name = "Action", Text = "", AutoButtonColor = false, Size = UDim2.new(1, 0, 1, -6), BackgroundColor3 = GREEN, ZIndex = 3,
}, actionSlot)
round(action, 15)
local actionScale = new("UIScale", {}, action)
local under = new("Frame", { Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 1, -6), BorderSizePixel = 0, ZIndex = 2 }, actionSlot)
round(under, 15)
local actionRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4 }, action)
new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder,
}, actionRow)
local coin = new("ImageLabel", { BackgroundTransparency = 1, Image = COIN_IMG, Size = UDim2.fromOffset(36, 36), ZIndex = 4 }, actionRow)
local actionText = new("TextLabel", {
	BackgroundTransparency = 1, FontFace = Theme.numberFont, TextSize = 30, TextColor3 = WHITE, LayoutOrder = 2,
	AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 40), ZIndex = 4, Text = "",
}, actionRow)
edge(actionText, 2.4, INK, true)

-- карточки
local CARD_W, CARD_H, PER_ROW = 84, 69, 6
local cards = {}
for i, c in ipairs(classes) do
	local color = Color3.fromHex(c.color)
	local col, row = (i - 1) % PER_ROW, (i - 1) // PER_ROW
	local card = new("TextButton", {
		Name = c.id, Text = "", AutoButtonColor = false, BackgroundColor3 = NAVY, ZIndex = 3,
		AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(CARD_W, CARD_H),
		Position = UDim2.fromOffset(CARD_W / 2 + col * (COL_W - CARD_W) / (PER_ROW - 1), 300 + CARD_H / 2 + row * (CARD_H + 16)),
	}, column)
	round(card, 12)
	local border = edge(card, 2.5, RIM)
	local scale = new("UIScale", {}, card)
	-- портрет обрезан до лица
	local clip = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, ZIndex = 4 }, card)
	local face = new("ImageLabel", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 1),
		Size = UDim2.fromOffset(104, 104), ScaleType = Enum.ScaleType.Fit, ZIndex = 4,
	}, clip)
	local badge
	if c.robux then
		badge = new("TextLabel", {
			AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 7, 1, 7), Size = UDim2.fromOffset(26, 26),
			BackgroundColor3 = ORANGE, FontFace = Theme.numberFont, Text = ROBUX, TextSize = 18, TextColor3 = WHITE, ZIndex = 6,
		}, card)
		round(badge, 13)
	end
	cards[i] = { button = card, border = border, scale = scale, face = face, badge = badge, color = color }
end

local closeBtn = new("ImageButton", {
	Name = "Close", AnchorPoint = Vector2.new(1, 0), BackgroundTransparency = 1, Image = Config.CLOSE_ICON,
	ScaleType = Enum.ScaleType.Fit, AutoButtonColor = false, ZIndex = 8,
}, root)

---------------------------------------------------------------- состояние

local actionMode
local function refreshAction()
	local c = classes[selected]
	local level = Config.classLevelOf(player, c.id)
	coin.Visible = false
	local color, label
	if Config.selectedClassOf(player) == c.id then actionMode, color, label = nil, STEEL, "ТВОЙ КЛАСС"
	elseif level > 0 then actionMode, color, label = "select", BLUE, "ВЫБРАТЬ"
	elseif c.soon then
		actionMode, color = nil, c.robux and ORANGE:Lerp(STEEL, 0.45) or STEEL
		label = c.robux and (ROBUX .. " " .. price(c.robux) .. "  ·  СКОРО") or "СКОРО"
	else
		actionMode, color, label = "buy", GREEN, price(Config.classPriceFor(c, 0) or 0)
		coin.Visible = true
	end
	action.BackgroundColor3 = color
	under.BackgroundColor3 = color:Lerp(Color3.new(0, 0, 0), 0.45)
	actionText.Text = label
end
local function refreshCards()
	for i, k in ipairs(cards) do
		local on = i == selected
		k.button.BackgroundColor3 = on and k.color or NAVY
		k.border.Color = on and WHITE or RIM
		k.border.Thickness = on and 4 or 2.5
		k.button.ZIndex = on and 5 or 3
		k.face.ImageColor3 = on and WHITE or Color3.fromRGB(200, 208, 220)
		if k.face.Image == "" then k.face.Image = Figure.portrait(classes[i].id) end
		TweenService:Create(k.scale, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = on and 1.12 or 1 }):Play()
	end
end
local function refreshInfo(animate)
	local c = classes[selected]
	title.Text = c.name
	for i, p in ipairs(perks) do
		p.value.Text, p.what.Text = c.perks[i][1], c.perks[i][2]
		p.value.TextColor3 = Color3.fromHex(c.color)
	end
	refreshAction()
	for i, s in ipairs(info) do
		local home = UDim2.fromOffset(0, s.y)
		if s.tween then s.tween:Cancel() end
		if animate then
			s.frame.Position = UDim2.fromOffset(70, s.y)
			s.tween = TweenService:Create(s.frame, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, (i - 1) * 0.04), { Position = home })
			s.tween:Play()
		else
			s.frame.Position = home
		end
	end
end

local busyClient = false
local function invokeClass(what, id)
	if busyClient then return end
	busyClient = true
	task.spawn(function()
		local ok, res = pcall(classRemote.InvokeServer, classRemote, what, id)
		busyClient = false
		if ok and type(res) == "table" and res.ok then return refreshAction() end
		actionText.Text = tostring(ok and type(res) == "table" and res.err or "ОШИБКА")
		task.delay(1.6, refreshAction)
	end)
end
local function shake()
	for i, x in ipairs({ -9, 8, -5, 0 }) do
		task.delay((i - 1) * 0.06, function() action.Position = UDim2.fromOffset(x, 0) end)
	end
end
action.Activated:Connect(function()
	if actionMode then invokeClass(actionMode, classes[selected].id) else shake() end
end)
action.MouseButton1Down:Connect(function() actionScale.Scale = 0.97 end)
action.MouseButton1Up:Connect(function() actionScale.Scale = 1 end)
action.MouseLeave:Connect(function() actionScale.Scale = 1 end)
player.AttributeChanged:Connect(function(n)
	if isOpen and (n == Config.CLASS_SELECTED_ATTR or string.sub(n, 1, #Config.CLASS_LEVEL_PREFIX) == Config.CLASS_LEVEL_PREFIX) then
		refreshAction()
	end
end)

---------------------------------------------------------------- сцена

local spawnHero, cameraClass
local previewFolder = new("Folder", { Name = "ClassMenuPreview" }, workspace)

-- ─── ДЫМ ПРИ СМЕНЕ КЛАССА ───
-- ⚠️ ЭТО ЧАСТИЦЫ, А НЕ КАРТИНКА-ФЛИПБУК. Не возвращать спрайт-лист.
-- Раньше здесь крутился спрайт-лист дыма в BillboardGui. Плоский кадр,
-- всегда развёрнутый к камере, читался именно как наклейка: у облака
-- был силуэт, а герой оказывался ЗА ним или ПЕРЕД ним, но не внутри.
-- ParticleEmitter решает обе проблемы разом: десятки полупрозрачных
-- клубов перекрываются (никаких границ), рождаются в объёме вокруг
-- фигуры (часть рисуется перед героем, часть за ним) и живут каждый
-- свою жизнь — это и читается как дым.
--
-- Текстура — встроенная в движок (rbxasset://), поэтому не требует
-- загрузки и модерации и не может отвалиться. Если захочется своей —
-- поменять SMOKE_TEXTURE на rbxassetid:// ОДИНОЧНОГО клуба (не на
-- спрайт-лист: эмиттер не умеет листать кадры).
local SMOKE_TEXTURE  = "rbxasset://textures/particles/smoke_main.dds"
local SMOKE_COUNT    = 13                         -- частиц в залпе
local SMOKE_UP       = 2.4                        -- студов выше верха SpawnHero (центр фигуры)
local SMOKE_VOLUME   = Vector3.new(2.2, 3.4, 2.2) -- объём, в котором рождаются частицы
local SMOKE_LIFE     = NumberRange.new(0.34, 0.58)
local SMOKE_SPEED    = NumberRange.new(4, 8)      -- начальная скорость разлёта
local SMOKE_DRAG     = 6                          -- торможение: рывок и зависание
local SMOKE_SPIN     = NumberRange.new(-110, 110)
local SMOKE_MIN_A    = 0.58                       -- прозрачность в самый плотный момент
local SMOKE_COVER    = 0.13                       -- сек: пока прячем модель

local smokePart, smokeEmitter

local function ensureSmoke()
	if smokePart and smokePart.Parent then return true end
	if not spawnHero then return false end

	smokePart = Instance.new("Part")
	smokePart.Name = "ClassSmoke"
	smokePart.Size = SMOKE_VOLUME
	smokePart.Transparency = 1
	smokePart.Anchored = true
	smokePart.CanCollide = false
	smokePart.CanQuery = false
	smokePart.CanTouch = false
	smokePart.CastShadow = false
	smokePart.CFrame = CFrame.new(spawnHero.Position + Vector3.new(0, spawnHero.Size.Y / 2 + SMOKE_UP, 0))
	smokePart.Parent = previewFolder

	local e = Instance.new("ParticleEmitter")
	e.Name = "Puff"
	e.Texture = SMOKE_TEXTURE
	e.Rate = 0                        -- только залпом, через Emit
	e.Lifetime = SMOKE_LIFE
	e.Speed = SMOKE_SPEED
	e.Drag = SMOKE_DRAG
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = SMOKE_SPIN
	e.Color = ColorSequence.new(Color3.new(1, 1, 1))
	e.LightEmission = 0.12
	e.LightInfluence = 0
	e.EmissionDirection = Enum.NormalId.Top
	-- частицы рождаются во всём объёме парта и летят наружу: облако
	-- обволакивает фигуру, а не висит перед ней одной стенкой
	e.Shape = Enum.ParticleEmitterShape.Sphere
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	-- растут и расплываются, как настоящий клуб
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.1),
		NumberSequenceKeypoint.new(0.45, 2.3),
		NumberSequenceKeypoint.new(1, 3.2),
	})
	-- быстро проявляются, долго тают
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.12, SMOKE_MIN_A),
		NumberSequenceKeypoint.new(0.55, SMOKE_MIN_A + 0.20),
		NumberSequenceKeypoint.new(1, 1),
	})
	-- Enabled оставляем true, а поток гасим через Rate = 0: Emit() надёжно
	-- работает только у включённого эмиттера, при этом сам по себе он
	-- ничего не сыплет
	e.Enabled = true
	e.Parent = smokePart

	smokeEmitter = e
	return true
end

local function stopSmokePuff()
	if smokeEmitter then smokeEmitter:Clear() end
end

local function playSmokePuff()
	if not ensureSmoke() then return end
	smokeEmitter:Clear()
	smokeEmitter:Emit(SMOKE_COUNT)
end


-- место под персонажем: верх SpawnHero, лицом туда, где стояла камера витрины
local function stage()
	local at = spawnHero.Position + Vector3.new(0, spawnHero.Size.Y / 2, 0)
	local to = cameraClass and cameraClass.Position or at + spawnHero.CFrame.LookVector * 6
	return CFrame.lookAt(at, Vector3.new(to.X, at.Y, to.Z))
end

local FOV = 40
local savedFov
local camTween
local portrait, previewPoint = false, Vector2.zero
local heroYaw = 0      -- доворот к камере: она стоит чуть сбоку
local function frameClass(duration)
	if not spawnHero then return end
	local viewport, center = Layout.projection(previewPoint)
	local floor = stage()
	local slope = math.tan(math.rad(FOV / 2))
	local aspect = viewport.X / viewport.Y
	-- по высоте видно от бёдер до шляпы; по ширине персонаж не вылезает за свою половину
	local distance = math.max(5.2 / 2 / slope, 5 / 2 / (slope * aspect * (portrait and 1 or 0.52)))
	local focus = floor.Position + Vector3.new(0, portrait and 3.4 or 3.95, 0)
	local base = CFrame.lookAt(focus + floor.LookVector * distance, focus)
	local perPixel = 2 * slope * distance / viewport.Y
	local shift = (viewport.X / 2 - center.X) * perPixel
	heroYaw = math.atan2(shift, distance) * 0.8
	local target = base * CFrame.new(shift, (center.Y - viewport.Y / 2) * perPixel, 0)
	if camTween then camTween:Cancel() end
	camTween = TweenService:Create(camera, TweenInfo.new(duration, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
		{ CFrame = target, FieldOfView = FOV })
	camTween:Play()
end

local hero, heroConn
local dragYaw, spinFrom, spinAt = 0, 0, 0
local SPIN_TIME = 0.5
local function placeHero(now)
	-- появляется с разворота: быстро в начале, мягко в конце
	local u = math.clamp((now - spinAt) / SPIN_TIME, 0, 1)
	hero.place(stage() * CFrame.Angles(0, heroYaw + dragYaw + spinFrom * (1 - u) ^ 3, 0))
end
local function clearPreview()
	stopSmokePuff()
	if heroConn then heroConn:Disconnect() heroConn = nil end
	if hero then hero.destroy() hero = nil end
end
local function spawnPreview(animate)
	clearPreview()
	if not spawnHero then return end
	local id = classes[selected].id
	hero = Figure.new(id)
	if not hero then warn("[Классы] в ClassFigures нет модели " .. id) return end
	dragYaw = 0
	spinFrom, spinAt = animate and math.rad(230) or 0, os.clock()
	placeHero(spinAt)
	hero.model.Parent = previewFolder
	hero.play("Show_Select")
	if animate then playSmokePuff() end
	heroConn = RunService.PreSimulation:Connect(function()
		local now = os.clock()
		placeHero(now)
		hero.step(now)
	end)
end

local drag
spinArea.InputBegan:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then drag = i.Position.X end
end)
UserInputService.InputChanged:Connect(function(i)
	if drag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
		dragYaw += (i.Position.X - drag) * 0.012
		drag = i.Position.X
	end
end)
UserInputService.InputEnded:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then drag = nil end
end)

local savedCF
local camTaken = false
local restoreToken = 0
local function moveCameraToDisplay()
	camera = workspace.CurrentCamera -- живая камера (движок мог её заменить)
	-- точка возврата общая с арсеналом: пришли оттуда — вернёмся туда же, к персонажу
	if camera.CameraType ~= Enum.CameraType.Scriptable then _G.LobbyCameraHome = camera.CFrame end
	savedCF = _G.LobbyCameraHome
	savedFov = savedFov or camera.FieldOfView
	restoreToken += 1 -- гасит любой отложенный возврат управления
	camera.CameraType = Enum.CameraType.Scriptable
	camTaken = true
	-- ⚠️ ОТМЕЧАЕМСЯ ХОЗЯИНОМ КАМЕРЫ (см. пояснение у restoreCamera ниже).
	_G.LobbyCameraOwner = "Classes"
	frameClass(0.7)
end

-- НАДЁЖНО вернуть камеру персонажу: всегда Custom + текущий живой Humanoid.
-- Не завязано на Completed твина (Cancel его НЕ вызывает — из-за этого раньше
-- камера могла залипнуть в Scriptable, если твин прерывался).
local function bindCameraToChar()
	camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	local char = player.Character
	local hum = char and char:FindFirstChildWhichIsA("Humanoid")
	if hum then camera.CameraSubject = hum end
end

--[[ ⚠️ КАМЕРА ОДНА НА ВСЕ МЕНЮ — У НЕЁ ДОЛЖЕН БЫТЬ ХОЗЯИН.
     Переход из одного меню-витрины в другое шёл так: панель закрывала первое,
     то возвращало камеру персонажу отложенным вызовом (иначе она залипала в
     Scriptable), а второе тем временем уже увозило её к своей витрине. Через
     полсекунды срабатывал отложенный возврат ПЕРВОГО меню и утаскивал камеру
     обратно к игроку — при открытом втором меню.
     Поэтому у камеры теперь есть хозяин: кто её взял, тот и записан в
     _G.LobbyCameraOwner. Возвращать её имеет право только текущий хозяин;
     чужой отложенный возврат видит, что владелец сменился, и молчит. ]]
local function restoreCamera(fast)
	if not camTaken then return end
	camTaken = false
	if _G.LobbyCameraOwner ~= "Classes" then
		-- камеру уже увело другое меню — не трогаем её вовсе
		camTaken = false
		return
	end
	_G.LobbyCameraOwner = nil
	camera = workspace.CurrentCamera
	if camTween then camTween:Cancel() end
	restoreToken += 1
	local fov = savedFov or 70
	savedFov = nil
	if fast then camera.FieldOfView = fov return end   -- следующее меню само ведёт камеру
	local myToken = restoreToken
	if savedCF then
		camTween = TweenService:Create(camera,
			TweenInfo.new(0.4, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
			{ CFrame = savedCF, FieldOfView = fov })
		camTween:Play()
	end
	-- принудительно отдаём камеру персонажу через ~0.42с, ДОИГРАЛ твин или нет;
	-- токен отменяет возврат, если за это время меню открыли снова
	task.delay(0.42, function()
		if myToken ~= restoreToken then return end
		-- за эти полсекунды камеру мог забрать сосед — тогда возврат не наш
		if _G.LobbyCameraOwner ~= nil then return end
		camera.FieldOfView = fov
		bindCameraToChar()
	end)
end

-- заморозка передвижения (пока смотрим на витрину — чтобы персонаж не ушёл)
local savedWS, savedJP, savedJH, savedAuto
local function freezePlayer()
	local char = player.Character
	local hum = char and char:FindFirstChildWhichIsA("Humanoid")
	if not hum then return end
	savedWS, savedJP, savedJH, savedAuto = hum.WalkSpeed, hum.JumpPower, hum.JumpHeight, hum.AutoRotate
	hum.WalkSpeed = 0
	hum.JumpPower = 0
	hum.JumpHeight = 0
	hum.AutoRotate = false
end
local function unfreezePlayer()
	local char = player.Character
	local hum = char and char:FindFirstChildWhichIsA("Humanoid")
	if not hum then return end
	hum.WalkSpeed = savedWS or 16
	hum.JumpPower = savedJP or 50
	hum.JumpHeight = savedJH or 7.2
	hum.AutoRotate = savedAuto ~= false
end

-- приводим найденный инстанс к BasePart (если это Model — берём PrimaryPart
-- или первый BasePart), чтобы .Position / .Size / .CFrame были доступны
local function asPart(inst)
	if not inst then return nil end
	if inst:IsA("BasePart") then return inst end
	if inst:IsA("Model") then
		return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
	end
	return nil
end

local function resolveWorldRefs()
	-- освежаем камеру: движок мог заменить workspace.CurrentCamera на старте,
	-- и закэшированный при загрузке аплинк указывал бы на «мёртвую» камеру
	camera = workspace.CurrentCamera
	-- ждём парты (первый вход может случиться до их репликации на клиент);
	-- fallback — рекурсивный поиск, если они вложены в модель/папку
	spawnHero = asPart(workspace:WaitForChild("SpawnHero", 5)) or asPart(findFirstNamed(workspace, "SpawnHero"))
	cameraClass = asPart(workspace:WaitForChild("Camera_Class", 5)) or asPart(findFirstNamed(workspace, "Camera_Class"))
	if not spawnHero then warn("[ClassMenuUI] SpawnHero не найден в Workspace") end
	if not cameraClass then warn("[ClassMenuUI] Camera_Class не найден в Workspace") end
end

-- орб AbilityOrb: буква E открывает меню; пока меню открыто — орб и ВСЕ
-- его потомки прячутся (Transparency=1 / Enabled=false), т.к. на его месте
-- (SpawnHero) стоит превью-персонаж
local abilityOrb, orbPrompt, orbVisState

local function setOrbVisible(visible)
	if orbVisState then
		for inst, s in pairs(orbVisState) do
			if inst and inst.Parent then
				if s.prop == "Transparency" then
					inst.Transparency = visible and s.val or 1
				else -- Enabled: частицы/лучи/гуи/свет
					inst.Enabled = visible and s.val or false
				end
			end
		end
	end
	if orbPrompt then orbPrompt.Enabled = visible end
end


local function pick(i, animate)
	selected = i
	refreshCards()
	refreshInfo(animate)
	spawnPreview(animate)
end
local function indexOf(id)
	for i, c in ipairs(classes) do if c.id == id then return i end end
	return nil
end
for i, k in ipairs(cards) do
	k.button.Activated:Connect(function() if i ~= selected then pick(i, true) end end)
	k.button.MouseEnter:Connect(function()
		if i ~= selected then TweenService:Create(k.scale, TweenInfo.new(0.12), { Scale = 1.05 }):Play() end
	end)
	k.button.MouseLeave:Connect(function()
		if i ~= selected then TweenService:Create(k.scale, TweenInfo.new(0.12), { Scale = 1 }):Play() end
	end)
end

-- id: открыть сразу на этом классе (нажали на персонажа в лобби)
local function openMenu(id)
	local wanted = type(id) == "string" and indexOf(id)
	if isOpen then
		if wanted and wanted ~= selected then pick(wanted, true) end
		return
	end
	isOpen = true
	resolveWorldRefs()
	root.Visible = true
	shadeGui.Enabled = true
	freezePlayer()
	moveCameraToDisplay()
	pick(wanted or indexOf(Config.selectedClassOf(player)) or selected, true)
	setOrbVisible(false)
end

-- fast = true: переходим в другое меню, камеру заберёт оно
local function closeMenu(fast)
	if not isOpen then return end
	isOpen = false
	drag = nil
	root.Visible = false
	shadeGui.Enabled = false
	clearPreview()
	restoreCamera(fast == true)
	unfreezePlayer()
	setOrbVisible(true)
end
closeBtn.Activated:Connect(function() closeMenu() end)

-- Нижняя панель, персонажи в лобби и орб открывают экран через LobbyWindows.
_G.OpenLobbyMenu_Classes = openMenu
_G.CloseLobbyMenu_Classes = closeMenu

---------------------------------------------------------------- триггер по орбу (E)

task.spawn(function()
	local orb = workspace:WaitForChild("AbilityOrb", 20) or findFirstNamed(workspace, "AbilityOrb")
	if not orb then
		warn("[ClassMenuUI] AbilityOrb не найден в Workspace")
		return
	end
	abilityOrb = orb

	-- запоминаем исходную видимость орба и всех потомков (для восстановления)
	orbVisState = {}
	local function cap(inst)
		if inst:IsA("BasePart") or inst:IsA("Decal") or inst:IsA("Texture") then
			orbVisState[inst] = { prop = "Transparency", val = inst.Transparency }
		elseif inst:IsA("ParticleEmitter") or inst:IsA("Trail") or inst:IsA("Beam")
			or inst:IsA("SurfaceGui") or inst:IsA("BillboardGui") or inst:IsA("Light") then
			orbVisState[inst] = { prop = "Enabled", val = inst.Enabled }
		end
	end
	cap(orb)
	for _, d in ipairs(orb:GetDescendants()) do cap(d) end

	-- промпт «нажми E»
	local prompt = orb:FindFirstChildWhichIsA("ProximityPrompt")
	if not prompt then
		prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Классы"
		prompt.ObjectText = ""
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = 14
		prompt.Parent = orb
	end
	orbPrompt = prompt

	-- если меню уже открыто к моменту инициализации — сразу прячем орб
	if isOpen then setOrbVisible(false) end

	prompt.Triggered:Connect(function(plr)
		if plr ~= player then return end
		if isOpen then closeMenu() else Windows.open("Classes") end
	end)
end)

---------------------------------------------------------------- раскладка

local function relayout()
	local size = gui.AbsoluteSize
	if size.X < 2 or size.Y < 2 then return end
	local m = Layout.metrics(size)
	local gap = 12 * math.max(m.scale, 0.6)
	portrait = m.portrait
	local top, bottom = m.pad + gap, m.navTop - gap
	local scale
	if portrait then
		scale = math.min((m.width - 2 * gap) / COL_W, (bottom - top) * 0.56 / COL_H)
		column.Position = UDim2.fromOffset(m.axis - COL_W * scale / 2, bottom - COL_H * scale)
		previewPoint = Vector2.new(m.axis, top + (bottom - COL_H * scale - top) / 2)
		spinArea.Size = UDim2.fromOffset(size.X, bottom - COL_H * scale)
		shadeGrad.Rotation = 90
	else
		scale = math.min((m.width * 0.47 - gap) / COL_W, (bottom - top) / COL_H, 1.35)
		column.Position = UDim2.fromOffset(size.X - m.pad - gap * 1.5 - COL_W * scale, top + (bottom - top - COL_H * scale) / 2)
		previewPoint = Vector2.new(m.pad + m.width * 0.26, size.Y / 2)
		spinArea.Size = UDim2.fromOffset(size.X * 0.5, m.navTop)
		shadeGrad.Rotation = 0
	end
	shadeGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 1),
		NumberSequenceKeypoint.new(0.62, 0.3), NumberSequenceKeypoint.new(1, 0.2),
	})
	columnScale.Scale = scale
	local d = math.max(36, 62 * m.scale)
	closeBtn.Size = UDim2.fromOffset(d, d)
	closeBtn.Position = UDim2.new(1, -m.pad - 10 * m.scale, 0, m.pad + 10 * m.scale)
	if _G.LobbyCameraOwner == "Classes" then frameClass(0.12) end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(relayout)
Layout.gamepad(root, function() return cards[selected].button end, closeMenu, "Classes")
relayout()
refreshCards()
refreshInfo(false)
task.spawn(function()
	Figure.preload()
	refreshCards()   -- портреты приходят вместе с моделями
end)
print("[ClassMenuUI] menu built OK")
