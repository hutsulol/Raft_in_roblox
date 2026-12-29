--------------------------------------------------------------------
-- ClassMenuUI.client.lua (лобби)
-- Экран классов: слева живой персонаж по пояс, справа имя, три коротких
-- бонуса и одна кнопка, ниже карточки всех классов в два ряда.
-- Персонаж стоит в самом лобби на левом островке: туда игроки не ходят,
-- за спиной пальмы, камни и море. Камера подлетает к нему.
-- Кто есть и что даёт — WeaponUpgradeConfig.Classes; фигуры — ClassFigure.

local Players           = game:GetService("Players")
local TweenService      = game:GetService("TweenService")
local RunService        = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Layout = require(ReplicatedStorage:WaitForChild("LobbyLayout"))
local Screen = require(ReplicatedStorage:WaitForChild("ShowcaseScreen"))
local Config = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local Figure = require(ReplicatedStorage:WaitForChild("ClassFigure"))
local Aura = require(ReplicatedStorage:WaitForChild("ClassAura"))
local Windows = require(ReplicatedStorage:WaitForChild("LobbyWindows"))
local Purchase = require(ReplicatedStorage:WaitForChild("ClassPurchase"))

local player    = Players.LocalPlayer
local camera    = workspace.CurrentCamera

local classes = Config.Classes
local selected = 1
local isOpen = false

---------------------------------------------------------------- хелперы

local function findFirstNamed(root, name)
	return root:FindFirstChild(name, true)
end

---------------------------------------------------------------- экран

local openMenu, closeMenu, pick, refreshAction, frameClass, act
local screenUI = Screen.create({
	name = "ClassMenuGui", key = "Classes", closeIcon = Config.CLOSE_ICON,
	rows = { { 70, 42 }, { 115, 42 }, { 160, 42 } }, actionY = 216, cards = classes,
	onPick = function(i) pick(i, true) end,
	onAction = function() act() end,
	onClose = function() closeMenu() end,
	refresh = function() refreshAction() end,
	onLayout = function() if _G.LobbyCameraOwner == "Classes" then frameClass(0.12) end end,
})
local perks = {}
for i, f in ipairs(screenUI.rows) do
	perks[i] = {
		value = Screen.text(f, 36, UDim2.new(), UDim2.fromOffset(170, 42), Screen.RIGHT),
		what = Screen.text(f, 23, UDim2.fromOffset(188, 3), UDim2.fromOffset(Screen.WIDTH - 188, 36), Screen.LEFT),
	}
end
-- портреты в карточках обрезаны до лица
local faces = {}
for i, k in ipairs(screenUI.cards) do
	faces[i] = Screen.new("ImageLabel", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 5),
		Size = UDim2.fromOffset(108, 108), ScaleType = Enum.ScaleType.Fit, ZIndex = 4,
	}, k.clip)
	if classes[i].robux then screenUI.badge(i, Screen.ROBUX) end
end

---------------------------------------------------------------- состояние

function refreshAction()
	local c = classes[selected]
	local state = Purchase.state(player, c)
	if state == "mine" then screenUI.setAction(Screen.STEEL, "ТВОЙ КЛАСС")
	elseif state == "select" then screenUI.setAction(Screen.BLUE, "ВЫБРАТЬ")
	elseif state == "robux" then screenUI.setAction(Screen.GREEN, "КУПИТЬ  " .. Screen.ROBUX .. " " .. Screen.price(c.robux))
	elseif state == "coins" then screenUI.setAction(Screen.GREEN, "КУПИТЬ", Config.classPriceFor(c, 0) or 0)
	else
		screenUI.setAction(c.robux and Screen.ORANGE:Lerp(Screen.STEEL, 0.45) or Screen.STEEL,
			c.robux and (Screen.ROBUX .. " " .. Screen.price(c.robux) .. "  ·  СКОРО") or "СКОРО")
	end
end
local function refreshCards()
	screenUI.select(selected)
	for i, face in ipairs(faces) do
		face.ImageColor3 = i == selected and Color3.new(1, 1, 1) or Color3.fromRGB(235, 238, 244)
		if face.Image == "" then face.Image = Figure.portrait(classes[i].id) end
	end
end
local function refreshInfo()
	local c = classes[selected]
	screenUI.title.Text = c.name
	for i, p in ipairs(perks) do
		p.value.Text, p.what.Text = c.perks[i][1], c.perks[i][2]
		p.value.TextColor3 = Color3.fromHex(c.color)
	end
	refreshAction()
end

local busyClient = false
function act()
	local c = classes[selected]
	local state = Purchase.state(player, c)
	if state == "mine" or state == "soon" then return screenUI.shake() end
	if busyClient then return end
	busyClient = true
	local ok, err = Purchase.act(player, c)
	busyClient = false
	if not ok then screenUI.fail(tostring(err or "ОШИБКА"))
	elseif state ~= "robux" then   -- за Robux праздник начнётся, когда класс придёт
		refreshAction()
		screenUI.celebrate()
	end
end
player.AttributeChanged:Connect(function(n)
	if isOpen and (n == Config.CLASS_SELECTED_ATTR or string.sub(n, 1, #Config.CLASS_LEVEL_PREFIX) == Config.CLASS_LEVEL_PREFIX) then
		refreshAction()
	end
end)

---------------------------------------------------------------- сцена

local spawnHero, cameraClass
local stage
local previewFolder = Screen.new("Folder", { Name = "ClassMenuPreview" }, workspace)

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
	smokePart.CFrame = stage() * CFrame.new(0, SMOKE_UP, 0)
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


-- место под персонажем: берег левого островка, лицом к камере. Высоту песка меряем лучом;
-- островок ещё не догрузился — стоим по-старому, на SpawnHero в каюте
local STAGE, STAGE_LOOK = Vector3.new(-9, -145, 47), Vector3.new(1, 0, 0.12).Unit
local stageCF
function stage()
	if stageCF then return stageCF end
	local hit = workspace:Raycast(STAGE, Vector3.new(0, -14, 0))
	if hit then
		stageCF = CFrame.lookAt(hit.Position, hit.Position + STAGE_LOOK)
		return stageCF
	end
	local at = spawnHero.Position + Vector3.new(0, spawnHero.Size.Y / 2, 0)
	local to = cameraClass and cameraClass.Position or at + spawnHero.CFrame.LookVector * 6
	return CFrame.lookAt(at, Vector3.new(to.X, at.Y, to.Z))
end

local FOV = 40
local savedFov
local camTween
local heroYaw = 0      -- доворот к камере: она стоит чуть сбоку
function frameClass(duration)
	if not spawnHero then return end
	local portrait = screenUI.portrait
	local viewport, center = Layout.projection(screenUI.previewPoint)
	local floor = stage()
	local slope = math.tan(math.rad(FOV / 2))
	local aspect = viewport.X / viewport.Y
	-- по высоте видно от пояса до шляпы; по ширине персонаж не вылезает за свою половину
	local distance = math.max(4.7 / 2 / slope, 4.4 / 2 / (slope * aspect * (portrait and 1 or 0.52)))
	local focus = floor.Position + Vector3.new(0, 4.05, 0)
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

-- солнце у персонажа за спиной: лицо подсвечивает мягкая лампа со стороны камеры
local fill = Instance.new("Part")
fill.Name, fill.Anchored, fill.CanCollide, fill.CanQuery, fill.CanTouch = "ClassFill", true, false, false, false
fill.Transparency, fill.Size = 1, Vector3.one
do
	local lamp = Instance.new("PointLight")
	lamp.Brightness, lamp.Range, lamp.Color, lamp.Shadows = 1.6, 13, Color3.fromRGB(255, 238, 214), false
	lamp.Parent = fill
end

local hero, heroConn, aura
local spinFrom, spinAt = 0, 0
local SPIN_TIME = 0.5
local function placeHero(now)
	-- появляется с разворота: быстро в начале, мягко в конце
	local u = math.clamp((now - spinAt) / SPIN_TIME, 0, 1)
	hero.place(stage() * CFrame.Angles(0, heroYaw + screenUI.dragX * 0.012 + spinFrom * (1 - u) ^ 3, 0))
end
local function clearPreview()
	stopSmokePuff()
	if heroConn then heroConn:Disconnect() heroConn = nil end
	if hero then hero.destroy() hero = nil end
	if aura then aura.destroy() aura = nil end
	fill.Parent = nil
end
local function spawnPreview(animate)
	clearPreview()
	if not spawnHero then return end
	local id = classes[selected].id
	hero = Figure.new(id)
	if not hero then warn("[Классы] в ClassFigures нет модели " .. id) return end
	screenUI.dragX = 0
	spinFrom, spinAt = animate and math.rad(230) or 0, os.clock()
	placeHero(spinAt)
	hero.model.Parent = previewFolder
	fill.CFrame = stage() * CFrame.new(-1.5, 5.5, -6)
	fill.Parent = previewFolder
	hero.play("Show_Select")
	-- аура за спиной: стоит на месте, даже когда персонажа крутят
	aura = Aura.new(id, previewFolder, stage() * CFrame.Angles(0, heroYaw, 0))
	if animate then playSmokePuff() end
	heroConn = RunService.PreSimulation:Connect(function()
		local now = os.clock()
		placeHero(now)
		hero.step(now)
		if aura then aura.step(now) end
	end)
end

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
	-- дальше другое меню: угол отдаём сразу, по нему оно строит свой кадр
	if fast then camera.FieldOfView = fov end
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


function pick(i, animate)
	selected = i
	refreshCards()
	refreshInfo()
	if animate then screenUI.slideIn() end
	spawnPreview(animate)
end
local function indexOf(id)
	for i, c in ipairs(classes) do if c.id == id then return i end end
	return nil
end
-- id: открыть сразу на этом классе (нажали на персонажа в лобби)
function openMenu(id)
	local wanted = type(id) == "string" and indexOf(id)
	if isOpen then
		if wanted and wanted ~= selected then pick(wanted, true) end
		return
	end
	isOpen = true
	resolveWorldRefs()
	screenUI.setVisible(true)
	freezePlayer()
	moveCameraToDisplay()
	pick(wanted or indexOf(Config.selectedClassOf(player)) or selected, true)
	setOrbVisible(false)
end

-- fast = true: переходим в другое меню, камеру заберёт оно
function closeMenu(fast)
	if not isOpen then return end
	isOpen = false
	screenUI.setVisible(false)
	clearPreview()
	restoreCamera(fast == true)
	unfreezePlayer()
	setOrbVisible(true)
end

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

screenUI.relayout()
refreshCards()
refreshInfo()
task.spawn(function()
	Figure.preload()
	refreshCards()   -- портреты приходят вместе с моделями
end)
print("[ClassMenuUI] menu built OK")
