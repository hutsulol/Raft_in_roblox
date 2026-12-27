local print, warn = (function() local RS = game:GetService("RunService") if RS:IsServer() then return print, warn end local P, W, Pl = print, warn, game:GetService("Players") local function ok() local p = Pl.LocalPlayer return p ~= nil and p:GetAttribute("DevLogs") == true end return function(...) if ok() then P(...) end end, function(...) if ok() then W(...) end end end)() -- DevLogs: клиентские логи видят только админы (флаг ставит DevLogFlag.server)
-- PlanterInteract.client.lua
-- ГРЯДКА: статус при наводке + полив/посадка/сбор ОДНИМ кликом (или тапом).
--
-- ⚠️ ЗАМЕНА ProximityPrompt.
-- Кнопка «E» над грядкой не нажимается пальцем и вдобавок писала текстом то,
-- что и так видно по модели. Здесь то же решение, что уже работает у мангала
-- (GrillFoodPlace): луч из-под курсора, статус-строка над хотбаром и одно
-- действие на все способы ввода.
--
-- Навигация — это статус-строка:
--   сухая грядка            → «Полейте грядку водой»
--   политая, пустая         → «Посадите что-то в грядку»
--   растёт                  → «Подождите, картофель ещё не вырос»
--   спелое                  → «Плод вырос! Можно собирать»
--
-- Состояние читаем из АТРИБУТОВ грядки (Watered / Crop / Ripe) — сервер их
-- публикует, репликация бесплатная, лишних ремоутов нет.

local Players              = game:GetService("Players")
local ReplicatedStorage     = game:GetService("ReplicatedStorage")
local RunService            = game:GetService("RunService")
local UserInputService      = game:GetService("UserInputService")
local ContextActionService  = game:GetService("ContextActionService")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local GamepadInput = require(ReplicatedStorage:WaitForChild("GamepadInput"))
local Target = require(ReplicatedStorage:WaitForChild("PlanterTarget"))

local gardenActionEvent = ReplicatedStorage:WaitForChild("GardenAction", 10)
if not gardenActionEvent then
	warn("[Грядка/клиент] нет ремоута GardenAction — грядки работать не будут")
	return
end

local RAY_DIST     = 250

local CROP_RU = { Potato = "картофель", Beet = "свёкла" }
local CROP_GROWN_RU = { Potato = "вырос", Beet = "выросла" }

-- ─── Статус-строка над хотбаром ───
-- Один в один как у мангала: без подложки, только текст с чёрным контуром,
-- прижат к полосе инвентаря.
local gui = Instance.new("ScreenGui")
gui.Name = "PlanterHint"
gui.ResetOnSpawn = false
gui.DisplayOrder = 8
gui.Enabled = false
gui.Parent = playerGui

-- Золотой контур квеста указывает дорогу. Зелёный показывает цель нажатия.
local hover = Instance.new("Highlight")
hover.Name = "PlanterHover"
hover.DepthMode = Enum.HighlightDepthMode.Occluded
hover.FillColor = Color3.fromRGB(100, 255, 155)
hover.FillTransparency = 0.65
hover.OutlineColor = Color3.fromRGB(160, 255, 190)
hover.Enabled = false
hover.Parent = gui

local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 1)
-- «родная» позиция у самого низа: HudDock умеет только поднимать, и от
-- хотбара строка встанет ровно над слотами (владелец отметил место)
label.Position = UDim2.new(0.5, 0, 1, -4)
label.Size = UDim2.fromOffset(420, 26)
label.BackgroundTransparency = 1
label.Font = Enum.Font.GothamBold
label.TextSize = 17
label.Text = ""
label.Parent = gui

local stroke = Instance.new("UIStroke")
stroke.Thickness = 2.5
stroke.Color = Color3.new(0, 0, 0)
stroke.Transparency = 0.15

-- ⚠️ Высота не числом, а от хотбара: 76 пикселей на широком экране попадали
-- прямо в полосу слотов («подсказка слишком низко»). То же правило, что у
-- лопаты, кирки и остальных строк — ReplicatedStorage/HudDock.
local HudDock = require(game:GetService("ReplicatedStorage"):WaitForChild("HudDock"))
-- вплотную над хотбаром; открыт диалог — поднимается над ним (владелец: «при
-- диалоге вообще не вижу подсказки»)
--[[ ⚠️ И НАД ПОДСКАЗКОЙ КРУЖКИ. С пресной водой в руках CupPurifier держит
     свою строку «Кликни по грядке, чтобы полить» в том же месте над хотбаром
     (и над рядом «Выпить/Вылить»), и наша «Полейте грядку водой» ложилась прямо
     на неё — текст поверх текста. Обходим её как препятствие: она видна — мы
     встаём над ней. Общим препятствием (registerObstacle) её делать нельзя: ряд
     кнопок кружки тоже стоит над препятствиями, и они начали бы прыгать друг
     над другом. ]]
local cupHintGui = playerGui:WaitForChild("CupHint", 5)
HudDock.keepAbove(label, 6, cupHintGui and cupHintGui:WaitForChild("HintText", 5) or nil)
stroke.Parent = label

-- ─── Курсор-лейка ───
-- Тот же приём, что у топора при рубке (StoneAxeClient): mouse.Icon показал бы
-- ассет в его исходном размере — огромным, — поэтому системный курсор прячем и
-- ведём за мышью свою картинку заданного размера.
local CURSOR_WATER_ASSET = "rbxassetid://90418580631248"
-- Крупнее топора (40): лейка читается хуже — у неё тонкий носик и дужка, которые
-- на сорока пикселях сливались в пятно.
local CURSOR_WATER_SIZE  = 58

-- Лейка и луч используют одну точку GetMouseLocation без вычитания верхней панели.
local cursorGui = Instance.new("ScreenGui")
cursorGui.Name = "PlanterCursor"
cursorGui.DisplayOrder = 1000
cursorGui.IgnoreGuiInset = true
cursorGui.ResetOnSpawn = false
cursorGui.Parent = playerGui

local waterCursor = Instance.new("ImageLabel")
waterCursor.Name = "WaterIcon"
waterCursor.AnchorPoint = Vector2.new(0.5, 0.5)
waterCursor.Size = UDim2.fromOffset(CURSOR_WATER_SIZE, CURSOR_WATER_SIZE)
waterCursor.BackgroundTransparency = 1
waterCursor.Image = CURSOR_WATER_ASSET
waterCursor.ScaleType = Enum.ScaleType.Fit
waterCursor.Visible = false
waterCursor.ZIndex = 100
waterCursor.Parent = cursorGui

local waterCursorOn = false
local function showWaterCursor(show, point)
	if show then waterCursor.Position = UDim2.fromOffset(point.X, point.Y) end
	if show == waterCursorOn then return end
	waterCursorOn = show
	-- ⚠️ MouseIconEnabled ТРОГАЕМ ТОЛЬКО НА ПЕРЕКЛЮЧЕНИИ.
	-- Свойство общее на весь клиент, и его же дёргает курсор топора. Если писать
	-- в него каждый кадр, два скрипта начнут спорить: один прячет системный
	-- курсор, другой тут же возвращает — и курсор мигает. Пишем лишь тогда, когда
	-- состояние реально сменилось.
	UserInputService.MouseIconEnabled = not show
	waterCursor.Visible = show
end

local COLOR_NEED  = Color3.fromRGB(255, 185, 110) -- нужно что-то сделать
local COLOR_WAIT  = Color3.fromRGB(210, 220, 235) -- просто ждать
local COLOR_READY = Color3.fromRGB(150, 255, 150) -- можно собирать

local function setHint(text, color)
	if not text then gui.Enabled = false return end
	label.Text = text
	label.TextColor3 = color
	gui.Enabled = true
end

-- ─── Грядка под точкой экрана ───
-- GetMouseLocation и TouchTapInWorld дают координаты от края экрана.
-- Mouse.X/Y уже учитывают отступ GUI: с ViewportPointToRay луч уходил выше.
local function aimPoint(camera, pad)
	if pad then return camera.ViewportSize / 2 end
	return UserInputService:GetMouseLocation()
end

local function planterAtPoint(camera, point)
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local char = player.Character
	if char then params.FilterDescendantsInstances = { char } end
	local hit = workspace:Raycast(ray.Origin, ray.Direction * RAY_DIST, params)
	local planter = Target.fromHit(hit and hit.Instance, workspace)
	if not planter then return nil, false end
	return planter, Target.inReach(planter, char and char:FindFirstChild("HumanoidRootPart"))
end

-- ─── Что писать ───
local function hintFor(planter, intent)
	if intent == "harvest" then
		return "Плод вырос! Можно собирать", COLOR_READY
	end
	if intent == "water" then
		return "Полейте грядку водой", COLOR_NEED
	end
	if intent == "plant" then
		return "Посадите что-то в грядку", COLOR_NEED
	end
	local crop = planter:GetAttribute("Crop")
	local name = CROP_RU[crop] or crop
	local grown = CROP_GROWN_RU[crop] or "вырос"
	return ("Подождите, %s ещё не %s"):format(name, grown), COLOR_WAIT
end

-- ─── Действие ───
local lastActAt = -math.huge
local tapPoint, tapUntil = nil, 0

local function click(camera, point)
	-- Цель проверяем заново даже до первого RenderStepped и при быстром переводе
	-- курсора. Любое попадание в грядку исключает еду, даже издалека и при росте.
	local planter, reachable = planterAtPoint(camera, point)
	local char = player.Character
	local tool = char and char:FindFirstChildWhichIsA("Tool")
	local seed = tool and tool.ManualActivationOnly and tool:GetAttribute("FoodResource")
	-- Далёкая грядка гасит клик только семени: удар и бросок оружием должны пройти.
	if planter and (reachable or seed) then
		local intent = Target.intent(planter)
		local now = os.clock()
		if reachable and intent and now - lastActAt >= 0.25 then
			lastActAt = now
			gardenActionEvent:FireServer("planterAct", planter, intent)
		end
		return Enum.ContextActionResult.Sink
	end

	-- Только семена FoodSystem требуют ручной активации. Само поедание,
	-- включая проверку мангала и списание предмета, осталось на сервере.
	if seed then
		tool:Activate()
		tool:Deactivate()
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

-- Привязка постоянная, ниже перехвата мангала. Не ждём кадра с наведением.
ContextActionService:BindActionAtPriority("PlanterClick", function(_, state, input)
	if state ~= Enum.UserInputState.Begin then return Enum.ContextActionResult.Pass end
	local camera = workspace.CurrentCamera
	if not camera then return Enum.ContextActionResult.Pass end
	return click(camera, aimPoint(camera, input.KeyCode == Enum.KeyCode.ButtonR2))
end, false, Enum.ContextActionPriority.High.Value,
	Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)

-- Один завершённый тап в мире. Не едим при движении камеры или нажатии на HUD.
UserInputService.TouchTapInWorld:Connect(function(point, processed)
	local camera = workspace.CurrentCamera
	if processed or not camera then return end
	tapPoint, tapUntil = point, os.clock() + 1
	click(camera, point)
end)

-- ⚠️ ЛЕЙКА ПОКАЗЫВАЕТСЯ, ТОЛЬКО КОГДА ПОЛИВ ДЕЙСТВИТЕЛЬНО СЛУЧИТСЯ.
-- Курсор обещает действие, поэтому условия ровно те же, что проверяет сервер
-- (PlanterService.PlanterInteract): земля сухая И в руках сосуд с ЧИСТОЙ водой.
-- Иначе иконка звала бы поливать грядку пустой кружкой — клик не сделал бы
-- ничего, кроме сообщения «набери чистую воду».
local function holdsFreshWater()
	local char = player.Character
	local tool = char and char:FindFirstChildWhichIsA("Tool")
	return tool ~= nil and tool:GetAttribute("CupState") == "fresh"
end

-- ─── Каждый кадр ───
RunService.RenderStepped:Connect(function()
	local camera = workspace.CurrentCamera
	local pad = GamepadInput.active()
	local touch = UserInputService:GetLastInputType() == Enum.UserInputType.Touch
	local point
	if camera then
		if touch then
			if os.clock() < tapUntil then point = tapPoint end
		else
			point = aimPoint(camera, pad)
		end
	end

	local planter, reachable
	if point then planter, reachable = planterAtPoint(camera, point) end
	hover.Adornee = reachable and planter or nil
	hover.Enabled = hover.Adornee ~= nil
	if not reachable then
		setHint(nil)
		showWaterCursor(false)
		return
	end

	local intent = Target.intent(planter)
	setHint(hintFor(planter, intent))
	showWaterCursor(not touch and not pad and intent == "water" and holdsFreshWater(), point)
end)
