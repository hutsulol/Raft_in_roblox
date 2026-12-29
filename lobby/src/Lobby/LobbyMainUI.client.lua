--[[
	ГЛАВНЫЙ ЭКРАН ЛОББИ — по хендоффу «Игровое лобби + окно Создать пати».

	Кнопка ИГРАТЬ, нижняя панель меню, кристалл валюты и модал «Создать пати»
	(тот же выбор размера, что открывается при входе в зону телепорта).

	⚠️ РАЗМЕРЫ СЧИТАЮТСЯ ОТ ОКНА, КАК В МАКЕТЕ, А НЕ ЗАДАЮТСЯ В ПИКСЕЛЯХ.
	Первый заход я собрал на фиксированных пикселях и сжал всё одним UIScale —
	и на экране получилось в разы мельче макета. В хендоффе каждый размер
	записан как clamp(min, доля ширины, max), и переносить надо именно это:
	иконки clamp(42, 4.8vw, 64), кристалл clamp(80, 7.5vw, 124) и так далее.
	Отсюда функции vw/vh/clamp ниже и общий relayout() на смену размера окна.

	⚠️ СЕРВЕРНЫЙ ПРОТОКОЛ НЕ ТРОГАЕМ.
	Создание пати уходит тем же сообщением: FireServer("createLobby", pad, N).
	Набор, отсчёт, резерв сервера и телепорт живут в LobbyServer.server.lua.

	⚠️ ЧУЖИЕ КНОПКИ ОТКРЫТИЯ ГАСИМ, А НЕ ПЕРЕПИСЫВАЕМ МЕНЮ.
	Магазин, классы, награды рисуют себе кнопку сами. Новая панель —
	единственный вход, поэтому старые кнопки спрятаны, а меню открываются
	через _G.OpenLobbyMenu_* (их выставляют сами меню).

	⚠️ ЧЕГО В ROBLOX НЕТ:
	  • clip-path (трапеция подложки, гексагон кристалла) — фигур нет;
	    подложка = прямоугольник с градиентом прозрачности, кристалл — под
	    подложка = картинка BAR_IMAGE, крестик — CROSS_IMAGE;
	  • box-shadow — свечение собрано из подложек, их прозрачность пульсирует;
	  • conic-gradient и letter-spacing — их нет вовсе.
]]

local Players           = game:GetService("Players")
local UserInputService  = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService      = game:GetService("TweenService")
local RunService        = game:GetService("RunService")
local TextService       = game:GetService("TextService")

local Layout = require(ReplicatedStorage:WaitForChild("LobbyLayout"))
local Windows = require(ReplicatedStorage:WaitForChild("LobbyWindows"))
local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local lobbyEvent = ReplicatedStorage:WaitForChild("LobbyEvent", 30)
if not lobbyEvent then
	warn("[ЛоббиUI] нет LobbyEvent — экран лобби не поднимется")
	return
end

-- ─── Токены хендоффа ───
local GREEN_A, GREEN_B, GREEN_C = Color3.fromHex("23e878"), Color3.fromHex("10c95d"), Color3.fromHex("0db853")
local GREEN_RIM = Color3.fromHex("a8f7cc")
local CREATE_A, CREATE_B = Color3.fromHex("4ff08a"), Color3.fromHex("1ed64e")
local GREEN_INK = Color3.fromHex("0c7d2e")
local PANEL_A, PANEL_B = Color3.fromHex("3d4a5c"), Color3.fromHex("242d38")
local PANEL_RIM = Color3.fromHex("f2f2f2")
-- ⚠️ ЦВЕТА СЛОТОВ. Я вынес их при переписывании — тогда фон слота рисовала
-- картинка, — а потом вернул фон, и ссылки на несуществующие переменные дали
-- nil в ColorSequence: весь экран падал с «table expected», и не открывалось
-- вообще ничего.
local SLOT_ON_A,  SLOT_ON_B  = Color3.fromHex("2f8a4d"), Color3.fromHex("1d5c33")
local SLOT_OFF_A, SLOT_OFF_B = Color3.fromHex("2b3138"), Color3.fromHex("1d2228")
local SLOT_RIM  = Color3.fromHex("5a6068")
local SLOT_GREY = Color3.fromHex("8a9099")
local BADGE     = Color3.fromHex("e8322f")
local CROSS_A, CROSS_B = Color3.fromHex("ff5b52"), Color3.fromHex("d81f1a")
local HEX_BG, HEX_INK = Color3.fromHex("3a3244"), Color3.fromHex("4a4256")
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)

-- ─── Звуки кнопок ───
--[[ ⚠️ ПОКА ID = 0, ЗВУК ИГРАЕТ ТОЛЬКО В STUDIO — ИЗ ЛОКАЛЬНОГО ФАЙЛА.
     Файлы лежат в Roblox/sounds/lobby_buttons/*.ogg; скрипт
     Roblox/sounds/sync_to_studio.ps1 кладёт их в content Studio, откуда они
     читаются как rbxasset://sounds/lobby/<Имя>.ogg. После обновления Studio
     скрипт надо запустить снова. В опубликованной игре без ID — тишина.
     Загрузили файл в Roblox — вписываем id сюда. ]]
local UI_SOUNDS = {
	Play_Click = { id = 0, volume = 0.6 },   -- ИГРАТЬ и СОЗДАТЬ (Seed Audio, вариант K2 = poop_seed/PP_Mouth_v3)
	Party_Select = { id = 0, volume = 0.3 },   -- выбор размера пати 1–5: тихо, без акцента (Seed Audio, V3 = select_seed/SL_Toggle_v3)
	Leave_Teleport = { id = 0, volume = 0.6 }, -- ВЫЙТИ и крестик окна пати: N7 + рассеивание тумана (Seed Audio, вариант T6 = leave_fog/N7_Poof_v1)
}
local SoundService = game:GetService("SoundService")
local uiSoundCache = {}
local function playUi(name)
	local s = uiSoundCache[name]
	if not s then
		local cfg = UI_SOUNDS[name]
		if not cfg then return end
		local soundId
		if cfg.id ~= 0 then
			soundId = "rbxassetid://" .. cfg.id
		elseif RunService:IsStudio() then
			soundId = "rbxasset://sounds/lobby/" .. name .. ".ogg"
		else
			return
		end
		s = Instance.new("Sound")
		s.Name = "UI_" .. name
		s.SoundId = soundId
		s.Volume = cfg.volume
		s.Parent = SoundService
		uiSoundCache[name] = s
	end
	SoundService:PlayLocalSound(s)
end

local ART_TAKEN = "rbxassetid://111783847020471"   -- место занято
local ART_EMPTY = "rbxassetid://89828312511615"    -- место свободно
-- ⚠️ ТРАПЕЦИЯ ПОДЛОЖКИ — КАРТИНКОЙ, ФИГУР В ROBLOX GUI НЕТ.
-- clip-path из хендоффа задан в долях ширины: polygon(2.5% 0, 97.5% 0, 100% 100%,
-- 0 100%). Раз врез в процентах, картинку можно тянуть на любую ширину — наклон
-- останется тем же. Пока id не подставлен, рисуется прямоугольник.
local BAR_IMAGE = "rbxassetid://134983714052789"
local CROSS_IMAGE = "rbxassetid://138740812666533" -- крестик закрытия, целиком
local PLAY_IMAGE  = "rbxassetid://129690157154732" -- кнопка ИГРАТЬ, целиком

-- Кириллицу держат Nunito и GothamBlack; декоративные латинские фонты на
-- русском движок молча подменяет, и подпись выпадает из стиля.
local FONT_DISPLAY = Font.new(Font.fromEnum(Enum.Font.Nunito).Family, Enum.FontWeight.Heavy)
local FONT_UI      = Font.fromEnum(Enum.Font.GothamBlack)

local function newFwd(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end

--[[ ⚠️ ГРАДИЕНТ КРАСИТ И СОБСТВЕННЫЙ ТЕКСТ ОБЪЕКТА.
     Повесишь UIGradient прямо на кнопку — он затонирует не только фон, но и
     надпись на ней. Белое «ИГРАТЬ» на зелёном градиенте становилось зелёным на
     зелёном, то есть исчезало; ровно так же пропал «X» на красном крестике.
     Поэтому кнопка с градиентом собирается из ДВУХ объектов: фрейм-заливка с
     градиентом и поверх него прозрачная кнопка с текстом. Дочерний объект
     родительским градиентом не красится — надпись остаётся белой. ]]
local function gradientButton(parent, fillProps, textProps)
	local fill = newFwd("Frame", fillProps, parent)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	local btn = newFwd("TextButton", textProps, fill)
	btn.Size = UDim2.fromScale(1, 1)
	btn.BackgroundTransparency = 1
	btn.AutoButtonColor = false
	return fill, btn
end

--[[ ⚠️ UIGradient УМНОЖАЕТ ЦВЕТ ФОНА, А НЕ ЗАМЕНЯЕТ ЕГО.
     Поставишь BackgroundColor3 = #3d4a5c и градиент из тех же #3d4a5c→#242d38 —
     получишь их произведение, то есть вдвое темнее макета. Ровно поэтому панель
     модала вышла почти чёрной, а кнопки — тусклыми. Под градиентом фон обязан
     быть БЕЛЫМ: белый умножается в единицу и отдаёт ровно те цвета, что заданы
     в градиенте. Эта функция ставит и то, и другое разом, чтобы забыть было
     негде. ]]
local function gradient(inst, a, b, rot)
	-- Цвет забыли объявить — падало на ColorSequence с невнятным «table
	-- expected», и виноватого приходилось искать по номеру строки. Пусть лучше
	-- скажет, ЧТО именно nil, и не уронит остальной экран.
	if typeof(a) ~= "Color3" or typeof(b) ~= "Color3" then
		warn(("[ЛоббиUI] gradient(%s): цвет не задан (a=%s, b=%s) — беру серый")
			:format(tostring(inst and inst.Name), typeof(a), typeof(b)))
		a, b = Color3.fromRGB(90, 90, 90), Color3.fromRGB(50, 50, 50)
	end
	inst.BackgroundColor3 = Color3.new(1, 1, 1)
	return newFwd("UIGradient", { Rotation = rot or 90, Color = ColorSequence.new(a, b) }, inst)
end

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end
local function corner(inst, r) return new("UICorner", { CornerRadius = UDim.new(0, r) }, inst) end
--[[ ⚠️ РЕЖИМ ОБВОДКИ НЕ ФИКСИРУЕМ — ЭТО БЫЛА ОШИБКА.
     Я жёстко ставил ApplyStrokeMode.Border. У фрейма это рамка, чего и ждёшь, а
     у ПОДПИСИ с прозрачным фоном Border обводит её прямоугольник — под каждым
     словом в меню появлялась тёмная коробка. Contextual (значение по умолчанию)
     сам решает: тексту — контур букв, фрейму — рамку. ]]
local function stroke(inst, th, color, transparency)
	return new("UIStroke", { Thickness = th, Color = color or BLACK,
		Transparency = transparency or 0 }, inst)
end

-- ─── единицы макета ───
local screen
local function vpx() return math.max(screen.AbsoluteSize.X, 1) end
local function vpy() return math.max(screen.AbsoluteSize.Y, 1) end
local function vw(p) return vpx() * p / 100 end
local function vh(p) return vpy() * p / 100 end
--[[ ⚠️ НА ТЕЛЕФОНЕ РАЗМЕРЫ СЧИТАЮТСЯ ОТ ВЫСОТЫ, А НЕ ОТ ШИРИНЫ.
     Макет написан в долях ШИРИНЫ (vw) — на мониторе это верно. Но телефон
     широкий и низкий: те же проценты ширины дают кнопки в пол-экрана по
     высоте, отчего игровое и лоббийное UI и разъехались по размеру.
     Поэтому на телефоне домножаем всё на поправку от высоты окна.

     Ниже 0.62 не опускаемся: мельче палец уже не попадает. ]]
local PHONE_REF_H = 720

local function isPhone()
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

local function phoneK()
	if not isPhone() then return 1 end
	return math.clamp(vpy() / PHONE_REF_H, 0.62, 1)
end

local function clamp(minPx, val, maxPx)
	return math.clamp(val, minPx, maxPx) * phoneK()
end

screen = new("ScreenGui", {
	Name = "LobbyMainUI", ResetOnSpawn = false, ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets, SafeAreaCompatibility = Enum.SafeAreaCompatibility.None,
	-- выше старого окна лобби: пока оно ещё живо как запасное, поверх должно
	-- быть новое, иначе игрок увидит два окна об одном и том же
	DisplayOrder = 120, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

local root = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, screen)

--[[ ⚠️ ПЛАШКА-УВЕДОМЛЕНИЕ ДЛЯ РАЗДЕЛОВ, КОТОРЫХ ПОКА НЕТ.
     Нажатие на неготовый раздел не должно молчать: молчащая кнопка читается как
     сломанная, и в неё жмут снова и снова. Плашка отвечает сразу и коротко.
     Объявлена ЗДЕСЬ, до сборки кнопок меню: их обработчик её зовёт, а локальная
     функция, объявленная ниже места вызова, для замыкания не существует —
     обращение ушло бы в глобальную область, то есть в nil. ]]
local NOTICE_TIME = 2.2   -- сек на экране, не считая растворения

local notice = new("TextLabel", {
	Name = "Notice", AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -180),
	Size = UDim2.fromOffset(440, 56),
	BackgroundColor3 = Color3.fromHex("0e0c12"), BackgroundTransparency = 0.12,
	BorderSizePixel = 0, Visible = false, ZIndex = 60,
	FontFace = FONT_DISPLAY, Text = "", TextSize = 26, TextColor3 = WHITE,
	TextScaled = true,
}, root)
corner(notice, 12)
--[[ ⚠️ ОБВОДКУ ЯВНО ПЕРЕВОДИМ В РЕЖИМ РАМКИ И ГАСИМ ВМЕСТЕ СО ВСЕМ ОСТАЛЬНЫМ.
     У TextLabel режим по умолчанию Contextual — обводятся БУКВЫ, а не кадр. И
     своей прозрачностью UIStroke за текстом не следует: подложка и надпись
     растворялись, а чёрный контур букв оставался висеть сам по себе. Именно это
     и выглядело как «подложка уходит быстрее текста». ]]
local noticeInk = stroke(notice, 3, BLACK)
noticeInk.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
new("UITextSizeConstraint", { MaxTextSize = 26 }, notice)

local noticeToken = 0
local function showNotice(text)
	noticeToken += 1
	local mine = noticeToken
	notice.Text = text
	notice.Visible = true
	notice.TextTransparency = 0
	notice.BackgroundTransparency = 0.12
	noticeInk.Transparency = 0
	task.delay(NOTICE_TIME, function()
		-- за это время могли нажать ещё раз: тогда плашку гасит уже новый показ
		if noticeToken ~= mine then return end
		--[[ ⚠️ Гасим ТРИ вещи разом: текст, подложку и обводку. Забыть любую —
		     значит оставить на экране её призрак. ]]
		local info = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(notice, info, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		TweenService:Create(noticeInk, info, { Transparency = 1 }):Play()
		task.delay(0.32, function()
			if noticeToken == mine then notice.Visible = false end
		end)
	end)
end

-- ⚠️ ПОДПИСЬ СО СБОРКОЙ ЖИВЁТ ТОЛЬКО В ОКЕАНЕ (угол меню настроек).
-- В лобби её убрали намеренно: это первый экран игры, и служебная строка в
-- углу на нём лишняя. Модуль BuildInfo остаётся на месте — он общий.

-- каждый блок кладёт сюда свою функцию пересчёта
local layouts = {}
local function relayout()
	for _, fn in ipairs(layouts) do fn() end
end
screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)

-- ══════════ кристалл валюты ══════════
-- ⚠️ УБРАН ПО ПРОСЬБЕ. Баланс в лобби уже рисует PirateBalanceHUD — свой
-- счётчик слева внизу, со своей кнопкой «+». Мой кристалл встал ровно на него,
-- и в углу оказались два счётчика внахлёст. Вернётся — только вместе со сносом
-- старого HUD, иначе повтор неизбежен.

-- ══════════ нижняя панель меню ══════════
-- макет: 5 кнопок, ширина каждой clamp(88, 9.5vw, 132), иконка clamp(42, 4.8vw, 64),
-- подпись clamp(11, 1.2vw, 16); подложка высотой 72, панель на bottom 36
local MENU = {
	-- множитель как у остальных рисованных иконок: в клетке вдвое шире квадрата
	-- Fit ограничивает картинку высотой, и одинаковое число даёт одинаковую высоту
	--[[ ⚠️ closed — временная заглушка, а не удаление кнопки.
	     Магазин ещё не готов, но кнопка нужна на панели: игрок должен видеть,
	     что раздел будет. По нажатию вместо меню показываем плашку. Откроется —
	     достаточно убрать поле closed, всё остальное уже на месте. ]]
	{ key = "Shop",    image = "rbxassetid://89890877733004", text = "МАГАЗИН",
	  imageScale = 1.5, closed = "Закрыт, откроется позже" },
	{ key = "Weapons", image = "rbxassetid://95955129065634", text = "АРСЕНАЛ",
	  imageScale = 1.5 },
	-- ⚠️ У кнопки может быть либо image (свой арт), либо icon (эмодзи-заглушка).
	-- Эмодзи тут временные, из хендоффа; по мере готовности артов строки просто
	-- переезжают с icon на image, трогать раскладку для этого не нужно.
	-- ⚠️ imageScale тут больше не нужен: арт перерисован без пустых полей, и
	-- фигура сама занимает весь квадрат. Множитель остался в раскладке — он
	-- пригодится, если следующая картинка снова придёт с запасом по краям.
	-- ⚠️ Множитель нужен и на обрезанном арте: у эмодзи вся высота клетки уходит
	-- под рисунок, а тут фигуры стоят в ряд и занимают лишь среднюю полосу
	-- кадра. Чтобы иконка читалась вровень с соседями, её растим.
	{ key = "Classes", image = "rbxassetid://100217510633016", text = "КЛАССЫ",
	  imageScale = 1.5 },
	-- ⚠️ Множитель тот же, что у классов (1.5), и это не совпадение: в клетке
	-- вдвое шире квадрата Fit ограничивает картинку ВЫСОТОЙ, поэтому одинаковый
	-- множитель даёт одинаковую высоту независимо от пропорций самого арта.
	-- Вровень с эмодзи (без множителя) дискета выглядела мельче соседей.
	{ key = "Load",    image = "rbxassetid://122202872865788", text = "ЗАГРУЗИТЬ ИГРУ",
	  imageScale = 1.5 },
	-- множитель как у классов и загрузки: все картинки в панели одной высоты,
	-- иначе рисованные иконки соседствуют с эмодзи разного калибра
	{ key = "Rewards", image = "rbxassetid://95124160688071", text = "НАГРАДЫ",
	  imageScale = 1.5 },
}
local HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

--[[ ⚠️ ПАНЕЛЬ МЕНЮ ЖИВЁТ В СВОЁМ ScreenGui, И ПОРЯДОК У НЕГО НИЗКИЙ.
     Раньше она лежала в общем экране лобби (DisplayOrder 120) — выше всех меню
     (90–110), и рисовалась поверх открытого окна: иконки пробивали панель
     насквозь. Тогда я прятал панель на время меню, но она нужна на экране —
     из неё и переключаются между окнами.
     Правильное место — НИЖЕ меню: 55 (выше баланса 50, ниже всего остального).
     Тогда окно, которое накрывает панель, честно её закрывает, а в остальное
     время она видна и кликается. Прозрачный неактивный кадр меню клики не
     перехватывает, так что кнопки панели остаются рабочими даже под ним. ]]
local barScreen = new("ScreenGui", {
	Name = "LobbyMenuBar", ResetOnSpawn = false, ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets, SafeAreaCompatibility = Enum.SafeAreaCompatibility.None,
	DisplayOrder = 55, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

barScreen:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)

local bar = new("Frame", {
	Name = "MenuBar", AnchorPoint = Vector2.new(0.5, 1),
	BackgroundTransparency = 1,
}, barScreen)

-- ⚠️ Трапеция из макета (clip-path) в Roblox не строится: подложка —
-- прямоугольник с градиентом прозрачности, кверху так же растворяется.
local barBack
if BAR_IMAGE ~= "" then
	barBack = new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1),
		BackgroundTransparency = 1, Image = BAR_IMAGE,
		ImageColor3 = Color3.fromHex("0e0c12"), ImageTransparency = 0.12,
		ScaleType = Enum.ScaleType.Stretch, ZIndex = 1,
	}, bar)
else
	barBack = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1),
		BackgroundColor3 = Color3.fromHex("0e0c12"), BackgroundTransparency = 0.12,
		BorderSizePixel = 0, ZIndex = 1,
	}, bar)
end
new("UIGradient", {
	Rotation = 90,
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.62),
		NumberSequenceKeypoint.new(1, 0),
	}),
}, barBack)

local row = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1),
	Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2,
}, bar)
local rowLayout = new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Bottom,
	Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder,
}, row)

--[[ ⚠️ ГДЕ ВЕРХ ПАНЕЛИ — СЧИТАЕТ САМА ПАНЕЛЬ, И ОТСЮДА ПЛЯШЕТ КНОПКА ИГРАТЬ.
     У кнопки был отступ снизу в 27% высоты — число из хендоффа. На макетном
     окне оно ложилось прямо над меню, но в клиенте Roblox окно выше, и те же
     проценты увели кнопку к центру экрана, оставив дыру над панелью. Доля
     экрана тут вообще ни при чём: кнопке нужно стоять над панелью, а панель
     меряет себя своими числами. Пусть она их и отдаёт.
     Порядок в layouts не случаен: раскладка панели лежит там РАНЬШЕ кнопки,
     поэтому к моменту её пересчёта значение уже свежее. ]]
local barTopOffset = 0
-- Зазор между панелью меню и кнопкой (ИГРАТЬ и сменяющей её ВЫЙТИ — это одно
-- место на экране, поэтому и число одно на двоих).
local function PLAY_GAP() return clamp(26, vh(4.6), 58) end

--[[ ⚠️ КЕГЛЬ У ВСЕХ ПОДПИСЕЙ ОДИН, И СЧИТАЕТСЯ ОН ПО САМОЙ ДЛИННОЙ.
     С одним лишь TextScaled каждая подпись подбирала себе размер сама: короткие
     вставали в полный кегль, а «ЗАГРУЗИТЬ ИГРУ» ужималось — в ряду буквы разной
     величины, что и читается как «неровно».
     Ширину строки на кегле 100 отдаёт сам движок, гадать по числу букв не нужно.
     Текст подписей не меняется, поэтому меряем один раз при старте и запоминаем
     худшее отношение ширина/кегль; дальше нужный размер — это просто ширина
     клетки, делённая на него. Замер асинхронный, до его конца берём грубую
     оценку, а после — пересчитываем раскладку. ]]
local capRatio = 0.62 * 14   -- запас до замера: ~14 букв средней ширины
local function measureCaptions()
	local params = Instance.new("GetTextBoundsParams")
	params.Font = FONT_DISPLAY
	params.Size = 100
	params.Width = 100000
	local worst = 0
	for _, spec in ipairs(MENU) do
		params.Text = spec.text
		local ok, b = pcall(function() return TextService:GetTextBoundsAsync(params) end)
		if ok and b then worst = math.max(worst, b.X / 100) end
	end
	return worst
end

local menuItems = {}

for i, spec in ipairs(MENU) do
	local btn = new("TextButton", {
		Name = spec.key, LayoutOrder = i, BackgroundTransparency = 1, Text = "",
		AutoButtonColor = false, ZIndex = 2,
	}, row)
	local lift = new("UIScale", {}, btn)

	local icon
	if spec.image then
		-- привязка по ЦЕНТРУ клетки: увеличенная картинка растёт в обе стороны,
		-- а не сползает вниз на подпись
		icon = new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1, Image = spec.image,
			ScaleType = Enum.ScaleType.Fit, ZIndex = 3,
		}, btn)
		--[[ ⚠️ НЕ ЗАГРУЗИЛАСЬ — ПЕРЕЗАПРАШИВАЕМ.
		     Иконки МАГАЗИН / КЛАССЫ / НАГРАДЫ однажды так и остались пустыми,
		     хотя сами картинки в порядке. Если за 4 с картинка не приехала,
		     сбрасываем и ставим id заново (до 3 раз) и пишем в лог — так видно,
		     какая именно иконка застряла. ]]
		task.spawn(function()
			for attempt = 1, 3 do
				task.wait(4)
				if not icon.Parent or icon.IsLoaded then return end
				warn(("[ЛоббиUI] иконка %s не загрузилась (%s), повтор %d"):format(spec.key, spec.image, attempt))
				icon.Image = ""
				task.wait()
				icon.Image = spec.image
			end
		end)
	else
		icon = new("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0),
			BackgroundTransparency = 1, Text = spec.icon, FontFace = FONT_UI, ZIndex = 3,
		}, btn)
	end

	--[[ ⚠️ ПОДПИСИ — ТОЛЬКО NUNITO, GOTHAM СЮДА НЕ ГОДИТСЯ.
	     Я поставил было GothamBlack — плотнее и на мелком кегле держит форму.
	     Но у Gotham на Roblox кириллица неполная: «З» и «И» движок подменил
	     запасным шрифтом, и строка поехала — буквы разной высоты и толщины.
	     Ровно та беда, что была с билбордами, просто с другим шрифтом.
	     Проверенных на кириллице тут два: Nunito и стандартный SourceSans.
	     Nunito уже стоит на «ИГРАТЬ» и рисует русский ровно — его и берём, а
	     читаемость добираем кеглем и обводкой, не сменой гарнитуры.
	     TextScaled с потолком из UITextSizeConstraint нужен как страховка от
	     переполнения; сам потолок считается ниже так, чтобы влезли ВСЕ. ]]
	local cap = new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1),
		BackgroundTransparency = 1, FontFace = FONT_DISPLAY, TextColor3 = WHITE,
		Text = spec.text, ZIndex = 3, TextScaled = true,
	}, btn)
	local capFit = new("UITextSizeConstraint", { MaxTextSize = 16 }, cap)
	-- обводка непрозрачная: подписи лежат на светлых досках причала, полупрозрачный
	-- контур там не отделял букву от фона
	local capStroke = stroke(cap, 2, BLACK, 0)

	-- Красный бейдж «!» никому сейчас не выставлен: у наград его просили убрать.
	-- Механику оставляем — она пригодится, когда понадобится пометить меню с
	-- новым содержимым; включается одним badge = true в списке выше.
	local badge, badgeLbl
	if spec.badge then
		badge = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = BADGE,
			BorderSizePixel = 0, ZIndex = 5,
		}, btn)
		corner(badge, 999)
		badgeLbl = new("TextLabel", {
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "!",
			FontFace = FONT_UI, TextColor3 = WHITE, ZIndex = 6,
		}, badge)
		-- пульс от центра: UIScale растёт от точки привязки, у угловой она бы
		-- уводила бейдж вбок
		local bs = new("UIScale", {}, badge)
		TweenService:Create(bs,
			TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Scale = 1.15 }):Play()
	end

	btn.MouseEnter:Connect(function()
		TweenService:Create(lift, HOVER, { Scale = 1.08 }):Play()
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(lift, HOVER, { Scale = 1 }):Play()
	end)
	local function press()
		-- закрытый раздел: показываем плашку и выходим, не трогая чужие окна
		if spec.closed then
			showNotice(spec.closed)
			return
		end
		-- сначала закрываем соседние окна, потом открываем своё (LobbyWindows)
		Windows.open(spec.key)
	end
	btn.Activated:Connect(press)
	-- коврики лавок открывают то же, что кнопка, вместе с плашкой «закрыт»
	_G["PressLobbyMenu_" .. spec.key] = press

	menuItems[i] = { btn = btn, icon = icon, cap = cap, capFit = capFit,
		capStroke = capStroke, badge = badge, badgeLbl = badgeLbl,
		scale = spec.imageScale }
end

table.insert(layouts, function()
	local m = Layout.metrics(barScreen.AbsoluteSize)
	local s = m.scale
	local btnW, iconSize, gap = 132 * s, 64 * s, 10 * s
	local capSize = math.min(22 * s, btnW * 1.14 / math.max(capRatio, 0.01))
	local btnH = iconSize + capSize + 18 * s
	bar.Position = UDim2.new(0.5, 0, 1, -m.navBottom)
	bar.Size = UDim2.fromOffset(btnW * #MENU + gap * (#MENU - 1), btnH)
	barTopOffset = barScreen.AbsoluteSize.Y - m.navTop
	_G.LobbyBarTop = barTopOffset
	barBack.Size = UDim2.new(1, btnW * 0.5, 0, 62 * s)
	rowLayout.Padding = UDim.new(0, gap)

	for _, it in ipairs(menuItems) do
		it.btn.Size = UDim2.fromOffset(btnW, btnH)
		if it.icon:IsA("ImageLabel") then
			--[[ ⚠️ КЛЕТКУ ПОД КАРТИНКУ ДЕЛАЕМ ШИРОКОЙ — ЭТО НЕ ОПЕЧАТКА.
			     Fit вписывает картинку по УЗКОЙ стороне клетки. В квадрате
			     широкий арт (у классов их там трое в ряд) упирается шириной и
			     ужимается по высоте — рядом с эмодзи, которые заполняют свой
			     квадрат целиком, он и выглядит мелким. Даём клетку вдвое шире:
			     теперь ограничивает высота, и арт вырастает вровень с соседями.
			     Ширины кнопки на это хватает, в соседей он не полезет. ]]
			local k = it.scale or 1
			it.icon.Size = UDim2.fromOffset(iconSize * 2 * k, iconSize * k)
			-- центр чуть выше середины клетки: выросшая картинка иначе наползает
			-- на подпись снизу
			-- 0.40, а не 0.42: подпись подросла и её полоса поднялась, крупный
			-- арт классов (×1.5) при прежнем центре доставал до неё
			it.icon.Position = UDim2.new(0.5, 0, 0, iconSize * 0.40)
		else
			it.icon.Size = UDim2.fromOffset(iconSize, iconSize)
			it.icon.TextSize = iconSize   -- у картинки размера шрифта нет
		end
		-- клетка подписи чуть шире кнопки (1.14): длинному слову есть куда
		-- разойтись, а вылет 9 px меньше зазора между кнопками в 10 px —
		-- на соседей не наедет. Размер задаёт потолок, TextSize при
		-- TextScaled движок игнорирует.
		-- ⚠️ Высота клетки подписи — с запасом на межстрочный интервал (у Nunito
		-- строка выше кегля примерно на треть). Впритык TextScaled решил бы,
		-- что не влезает по высоте, и ужал бы текст, сведя весь подъём кегля
		-- на нет.
		it.cap.Size = UDim2.new(1.14, 0, 0, capSize + 8 * s)
		it.capFit.MaxTextSize = math.max(it.capFit.MinTextSize, math.floor(capSize))
		-- обводку тянем за кеглем: фиксированная на телефоне забивала букву
		it.capStroke.Thickness = math.max(1, capSize * 0.14)
		if it.badge then
			local b = iconSize * 0.5
			it.badge.Size = UDim2.fromOffset(b, b)
			-- ⚠️ Отступ бейджа тянется за размером САМОЙ иконки, а не за базовым:
			-- у увеличенной картинки угол дальше от центра, и фиксированный
			-- отступ посадил бы восклицательный знак на середину рисунка
			it.badge.Position = UDim2.new(0.5, -iconSize * 0.42 * (it.scale or 1), 0, b * 0.35)
			it.badgeLbl.TextSize = b * 0.62
		end
	end
end)

-- Замер строк уступает поток, поэтому идёт отдельной задачей: раскладка успевает
-- отрисоваться на грубой оценке, а как только движок вернёт настоящую ширину —
-- пересчитываем ряд ещё раз.
task.spawn(function()
	local worst = measureCaptions()
	if worst > 0 and math.abs(worst - capRatio) > 0.01 then
		capRatio = worst
		relayout()
	end
end)

-- ══════════ кнопка ИГРАТЬ ══════════
-- макет: по центру, bottom 27vh; текст 36px; свечение пульсирует
local play = new("Frame", {
	Name = "Play", AnchorPoint = Vector2.new(0.5, 1), BackgroundTransparency = 1,
}, root)

-- ⚠️ СВЕЧЕНИЯ ПОД КНОПКАМИ БОЛЬШЕ НЕТ.
-- В хендоффе оно было для плоской кнопки, нарисованной кодом. С готовым артом
-- ореол ложится вторым слоем поверх того, что уже нарисовано по краям, и
-- получается ватное пятно. Пульсацию убрал вместе с ним: мигать нечему.

local playFill, playBtn = gradientButton(play, {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ZIndex = 2,
}, {
	FontFace = FONT_DISPLAY, TextColor3 = WHITE, Text = "ИГРАТЬ",
	TextSize = 36, ZIndex = 3,
})
-- ⚠️ НА АРТЕ ТОЛЬКО ЗАЛИВКА, БЕЗ НАДПИСИ — В ОТЛИЧИЕ ОТ КРЕСТИКА.
-- Поэтому гасим свой градиент со скруглением и обводкой (иначе кнопка под
-- кнопкой), а текст ОСТАВЛЯЕМ: он ложится поверх картинки. У крестика было
-- наоборот, там крест нарисован, и подпись пришлось убирать.
local playCorner
if PLAY_IMAGE ~= "" then
	playFill.BackgroundTransparency = 1
	new("ImageLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Image = PLAY_IMAGE, ScaleType = Enum.ScaleType.Fit, ZIndex = 2,
	}, playFill)
else
	playCorner = corner(playFill, 12)
	stroke(playFill, 2, GREEN_RIM)
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, GREEN_A),
			ColorSequenceKeypoint.new(0.55, GREEN_B),
			ColorSequenceKeypoint.new(1, GREEN_C),
		}),
	}, playFill)
end
stroke(playBtn, 2, Color3.fromHex("0c7d2e"))
local playScale = new("UIScale", {}, playFill)

playBtn.MouseEnter:Connect(function()
	TweenService:Create(playScale, HOVER, { Scale = 1.06 }):Play()
end)
playBtn.MouseLeave:Connect(function()
	TweenService:Create(playScale, HOVER, { Scale = 1 }):Play()
end)

table.insert(layouts, function()
	local text = clamp(24, vw(2.4), 36)
	local w = clamp(230, vw(21), 340)
	local h = clamp(62, vh(11), 96)
	-- зазор над панелью — свой, небольшой; всё остальное про положение кнопки
	-- знает раскладка панели (см. barTopOffset)
	play.Position = UDim2.new(0.5, 0, 1, -(barTopOffset + PLAY_GAP()))
	play.Size = UDim2.fromOffset(w, h)
	playBtn.TextSize = text
	if playCorner then playCorner.CornerRadius = UDim.new(0, 12) end
end)

-- ══════════ модал «Создать пати» ══════════
-- макет: ширина min(820, 58vw, 100vh); слоты clamp(84, 7.5vw, 128);
-- СОЗДАТЬ наполовину выступает за нижний край, ✕ — за правый верхний угол
local MAX_SIZE = 5
local partySize = 1

local modal = new("Frame", {
	Name = "CreateParty", AnchorPoint = Vector2.new(0.5, 0.5),
	-- чуть выше середины: снизу панель перекрывалась меню, а кнопка СОЗДАТЬ
	-- выходит за нижнюю кромку и ей нужен запас
	Position = UDim2.fromScale(0.5, 0.46), BackgroundTransparency = 1,
	Visible = false, ZIndex = 20,
}, root)
local modalPop = new("UIScale", {}, modal)

local panel = new("Frame", {
	Size = UDim2.fromScale(1, 1), BackgroundColor3 = PANEL_A,
	BorderSizePixel = 0, ZIndex = 20,
}, modal)
corner(panel, 14)
stroke(panel, 4, PANEL_RIM)
-- ⚠️ ФОН ПЛОСКИЙ, А ОБЪЁМ ДАЮТ ТЕНИ ПО КРОМКАМ.
-- Диагональный градиент делал панель светлее у одного угла и темнее у другого,
-- из-за чего она читалась «наклонённой». На референсе заливка ровная, а глубину
-- создаёт затемнение вдоль всех четырёх краёв — inset-тень. В Roblox её нет,
-- поэтому кладём две прозрачные накладки: одна темнит верх и низ, вторая бока.
-- Линейный градиент по одной оси всего один, двумя накладками и обходимся.
panel.BackgroundColor3 = Color3.fromHex("2c3644")

local function edgeShade(rotation, nearEdge, farEdge)
	local v = new("Frame", {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromHex("0b1017"),
		BorderSizePixel = 0, ZIndex = 20,
	}, panel)
	corner(v, 14)
	new("UIGradient", {
		Rotation = rotation,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, nearEdge),
			-- ⚠️ Тёмная полоса шире, чем кажется нужным: узкая читается рамкой,
			-- а не тенью. Прозрачной остаётся только середина.
			NumberSequenceKeypoint.new(0.44, 1),
			NumberSequenceKeypoint.new(0.56, 1),
			NumberSequenceKeypoint.new(1, farEdge),
		}),
	}, v)
	return v
end
edgeShade(90, 0.34, 0.08)   -- сверху мягче, снизу глубже: свет падает сверху
edgeShade(0,  0.26, 0.26)   -- бока одинаково

local title = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1,
	FontFace = FONT_DISPLAY, TextColor3 = WHITE, Text = "СОЗДАТЬ ПАТИ", ZIndex = 21,
}, panel)
stroke(title, 2, BLACK)

local sub = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1,
	FontFace = FONT_DISPLAY, TextColor3 = WHITE, Text = "РАЗМЕР ПАТИ:", ZIndex = 21,
}, panel)
stroke(sub, 2, BLACK)

local slotRow = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1, ZIndex = 21,
}, panel)
local slotLayout = new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder,
}, slotRow)

local slots = {}

--[[ ⚠️ ВЫБОР N ПОДСВЕЧИВАЕТ СЛОТЫ 1..N, А НЕ ОДИН.
     Слоты — это места в пати, а не переключатель: пятёрка значит «нас будет
     пятеро», и все пять мест должны загореться. ]]
local function setSize(n)
	partySize = math.clamp(n, 1, MAX_SIZE)
	for i, slot in ipairs(slots) do
		local on = i <= partySize
		slot.art.Image = on and ART_TAKEN or ART_EMPTY
		slot.grad.Color = ColorSequence.new(on and SLOT_ON_A or SLOT_OFF_A,
			on and SLOT_ON_B or SLOT_OFF_B)
		slot.rim.Color = on and WHITE or SLOT_RIM
		slot.num.TextColor3 = on and WHITE or SLOT_GREY
	end
end

for i = 1, MAX_SIZE do
	local frame = new("TextButton", {
		LayoutOrder = i, Text = "", AutoButtonColor = false, ZIndex = 21,
	}, slotRow)
	local frameCorner = corner(frame, 10)
	local rim = stroke(frame, 3, SLOT_RIM)
	local sc = new("UIScale", {}, frame)

	-- ⚠️ ФОН СЛОТА РИСУЕМ МЫ. Я решил было, что подложка вшита в картинку, и
	-- погасил его — на экране человечки повисли в пустоте. На артах только
	-- фигурка, поэтому зелёная (занято) и серая (свободно) заливки из макета
	-- обязаны быть под ними.
	local slotGrad = gradient(frame, SLOT_OFF_A, SLOT_OFF_B)
	local art = new("ImageLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Image = ART_EMPTY, ScaleType = Enum.ScaleType.Fit, ZIndex = 22,
	}, frame)

	local num = new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -4),
		BackgroundTransparency = 1, FontFace = FONT_DISPLAY,
		TextColor3 = SLOT_GREY, Text = tostring(i), ZIndex = 23,
	}, frame)
	stroke(num, 2, BLACK)

	frame.MouseEnter:Connect(function()
		TweenService:Create(sc, HOVER, { Scale = 1.07 }):Play()
	end)
	frame.MouseLeave:Connect(function()
		TweenService:Create(sc, HOVER, { Scale = 1 }):Play()
	end)
	frame.Activated:Connect(function()
		playUi("Party_Select")   -- тихий щелчок: звук здесь в setSize не ставим, его зовёт и стартовый setSize(1)
		setSize(i)
	end)

	slots[i] = { frame = frame, frameCorner = frameCorner, rim = rim, num = num,
		art = art, grad = slotGrad }
end
setSize(1)

local createFill, createBtn = gradientButton(panel, {
	AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, ZIndex = 24,
}, {
	FontFace = FONT_DISPLAY, TextColor3 = WHITE, Text = "СОЗДАТЬ", ZIndex = 25,
})
-- ⚠️ ТОТ ЖЕ АРТ, ЧТО И У ИГРАТЬ — ОДНА КАРТИНКА НА ОБЕ КНОПКИ.
-- Держать для двух одинаковых по смыслу кнопок разное оформление незачем, а
-- один ассет ещё и меняется в одном месте. Текст, как и на ИГРАТЬ, свой:
-- на арте только заливка.
if PLAY_IMAGE ~= "" then
	createFill.BackgroundTransparency = 1
	new("ImageLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Image = PLAY_IMAGE, ScaleType = Enum.ScaleType.Fit, ZIndex = 24,
	}, createFill)
else
	corner(createFill, 16)
	stroke(createFill, 3, Color3.fromHex("d8ffe6"))
	gradient(createFill, CREATE_A, CREATE_B)
end
stroke(createBtn, 2, Color3.fromHex("0c7d2e"))
local createScale = new("UIScale", {}, createFill)
createBtn.MouseEnter:Connect(function()
	TweenService:Create(createScale, HOVER, { Scale = 1.06 }):Play()
end)
createBtn.MouseLeave:Connect(function()
	TweenService:Create(createScale, HOVER, { Scale = 1 }):Play()
end)

local closeFill, closeBtn = gradientButton(panel, {
	AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, ZIndex = 24,
}, {
	FontFace = FONT_UI, TextColor3 = WHITE, Text = "X", ZIndex = 25,
})
-- ⚠️ НА АРТЕ УЖЕ ЕСТЬ И ПОДЛОЖКА, И САМ КРЕСТ.
-- Оставь под ним градиент со скруглением — получится красный квадрат под
-- красным квадратом, со сдвоенной кромкой. Поэтому при своей картинке фон
-- гасим, а букву «X» убираем: она нарисована.
if CROSS_IMAGE ~= "" then
	closeFill.BackgroundTransparency = 1
	closeBtn.Text = ""
	new("ImageLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Image = CROSS_IMAGE, ScaleType = Enum.ScaleType.Fit, ZIndex = 24,
	}, closeFill)
else
	corner(closeFill, 6)
	gradient(closeFill, CROSS_A, CROSS_B, 135)
end
local closeScale = new("UIScale", {}, closeFill)
closeBtn.MouseEnter:Connect(function()
	TweenService:Create(closeScale, HOVER, { Scale = 1.08 }):Play()
end)
closeBtn.MouseLeave:Connect(function()
	TweenService:Create(closeScale, HOVER, { Scale = 1 }):Play()
end)

local hint = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 1), BackgroundTransparency = 1,
	FontFace = FONT_DISPLAY, TextColor3 = Color3.fromHex("cfd6e0"), Text = "", ZIndex = 22,
}, panel)

table.insert(layouts, function()
	--[[ ⚠️ ПОПРАВКИ НА ТЕЛЕФОН ЗДЕСЬ НЕ НУЖНО — ОНА УЖЕ ВНУТРИ.
	     Ширина и так ограничена ВЫСОТОЙ окна (vh(100)), а это ровно то, от
	     чего страхует phoneK. Домножение сверху било по низким экранам дважды,
	     и на телефоне окно выходило заметно мельче, чем задумано. ]]
	local w = math.min(820, vw(vpx() < vpy() and 88 or 58), vh(100))
	local titleSize = clamp(30, vw(3), 50)
	local subSize = clamp(20, vw(2), 32)
	local pad = w * 0.045

	--[[ ⚠️ СЛОТЫ МЕРЯЕМ ОТ ПАНЕЛИ, А НЕ ОТ ШИРИНЫ ЭКРАНА.
	     Размер слота был clamp по ширине окна, а ширина панели — по МЕНЬШЕЙ из
	     ширины и высоты. На низком и широком экране панель ужималась по высоте,
	     а слоты продолжали расти по ширине — и ряд вылезал за края, крайние
	     плитки повисали снаружи. Теперь берём меньшее из двух: желаемого
	     размера и того, что реально влезает в ряд. Множитель 5.5 — это пять
	     плиток плюс четыре зазора по 11% от плитки. ]]
	local rowW = w - pad * 2
	local slot = math.min(clamp(84, vw(7.5), 128), rowW / 5.5)
	local rowTop = pad + titleSize + subSize + pad * 0.6
	-- ⚠️ Панель ощутимо выше ряда слотов: на референсе под ними остаётся воздух,
	-- иначе кнопка СОЗДАТЬ выглядит приклеенной к плиткам.
	local h = rowTop + slot + pad * 4.2

	modal.Size = UDim2.fromOffset(w, h)
	title.Position = UDim2.new(0.5, 0, 0, pad * 0.7)
	title.Size = UDim2.new(1, -pad * 2, 0, titleSize * 1.25)
	title.TextSize = titleSize
	sub.Position = UDim2.new(0.5, 0, 0, pad * 0.7 + titleSize * 1.3)
	sub.Size = UDim2.new(1, -pad * 2, 0, subSize * 1.25)
	sub.TextSize = subSize

	slotRow.Position = UDim2.new(0.5, 0, 0, rowTop)
	slotRow.Size = UDim2.new(1, -pad * 2, 0, slot)
	slotLayout.Padding = UDim.new(0, math.max(6, slot * 0.11))
	for _, s in ipairs(slots) do
		s.frame.Size = UDim2.fromOffset(slot, slot)
		s.frameCorner.CornerRadius = UDim.new(0, slot * 0.08)
		s.num.Size = UDim2.new(1, 0, 0, slot * 0.3)
		s.num.TextSize = clamp(20, vw(1.9), 32)
	end

	local createH = clamp(64, vh(10), 96)
	createFill.Size = UDim2.fromOffset(math.min(w * 0.62, 440), createH)
	createFill.Position = UDim2.new(0.5, 0, 1, 0)  -- ровно на кромке: половина снаружи
	createBtn.TextSize = clamp(28, vw(2.6), 44)

	local cross = clamp(56, vw(5.5), 96)
	closeFill.Size = UDim2.fromOffset(cross, cross)
	-- ⚠️ КРЕСТИК ЦЕЛИКОМ ВНУТРИ ПАНЕЛИ, У ПРАВОГО ВЕРХНЕГО УГЛА.
	-- Пробовали три посадки: со смещением наружу кнопка отрывалась от панели и
	-- висела рядом сама по себе; по центру угла (половина снаружи) — так было
	-- какое-то время, и на большом окне это читалось как наклейка поверх рамки.
	-- Осталась третья: внутри, с отступом от кромок. Так же посажены крестики во
	-- всех меню океана — правило одно на оба проекта.
	closeFill.AnchorPoint = Vector2.new(1, 0)
	closeFill.Position = UDim2.new(1, -10, 0, 10)
	closeBtn.TextSize = clamp(30, vw(3), 52)

	hint.Position = UDim2.new(0.5, 0, 1, -pad * 0.5)
	hint.Size = UDim2.new(1, -pad * 2, 0, subSize)
	hint.TextSize = clamp(13, vw(1.1), 18)
end)

-- ══════════ открытие / закрытие ══════════
-- ⚠️ Пати создаётся в КОНКРЕТНОЙ зоне: сервер ждёт createLobby(pad, размер).
-- Поэтому модал помнит, из какой зоны его открыли. Нажали ИГРАТЬ вне зоны —
-- окно откроется, но вместо молчаливого отказа скажем, куда встать.
local currentPad = nil

--[[ ⚠️ ПОСЛЕ ВЫХОДА ОКНО НЕ ОТКРЫВАЕТСЯ ТРИ СЕКУНДЫ.
     Нажав ВЫЙТИ, игрок остаётся стоять В ЗОНЕ — касание срабатывает снова, и
     окно тут же всплывало обратно. Отойти быстрее, чем приходит touchedPad,
     невозможно, так что дело не в скорости игрока: нужен именно запрет на
     повторный показ.

     ⚠️ ЗАПРЕТ СНИМАЕТСЯ НАЖАТИЕМ «ИГРАТЬ».
     Гасить ЛЮБОЕ открытие на три секунды нельзя: игрок, передумавший сразу,
     жал бы кнопку в пустоту и решил, что она сломана. Кулдаун держит только
     САМ по себе всплывающее окно, а осознанное нажатие проходит. ]]
local REOPEN_BLOCK = 0.3

--[[ ⚠️ ЗАКРЫЛ КРЕСТИКОМ — ЖДЁМ ПЕРЕНОСА, А НЕ ПОЛСЕКУНДЫ.
     Закрытие окна выносит игрока из зоны, и делает это сервер: сообщение туда,
     перенос, дым обратно. Пока это идёт, персонаж ЕЩЁ стоит на плите, и сторож
     по положению успевал открыть окно заново — оно мигало ровно в момент
     закрытия. Кулдаун покрывает перенос с запасом; объявлен здесь, а не рядом с
     кнопкой ВЫЙТИ, потому что замыкание крестика создаётся выше по файлу и
     увидело бы там пустое место. ]]
local CLOSE_KICK_BLOCK = 1.5
local blockUntil = 0

-- объявлены заранее: тела ниже, у блока выхода из пати, а зовём их отсюда
local setInParty, applyState, refreshPlayVisible
local inParty, menuHidesPlay, modalHidesPlay = false, false, false

--[[ ── ПЕРЕЛЁТ «ИГРАТЬ» → «СОЗДАТЬ» И ОБРАТНО ──
     Обе кнопки стоят почти в одной точке внизу экрана, поэтому мгновенная
     подмена одной другой читается как мигание. Пусть вместо этого СОЗДАТЬ
     вылетает из того места, где была ИГРАТЬ, и возвращается туда же при
     закрытии — глазу это видится одной кнопкой, которая меняет назначение.

     ⚠️ СМЕЩЕНИЕ СЧИТАЕМ ПО ФАКТИЧЕСКИМ КООРДИНАТАМ, А НЕ ПО ФОРМУЛАМ РАСКЛАДКИ.
     Обе кнопки расставляет relayout своими clamp-ами от размера окна, и вторая
     копия этих вычислений разошлась бы с первой при первой же правке. Спрашиваем
     у самих кадров, где они оказались (AbsolutePosition), и берём разницу.
     Пиксели тут сравнимы напрямую: масштабирования через UIScale у общего родителя
     нет, размеры считает раскладка. ]]
local MORPH = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local modalClosing = false
--[[ ⚠️ У КАЖДОГО ЗАКРЫТИЯ СВОЙ НОМЕР, И ОТЛОЖЕННЫЙ ХВОСТ ЕГО СВЕРЯЕТ.
     Закрытие теперь длится две десятых секунды, и за это время окно вполне
     могут открыть снова — шаг назад в зону, ответ сервера. Без номера хвост
     ПРЕДЫДУЩЕГО закрытия досчитал бы свои 0.2 с и погасил уже новое окно,
     вернув кнопку на исходную позицию посреди её же появления. ]]
local closeToken = 0

local function playCentre()
	return play.AbsolutePosition + play.AbsoluteSize * 0.5
end

local function createCentre()
	return createFill.AbsolutePosition + createFill.AbsoluteSize * 0.5
end

local function closeModal()
	if not modal.Visible then
		modalHidesPlay = false
		refreshPlayVisible()
		return
	end
	-- ⚠️ ПОВТОРНЫЕ ВЫЗОВЫ ВО ВРЕМЯ АНИМАЦИИ ИГНОРИРУЕМ.
	-- Закрыть просят из трёх мест разом (крестик, выход из зоны, ответ сервера),
	-- и второй вызов посреди перелёта дёрнул бы кнопку с полпути обратно.
	if modalClosing then return end
	modalClosing = true
	closeToken += 1
	local myToken = closeToken

	local home = createFill.Position
	local d = playCentre() - createCentre()
	TweenService:Create(createFill, MORPH,
		{ Position = home + UDim2.fromOffset(d.X, d.Y) }):Play()
	TweenService:Create(createScale, MORPH, { Scale = 0.82 }):Play()
	TweenService:Create(modalPop, MORPH, { Scale = 0.94 }):Play()

	task.delay(MORPH.Time, function()
		if closeToken ~= myToken then return end   -- окно успели открыть заново
		modalClosing = false
		modal.Visible = false
		-- вернуть кнопку на место: следующее открытие начнётся с чистого листа
		createFill.Position = home
		createScale.Scale = 1
		modalPop.Scale = 1
		modalHidesPlay = false
		refreshPlayVisible()
	end)
end

--[[ ⚠️ ГРАНИЦЫ ЗОНЫ ОБЪЯВЛЕНЫ ЗДЕСЬ, А НЕ В КОНЦЕ ФАЙЛА.
     Сначала этот блок лежал внизу, рядом со сторожем, который его и завёл. Но
     проверку зовёт ещё и обработчик сообщений сервера — а он выше по файлу, и
     на момент его работы insideZone была ещё nil: клиент падал с «attempt to
     call a nil value» ровно там, где должен был НЕ открывать окно. Отсюда и
     «не пофиксилось»: правка была верной, но не выполнялась.
     Объявление стоит перед первым потребителем — так порядок больше не
     зависит от того, кто первым вспомнит про эту функцию. ]]
--[[ ⚠️ ЭТОЙ ФУНКЦИИ НЕ БЫЛО ВООБЩЕ, И ПАДАЛА ОНА МОЛЧА.
     Опрос ниже звал insideZone, которой никто не объявлял. В Lua это не ошибка
     компиляции: строка вычисляется лениво, и вызов случался ТОЛЬКО когда окно
     уже открыто и пад известен — то есть ровно в тот момент, когда игрок
     собирался отойти. Поток опроса на этом умирал, унося с собой не только
     закрытие окна, но и всё остальное, что он делал: скрытие кнопки ИГРАТЬ под
     открытым меню тоже переставало работать после первого же захода в зону.

     ⚠️ МЕРКА ОДНА С СЕРВЕРОМ — ОБЩИЙ МОДУЛЬ LobbyZone.
     Раньше здесь лежала своя копия проверки, и она успела разойтись с
     серверной: у края одна сторона открывала окно, другая тем же кадром
     велела закрыть — то самое мигание. Теперь контур зоны считает один модуль
     по аттачментам светящейся рамки, и спорить двум сторонам не о чем.

     ⚠️ ПРИ СОМНЕНИИ СЧИТАЕМ, ЧТО ИГРОК ВНУТРИ. Нет персонажа (респавн), нет
     пада — окно не трогаем: самопроизвольно закрывшееся окно хуже, чем окно,
     задержавшееся на четверть секунды. ]]
--[[ ⚠️ МОДУЛЬ ЖДЁМ В ФОНЕ. НА СТАРТЕ НЕ ЖДЁМ ВООБЩЕ.
     Здесь стоял WaitForChild с таймаутом 10 с. Таймаут спасал от вечного
     зависания, но не от главного: ниже по файлу собирается ВЕСЬ интерфейс
     лобби — кнопка ИГРАТЬ, панель меню, окно пати. Пока строка ждала,
     экрана не существовало, и первые десять секунд после захода игрок видел
     мир без интерфейса, а нажатия уходили в никуда («кнопка ИГРАТЬ не
     работает первые секунды»).
     Модуль нужен только для точных границ зон и требуется не сразу. Поэтому
     интерфейс строится немедленно, а модуль подключается сам, когда доедет;
     до тех пор зоны считаются по коробке детали — грубее, но живо.
     Причин не доехать хватает: Rojo не перезапущен после правки
     project.json, место открыто из старого .rbxl, оборвалась синхронизация. ]]
local LobbyZone = nil
do
	local mod = ReplicatedStorage:FindFirstChild("LobbyZone")
	if mod then
		local ok, res = pcall(require, mod)
		if ok then LobbyZone = res end
	else
		task.spawn(function()
			local late = ReplicatedStorage:WaitForChild("LobbyZone", 30)
			if late then
				local ok, res = pcall(require, late)
				if ok then
					LobbyZone = res
					print("[ЛоббиUI] LobbyZone подключён (с задержкой)")
					return
				end
			end
			warn("[ЛоббиUI] модуль LobbyZone не доехал — границы зон считаю по детали зоны")
		end)
	end
end

--[[ ⚠️ ОТКРЫВАЕМ И ЗАКРЫВАЕМ ПО РАЗНЫМ ГРАНИЦАМ, ЧИСЛА — СЕРВЕРНЫЕ.
     Открытие идёт по границе входа в пати (ZONE_ENTER_MARGIN_XZ на сервере),
     закрытие — по границе выхода (ZONE_EXIT_MARGIN_XZ). Совпадение с сервером
     здесь важнее красоты: окно должно появляться ровно тогда, когда сервер уже
     готов записать игрока в пати, и уходить тогда же, когда он его вычёркивает.
     Разрыв между 0.4 и 1.2 — гистерезис: стоящего на кромке персонажа качает,
     и на одной общей границе окно мигало бы. ]]
local OPEN_MARGIN_XZ  = 0.4
local CLOSE_MARGIN_XZ = 0.8

--[[ Пад лежит внутри модели зоны, а контур строится по её рамке. Пока рамка
     не доехала, модуль сам вернёт запасной контур по самому паду. ]]
local function insideZone(pad, quiet, margin)
	if not (pad and pad.Parent and pad:IsA("BasePart")) then
		if not quiet then
			warn("[ЛоббиUI] зона потерялась — окно оставляю открытым")
		end
		return true
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return true end

	local m = margin or OPEN_MARGIN_XZ

	--[[ Запасная мерка на случай, когда модуля нет: коробка самой детали зоны.
	     Это ровно то, как считали до него — грубее рамки, но лучше, чем не
	     считать вовсе (без проверки окно открывалось бы посреди лобби). ]]
	if not LobbyZone then
		local rel = pad.CFrame:PointToObjectSpace(hrp.Position)
		local half = pad.Size * 0.5
		return math.abs(rel.X) <= half.X + m
			and math.abs(rel.Z) <= half.Z + m
			and math.abs(rel.Y) <= half.Y + 30
	end

	local shape = LobbyZone.shapeOf(pad.Parent, pad)
	if not shape then return true end
	return LobbyZone.contains(shape, hrp.Position, m)
end

local function openModal(pad)
	if os.clock() < blockUntil then return end

	--[[ ⚠️ УЖЕ ОТКРЫТОЕ ОКНО НЕ ОТКРЫВАЕМ ЗАНОВО.
	     Просьба открыть приходит не однажды: касание плиты, ответ сервера, а
	     теперь ещё и набор состава по присутствию — все они ведут сюда. Пока
	     окно просто появлялось, повтор был незаметен; с перелётом кнопки он стал
	     виден глазом — анимация запускалась заново с полпути, и открытие
	     выглядело рваным, будто окно дёргается несколько раз.
	     Если окно уже на экране, обновляем только зону и уходим. ]]
	if modal.Visible and not modalClosing then
		if pad then currentPad = pad end
		return
	end

	-- открываем поверх незавершённого закрытия: его хвост теперь не сработает
	closeToken += 1
	modalClosing = false
	currentPad = pad
	hint.Text = pad and "" or "Встань в зону телепорта, чтобы создать пати"
	relayout()
	modal.Visible = true
	-- окно выбора размера пати стоит ровно поверх кнопки ИГРАТЬ
	modalHidesPlay = true

	-- ⚠️ СМЕЩЕНИЕ БЕРЁМ, ПОКА ИГРАТЬ ЕЩЁ НА ЭКРАНЕ.
	-- refreshPlayVisible прячет её, а у скрытого кадра AbsolutePosition замирает
	-- на последнем значении — но полагаться на это не стоит: порядок вычислений
	-- раскладки не наш. Считаем сначала, прячем потом.
	local home = createFill.Position
	local d = playCentre() - createCentre()
	refreshPlayVisible()

	-- ⚠️ ЗАНИМАЕМ ЗОНУ СРАЗУ, КАК ОТКРЫЛИ ОКНО.
	-- Пока идёт выбор размера, чужие в эту зону не входят: сервер держит её за
	-- нами (claimZone) и снимет резерв, когда мы закроем окно или сойдём с плиты.
	if pad then lobbyEvent:FireServer("claimZone", pad) end

	createFill.Position = home + UDim2.fromOffset(d.X, d.Y)
	createScale.Scale = 0.82
	TweenService:Create(createFill, MORPH, { Position = home }):Play()
	TweenService:Create(createScale, MORPH, { Scale = 1 }):Play()

	modalPop.Scale = 0.92
	TweenService:Create(modalPop,
		TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Scale = 1 }):Play()
end

local function dismissModal()
	if not modal.Visible then return end
	--[[ ⚠️ ЗАКРЫЛ САМ — ВЫЛЕТАЕШЬ ИЗ ЗОНЫ.
	     Иначе игрок остаётся стоять на плите с закрытым окном: зона занята им
	     же, а открыть её заново он может только шагнув наружу и обратно.
	     Уносит его сервер — тем же переносом на точку выхода, что и кнопка
	     ВЫЙТИ, с дымом. ]]
	playUi("Leave_Teleport")   -- тот же звук, что у ВЫЙТИ: итог тот же — перенос с дымом
	blockUntil = os.clock() + CLOSE_KICK_BLOCK
	if currentPad then lobbyEvent:FireServer("releaseZone", currentPad, true) end
	closeModal()
end
closeBtn.Activated:Connect(dismissModal)
_G.CloseLobbyMenu_Party = dismissModal   -- открыли меню, стоя в зоне: окно пати уходит
-- ⚠️ ИГРАТЬ НЕ ОТКРЫВАЕТ ОКНО САМА.
-- Пати создаётся в конкретной зоне, поэтому кнопка просит сервер поставить нас
-- в свободную; окно откроется оттуда обычным путём — тем же сообщением, что и
-- при входе ногами. Если игрок уже стоит в зоне, сервер вернёт её же.
playBtn.Activated:Connect(function()
	playUi("Play_Click")
	blockUntil = 0   -- нажали сами: запрет на автопоказ больше не нужен
	lobbyEvent:FireServer("goToZone")
end)

createBtn.Activated:Connect(function()
	playUi("Play_Click")
	if not currentPad then
		hint.Text = "Встань в зону телепорта, чтобы создать пати"
		return
	end
	lobbyEvent:FireServer("createLobby", currentPad, partySize)
	closeModal()
end)

lobbyEvent.OnClientEvent:Connect(function(action, pad, data)
	if action == "zoneBusy" then
		-- в зоне уже кто-то выбирает размер: окна не будет, объясняем словами
		currentPad = nil
		closeModal()
		if typeof(_G.LobbyNotify) == "function" then
			pcall(_G.LobbyNotify, "Зона занята — там уже собирают пати")
		end
		return

	elseif action == "teleportFX" then
		--[[ ⚠️ ДЫМ РИСУЕМ ЗДЕСЬ, НА КЛИЕНТЕ, И ТЕМИ ЖЕ ЧИСЛАМИ, ЧТО В МЕНЮ КЛАССОВ.
		     Серверный эмиттер приходилось ждать вместе с его деталью, и на
		     коротком всплеске он попросту не успевал появиться. Локальный
		     рисуется тем же кадром — ровно как дым при смене класса, где он
		     давно работает.
		     Числа скопированы из ClassMenuUI (блок SMOKE_*): один и тот же клуб
		     в двух местах игры должен выглядеть одинаково. ]]
		-- ⚠️ Второй параметр обработчика зовётся pad — сюда сервер кладёт точку.
		-- Имя историческое: тем же местом приходит деталь зоны в других ветках.
		local pos, soundId = pad, data
		if typeof(pos) ~= "Vector3" then return end

		local node = Instance.new("Part")
		node.Name = "LobbyTeleportSmoke"
		node.Anchored = true
		node.CanCollide = false
		node.CanQuery = false
		node.CanTouch = false
		node.CastShadow = false
		node.Transparency = 1
		--[[ ⚠️ РАЗМЕР ЗДЕСЬ БОЛЬШЕ, ЧЕМ В МЕНЮ КЛАССОВ, А ПЛОТНОСТЬ — МЕНЬШЕ.
		     В превью клуб стоит вплотную к камере, в мире — в нескольких метрах,
		     поэтому облако шире и выше персонажа. Но густым его делать нельзя:
		     первый заход был на 30 частиц при почти непрозрачной середине, и
		     вместо хлопка дыма получалась белая заливка в пол-экрана, за которой
		     не видно ни игрока, ни того, что он исчез. Смысл эффекта — заметить
		     перемещение, а не спрятать его. Держим широкий, но редкий клуб. ]]
		node.Size = Vector3.new(3.6, 5.4, 3.6)   -- чуть шире и выше персонажа
		node.CFrame = CFrame.new(pos)
		node.Parent = workspace

		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Rate = 0
		e.Lifetime = NumberRange.new(0.38, 0.62)   -- хлопок, а не завеса
		e.Speed = NumberRange.new(5, 10)
		e.Drag = 6
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-110, 110)
		e.Color = ColorSequence.new(Color3.new(1, 1, 1))
		e.LightEmission = 0.12
		e.LightInfluence = 0
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.6),
			NumberSequenceKeypoint.new(0.45, 3.2),
			NumberSequenceKeypoint.new(1, 4.4),
		})
		--[[ Середина держится полупрозрачной: частицы накладываются друг на
		     друга, и то, что поодиночке выглядит лёгкой дымкой, вместе даёт
		     нужную плотность. Значение 0.25 из первой попытки складывалось в
		     сплошное молоко. ]]
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.12, 0.5),
			NumberSequenceKeypoint.new(0.55, 0.72),
			NumberSequenceKeypoint.new(1, 1),
		})
		--[[ ⚠️ ОБЪЁМНАЯ ФОРМА — ОТДЕЛЬНО И ПОД pcall.
		     Эти три свойства появились в движке позже остальных, и на старой
		     версии присваивание бросает ошибку — а вместе с ней пропал бы весь
		     дым. Не вышло — облако просто будет плоским. ]]
		pcall(function()
			e.Shape = Enum.ParticleEmitterShape.Sphere
			e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
			e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		end)
		e.Parent = node
		e:Emit(13)

		if typeof(soundId) == "string" and soundId ~= "" then
			local s = Instance.new("Sound")
			s.SoundId = soundId
			s.Volume = 0.7
			s.Parent = node
			s:Play()
		end

		task.delay(1.2, function()
			if node.Parent then node:Destroy() end
		end)

	elseif action == "touchedPad" then
		--[[ ⚠️ ПЕРЕД ОТКРЫТИЕМ СПРАШИВАЕМ СЕБЯ, А В РАМКЕ ЛИ МЫ.
		     Сервер зовёт окно по касанию контейнера, и если он по какой-то
		     причине померил зону не рамкой (Border не нашёлся, доехал позже),
		     окно всплывало у игрока, стоящего снаружи, — а сторож тут же его
		     закрывал. Так и получалось «открывается каждые несколько секунд».
		     Последнее слово за тем, кто рисует: не в рамке — окна нет.
		     Уже в пати — тоже нет: выбор размера не про нас. ]]
		if inParty then return end
		if pad and not insideZone(pad, true, OPEN_MARGIN_XZ) then return end
		openModal(pad)
	elseif action == "leftLobby" then
		currentPad = nil
		closeModal()
		setInParty(false)
	elseif action == "noFreeZone" then
		--[[ ⚠️ ОКНО ЗДЕСЬ НЕ ОТКРЫВАЕМ — СОЗДАВАТЬ ВСЁ РАВНО НЕГДЕ.
		     Раньше на «мест нет» всплывало окно выбора размера без зоны: нажать
		     в нём СОЗДАТЬ было нельзя, зато оно успевало мигнуть и закрыться,
		     когда игрока зачисляли в чью-то пати. Достаточно короткой подсказки —
		     сервер уже высадил игрока у общей точки рядом с зонами. ]]
		if typeof(_G.LobbyNotify) == "function" then
			pcall(_G.LobbyNotify, "Все зоны заняты — подожди, пока освободится")
		end

	elseif action == "lobbyState" then
		if applyState(data) then
			closeModal()   -- мы в пати: выбор размера больше не нужен
		end
	end
end)

-- ══════════ выход из пати ══════════
-- ⚠️ БЕЗ ЭТОЙ КНОПКИ ИГРОК ЗАПЕРТ. Как только пати создана, борта зоны
-- становятся непроходимыми (LobbyServer.setSealed) — выйти ногами нельзя.
-- Раньше выход давала старая панель с кнопкой Leave; её убрали, значит выход
-- обязан быть здесь, иначе передумать после выбора размера будет невозможно.
local leaveFill, leaveBtn = gradientButton(root, {
	Name = "LeaveParty", AnchorPoint = Vector2.new(0.5, 1),
	BorderSizePixel = 0, Visible = false, ZIndex = 3,
}, {
	FontFace = FONT_DISPLAY, TextColor3 = WHITE, Text = "ВЫЙТИ", ZIndex = 4,
})
corner(leaveFill, 12)
stroke(leaveFill, 2, BLACK)
gradient(leaveFill, CROSS_A, CROSS_B)
local leaveScale = new("UIScale", {}, leaveFill)
leaveBtn.MouseEnter:Connect(function()
	TweenService:Create(leaveScale, HOVER, { Scale = 1.06 }):Play()
end)
leaveBtn.MouseLeave:Connect(function()
	TweenService:Create(leaveScale, HOVER, { Scale = 1 }):Play()
end)
--[[ ⚠️ ПОСЛЕ ВЫХОДА ОКНО НЕ ДОЛЖНО ВЕРНУТЬСЯ САМО.
     Окно теперь открывается по положению: стоишь в свободной зоне — оно есть.
     А выход занимает доли секунды (растворение, перенос, сборка), и всё это
     время игрок формально ещё стоит в зоне — Heartbeat успевал открыть окно
     заново, оно мигало и исчезало вместе с переносом.
     Кулдаун покрывает всю анимацию с запасом. ]]
local LEAVE_BLOCK = 1.5

leaveBtn.Activated:Connect(function()
	playUi("Leave_Teleport")
	blockUntil = os.clock() + REOPEN_BLOCK
	closeModal()
	blockUntil = os.clock() + LEAVE_BLOCK
	lobbyEvent:FireServer("leaveLobby")
end)

table.insert(layouts, function()
	local w = clamp(150, vw(13), 220)
	local h = clamp(44, vh(6.5), 62)
	leaveFill.Size = UDim2.fromOffset(w, h)
	-- ВЫЙТИ занимает то же место, что и ИГРАТЬ (одна кнопка сменяет другую),
	-- поэтому и высоту берёт оттуда же — иначе она осталась бы висеть в центре
	-- экрана, откуда ИГРАТЬ только что опустили
	leaveFill.Position = UDim2.new(0.5, 0, 1, -(barTopOffset + PLAY_GAP()))
	leaveBtn.TextSize = clamp(18, vw(1.7), 26)
end)

-- Пока пати собирается, ИГРАТЬ не нужна: игра уже создаётся.
-- Кнопку прячут две причины сразу: игрок в пати и открытое меню. Держим их
-- отдельными флагами и сводим в одном месте, иначе одна причина затирает другую.
function setInParty(v)
	inParty = v
	refreshPlayVisible()
end

function refreshPlayVisible()
	-- причин спрятать кнопку две: открыто чужое меню или своё окно
	-- «Создать пати». Сводим их здесь, чтобы одна не затирала другую
	local hide = menuHidesPlay or modalHidesPlay
	leaveFill.Visible = inParty and not hide
	play.Visible = not inParty and not hide

	--[[ ⚠️ ПАНЕЛЬ МЕНЮ БОЛЬШЕ НЕ ПРЯЧЕМ — ТОЛЬКО БАЛАНС.
	     Панель пряталась потому, что рисовалась поверх открытого меню. Это
	     лечится порядком отрисовки, а не исчезновением: у неё теперь свой
	     ScreenGui ниже меню (см. barScreen). Панель нужна на экране — из неё и
	     переключаются между окнами.
	     Баланс прячем по-прежнему: у меню классов внизу своя строка баланса,
	     и две одинаковые цифры на экране только путают. ]]
	if typeof(_G.SetLobbyBalanceVisible) == "function" then
		_G.SetLobbyBalanceVisible(not menuHidesPlay)
	end
end

--[[ ⚠️ СОСТОЯНИЕ СЧИТАЕМ ИЗ СОСТАВА ПАТИ, А НЕ ИЗ ФАКТА СИГНАЛА.
     Сначала ВЫЙТИ включалась по приходу lobbyState и выключалась только по
     leftLobby. Стоило одному leftLobby не дойти — кнопка залипала на экране
     навсегда, а ИГРАТЬ вместе с ней пропадала. Теперь смотрим, есть ли МЫ в
     списке игроков: такой признак сам себя чинит на следующем же обновлении.
     На телепорте прячем тоже — выходить уже поздно. ]]
function applyState(state)
	local mine = false
	if type(state) == "table" and type(state.playerNames) == "table" then
		for _, n in ipairs(state.playerNames) do
			if n == player.Name then mine = true break end
		end
	end
	setInParty(mine and not (type(state) == "table" and state.teleporting))
	return mine
end

_G.ShowPartyState = applyState

--[[ ⚠️ СТРАХОВКА ОТ СТАРЫХ ОКОН ЛОББИ.
     Я сперва решил, что «Create Group» рисует устаревший дубль скрипта в
     плейсе. Оказалось иначе: падал сам этот файл (см. цвета слотов выше), и
     LobbyClient честно уходил в запасную ветку. Диагноз был неверный, а вот
     страховка пригодилась и осталась: если старое окно всё же где-то всплывёт
     — из дубля, из отката, из чужого плагина — оно будет погашено, а в лог
     уйдёт строка с именем. Свои экраны не трогаем, у них другие имена. ]]
local ROGUE = { LobbyCreateGui = true, LobbyWaitGui = true }
local warned = false

local function muteRogue(gui)
	if not (gui:IsA("ScreenGui") and ROGUE[gui.Name]) then return end
	gui.Enabled = false
	if not warned then
		warned = true
		warn(("[ЛоббиUI] всплыло старое окно лобби %q — гашу. Если это повторяется, "
			.. "ищи лишнюю копию LobbyClient мимо Rojo в "
			.. "StarterPlayer.StarterPlayerScripts."):format(gui.Name))
	end
end

playerGui.ChildAdded:Connect(muteRogue)
for _, g in ipairs(playerGui:GetChildren()) do muteRogue(g) end

--[[ ⚠️ ДОРОЖКИ К ЗОНЕ БОЛЬШЕ НЕТ.
     Цепочка шевронов от игрока к свободной зоне убрана по просьбе: на траве
     она читалась мусором и спорила с ручными стрелками, которые расставлены
     осмысленно. Всё, что её обслуживало — пул деталей, поиск ближайшей зоны,
     покадровая раскладка — удалено целиком, а не спрятано: спрятанный код
     живёт вечно и мешает следующему, кто сюда придёт.

     Ручные стрелки (деталь с именем ArrowGlow) остались и работают как прежде.
]]

-- ⚠️ Цвет и картинка стрелок жили в блоке дорожки и уехали вместе с ним, а
-- ручные стрелки их используют. Объявляем рядом с единственным потребителем.
-- Без картинки было бы хуже, чем просто «не видно»: Texture нельзя присвоить
-- nil, и создание стрелки падало бы с ошибкой.
local PATH_COLOR = Color3.new(1, 1, 1)
local CHEVRON_IMAGE = "rbxassetid://96208582594172"

--[[ ⚠️ РУЧНЫЕ ЧЕВРОНЫ: ДЕТАЛЬ С ИМЕНЕМ ArrowGlow.
     Дорожку к зоне скрипт выкладывает сам, но иногда стрелка нужна в
     конкретном месте — у входа, у трапа, у кнопки. Ставишь в Studio обычную
     деталь, называешь ArrowGlow — и на её ВЕРХНЮЮ грань ложится тот же чеврон
     с той же пульсацией.

     ⚠️ НАПРАВЛЕНИЕ ЗАДАЁТ ПОВОРОТ САМОЙ ДЕТАЛИ: остриё смотрит туда же, куда
     её «перёд». Разверни деталь в Studio — развернётся и стрелка.
     ⚠️ Деталь стоит сделать невидимой (Transparency = 1) и неколлидной: она
     нужна только как площадка под рисунок.
     ⚠️ Размер площадки — размер стрелки. Пропорции лучше держать около 4:3,
     иначе картинку растянет. ]]
local MANUAL_ARROW_NAME = "ArrowGlow"
local manualArrows = {}

--[[ ⚠️ СТРЕЛКА ЕДЕТ ОТДЕЛЬНОЙ ДЕТАЛЬЮ, А НЕ ПРОКРУТКОЙ ТЕКСТУРЫ.
     Texture катать умеет, но у неё нет МАСКИ: сделать так, чтобы рисунок
     проявлялся снизу и таял сверху, ею нельзя — прозрачность у Texture одна на
     всю картинку. Поэтому поверх площадки ездят одна-две маленькие детали со
     своим Decal: у каждой своя прозрачность, и на концах пути она уходит в
     ноль. Отсюда и появление с исчезновением.

     ⚠️ Штук именно одна-две. Прокрутка текстуры сыпала мелкие чевроны пачкой —
     на скрине их набралось пять, и стрелка перестала читаться как стрелка. ]]
local ARROW_TRAVEL_SPEED = 0.55   -- проходов по детали в секунду
local ARROW_COPIES = 2            -- сколько стрелок едет одновременно
--[[ ⚠️ ОДНО ЧИСЛО НА ВСЁ НАПРАВЛЕНИЕ.
     Сначала ход и рисунок были отдельными настройками, и я развернул только
     картинку — вышло, что едет в одну сторону, а смотрит в другую. Такие две
     ручки обязаны рассинхронизироваться. Теперь направление задаётся ОДНИМ
     числом, а разворот рисунка вычисляется из него: разойтись они больше не
     могут.

     1  — эффект идёт к «переду» детали (куда смотрит её LookVector)
     -1 — к хвосту. Не туда поехало — меняешь знак, и всё. ]]
local ARROW_DIR = -1
local ARROW_IMAGE_FLIP = (ARROW_DIR == 1) and 180 or 0

local function adoptManualArrow(part)
	if not (part:IsA("BasePart") and part.Name == MANUAL_ARROW_NAME) then return end
	if part:FindFirstChild("ArrowGlowRider") then return end
	if CHEVRON_IMAGE == "" then return end

	-- Пропорции картинки 4:3; ширину берём от площадки, длину считаем из неё,
	-- иначе чеврон растянет вслед за деталью.
	local w = part.Size.X
	local l = w * 0.75
	local riders = {}
	for i = 1, ARROW_COPIES do
		local rider = Instance.new("Part")
		rider.Name = "ArrowGlowRider"
		rider.Anchored = true
		rider.CanCollide = false
		rider.CanQuery = false
		rider.CanTouch = false
		rider.CastShadow = false
		rider.Transparency = 1
		rider.Size = Vector3.new(w, 0.05, l)
		rider.Parent = part

		local decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Top
		decal.Texture = CHEVRON_IMAGE
		decal.Color3 = PATH_COLOR
		decal.Transparency = 1
		decal.Parent = rider
		riders[i] = { part = rider, decal = decal }
	end
	table.insert(manualArrows, { host = part, riders = riders })
end

for _, d in ipairs(workspace:GetDescendants()) do adoptManualArrow(d) end
workspace.DescendantAdded:Connect(adoptManualArrow)

-- ⚠️ Часы нужны ручным стрелкам: по ним считается их ход и растворение.
local pathClock = 0
RunService.RenderStepped:Connect(function(dt)
	pathClock += dt
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	-- ⚠️ Ручные стрелки обновляем ДО этой проверки — они не зависят от того,
	-- ведём ли мы сейчас дорожку к зоне.
	for _, a in ipairs(manualArrows) do
		if a.host.Parent then
			local halfZ = a.host.Size.Z * 0.5
			local lift = a.host.Size.Y * 0.5 + 0.06
			for i, r in ipairs(a.riders) do
				-- t: 0 — хвост площадки, 1 — её нос. Копии разнесены по фазе.
				local t = (pathClock * ARROW_TRAVEL_SPEED + (i - 1) / ARROW_COPIES) % 1
				local z = (halfZ - t * (halfZ * 2)) * ARROW_DIR
				r.part.CFrame = a.host.CFrame * CFrame.new(0, lift, z)
					* CFrame.Angles(0, math.rad(ARROW_IMAGE_FLIP), 0)
				-- ⚠️ Синус даёт ноль на обоих концах и максимум в середине —
				-- ровно «появилась, прошла, растаяла», без отдельных условий.
				r.decal.Transparency = 1 - math.sin(t * math.pi) * 0.9
			end
		end
	end

end)

--[[ ⚠️ ПОКА ОТКРЫТО ЛЮБОЕ МЕНЮ, КНОПКУ ИГРАТЬ ПРЯЧЕМ.
     Она висит по центру экрана и перекрывала собой панель наград, магазина и
     всё остальное.

     ⚠️ СМОТРИМ НА ЧУЖИЕ ОКНА, А НЕ НА СВОИ КЛИКИ.
     Напрашивалось прятать её прямо в обработчике кнопки меню — но меню
     закрываются своим крестиком, а классы открываются ещё и клавишей у орба.
     Признак «что-то открыто» пришлось бы гасить в пяти чужих файлах, и он бы
     разъехался при первом же новом меню. Поэтому просто смотрим, видно ли на
     экране чужую панель: такой признак не забудешь обновить.

     Опознаём по общей для всех меню форме: ScreenGui из списка ниже, внутри
     кадр «Overlay» (у меню классов — «Root»). Имена собраны из самих файлов. ]]
local MENU_GUIS = {
	WeaponShopGui = true, WeaponUpgradeGui = true, ClassMenuGui = true,
	DailyRewardsGui = true, PirateShopGui = true, SaveMenuGui = true,
}

local function anyMenuOpen()
	for _, gui in ipairs(playerGui:GetChildren()) do
		if gui:IsA("ScreenGui") and MENU_GUIS[gui.Name] and gui.Enabled then
			for _, d in ipairs(gui:GetDescendants()) do
				if d:IsA("GuiObject") and (d.Name == "Overlay" or d.Name == "Root")
					and d.Visible then
					return true
				end
			end
		end
	end
	return false
end


--[[ ⚠️ ВЫХОД ИЗ ЗОНЫ СТЕРЕЖЁМ КАЖДЫЙ КАДР, А НЕ РАЗ В ЧЕТВЕРТЬ СЕКУНДЫ.
     Проверка стоит трёх сравнений, а четверть секунды задержки на закрытии окна
     видна глазом: игрок отошёл, а меню ещё висит — и это читается как «не
     работает». Остальное в опросе ниже (какие меню открыты) столько внимания не
     стоит, поэтому оно там и остаётся. ]]
--[[ ⚠️ ОКНО ОТКРЫВАЕТСЯ ПО ПОЛОЖЕНИЮ, А НЕ ПО КАСАНИЮ ПЛИТЫ.
     Раньше открытие висело на событии Touched, а закрытие — на том, стоит ли
     игрок в рамке. Два разных признака на один вопрос дают ровно то, на что
     жаловались: у края окно мигало (касание было, положение говорило «снаружи»),
     а если встать в зону и не двигаться, повторного касания не случалось вовсе —
     «стою внутри, а окна нет».
     Теперь признак один. Зону ищем сами: у моделей TeleportZone* сервер держит
     атрибут Free, по нему и видно, свободна ли она. ]]
local ZONE_PREFIX   = "TeleportZone"
local TRIGGER_NAMES = { "ZoneContainer", "LobbyPos", "Trigger", "Pad" }

local zonesCache, zonesAt = nil, 0

local function knownZones()
	-- список зон почти не меняется, но модель могут догрузить позже — освежаем
	if zonesCache and os.clock() - zonesAt < 5 then return zonesCache end
	local out = {}
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("Model") and d.Name:sub(1, #ZONE_PREFIX) == ZONE_PREFIX then
			for _, n in ipairs(TRIGGER_NAMES) do
				local t = d:FindFirstChild(n, true)
				if t and t:IsA("BasePart") then
					table.insert(out, { pad = t, zone = d })
					break
				end
			end
		end
	end
	zonesCache, zonesAt = out, os.clock()
	return out
end

-- В какой зоне игрок стоит ПРЯМО СЕЙЧАС — по границе ВХОДА: окно должно
-- появляться там же, где сервер уже готов записать игрока в пати. Закрытие
-- идёт по более широкой границе выхода, и этот зазор и есть гистерезис.
local function zoneUnderPlayer()
	for _, z in ipairs(knownZones()) do
		if z.pad.Parent and insideZone(z.pad, true, OPEN_MARGIN_XZ) then return z end
	end
	return nil
end

RunService.Heartbeat:Connect(function()
	--[[ Стоим в свободной зоне — окно должно быть открыто. Кулдаун после
	     закрытия крестиком уважаем: иначе окно вернулось бы тем же кадром. ]]
	-- поверх открытого меню окно пати не выскакивает: дождётся, пока меню закроют
	if not modal.Visible and not inParty and os.clock() >= blockUntil
		and playerGui:GetAttribute("LobbyMenuOpen") ~= true then
		local z = zoneUnderPlayer()
		if z and z.zone:GetAttribute("Free") ~= false then
			openModal(z.pad)
		end
	end

	if modal.Visible and currentPad and not insideZone(currentPad, true, CLOSE_MARGIN_XZ) then
		-- ушёл ногами: зону отпускаем, но не толкаем — он и так снаружи
		lobbyEvent:FireServer("releaseZone", currentPad, false)
		currentPad = nil
		closeModal()
	end
end)

--[[ ⚠️ ПО СОБЫТИЮ, А НЕ ОПРОСОМ.
     Был опрос раз в четверть секунды, и каждый раз он перебирал ВСЕ объекты всех
     меню (у наград их тысячи) — кнопка ИГРАТЬ заметно висела поверх только что
     открытого окна. Теперь подписываемся на Visible у кадров «Overlay»/«Root» и на
     Enabled самих экранов: открыл меню — кнопка пропала в том же кадре.
     Редкий опрос раз в секунду оставлен страховкой. ]]
local playHidden = false
local savedTouchControls
local guiService = game:GetService("GuiService")
local function recheckMenus()
	local other = anyMenuOpen()
	-- пока открыто меню, панель выше его затемнения: из любого окна сразу переходят в другое
	-- (окна до панели не достают — Layout.modal заканчивает их над navTop)
	barScreen.DisplayOrder = other and 122 or 55
	-- классы и арсенал занимают весь экран: панель не закрывает персонажа и пушку
	local full = false
	for _, name in ipairs({ "ClassMenuGui", "WeaponUpgradeGui" }) do
		local g = playerGui:FindFirstChild(name)
		if g and g:FindFirstChild("Root") and g.Root.Visible then full = true end
	end
	bar.Visible = not full
	playerGui:SetAttribute("LobbyWindowBusy", other or modal.Visible)
	local want = other or playerGui:GetAttribute("StarterOfferOpen") == true
	if want ~= playHidden then
		playHidden = want
		playerGui:SetAttribute("LobbyMenuOpen", want)
		if want then
			savedTouchControls = guiService.TouchControlsEnabled
			guiService.TouchControlsEnabled = false
		elseif savedTouchControls ~= nil then
			guiService.TouchControlsEnabled = savedTouchControls
			savedTouchControls = nil
		end
		menuHidesPlay = want
		refreshPlayVisible()
	end
end
playerGui:GetAttributeChangedSignal("StarterOfferOpen"):Connect(recheckMenus)
modal:GetPropertyChangedSignal("Visible"):Connect(recheckMenus)
local function focusLobby()
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and barScreen.Enabled
		and not guiService.SelectedObject and not playHidden and not anyMenuOpen() and not modal.Visible then
		guiService.SelectedObject = play.Visible and playBtn or menuItems[3].btn
	end
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function() task.defer(focusLobby) end)
barScreen:GetPropertyChangedSignal("Enabled"):Connect(function() task.defer(focusLobby) end)
task.defer(focusLobby)
script.Destroying:Connect(function()
	if savedTouchControls ~= nil then guiService.TouchControlsEnabled = savedTouchControls end
	playerGui:SetAttribute("LobbyMenuOpen", nil)
end)
local function watchMenuFrame(d)
	if d:IsA("GuiObject") and (d.Name == "Overlay" or d.Name == "Root") then
		d:GetPropertyChangedSignal("Visible"):Connect(recheckMenus)
	end
end
local function watchMenuGui(g)
	if not (g:IsA("ScreenGui") and MENU_GUIS[g.Name]) then return end
	g:GetPropertyChangedSignal("Enabled"):Connect(recheckMenus)
	for _, d in ipairs(g:GetDescendants()) do watchMenuFrame(d) end
	g.DescendantAdded:Connect(watchMenuFrame)
	recheckMenus()
end
for _, g in ipairs(playerGui:GetChildren()) do watchMenuGui(g) end
playerGui.ChildAdded:Connect(watchMenuGui)
playerGui.ChildRemoved:Connect(recheckMenus)
task.spawn(function()
	while true do
		task.wait(1)
		recheckMenus()
	end
end)

--[[ ⚠️ ПРЯЧЕМ ИГРАТЬ ПО ФАКТУ ВИДИМОСТИ ОКНА, А НЕ ТОЛЬКО ПО ФЛАГУ В openModal.
     Флаг ставится там, где окно открывают, и это верно ровно до тех пор, пока
     его открывают ЧЕРЕЗ эту функцию. Стоит показать модал в обход (другой
     вызов, старая копия скрипта, оставшаяся в плейсе с прошлой публикации) — и
     флаг остаётся ложным, а кнопка ИГРАТЬ торчит из-под окна, ровно как на
     проде. Подписка на саму видимость закрывает этот класс расхождений целиком:
     источник правды один — видно окно или нет. ]]
modal:GetPropertyChangedSignal("Visible"):Connect(function()
	modalHidesPlay = modal.Visible
	refreshPlayVisible()
end)

--[[ ⚠️ ПАНЕЛЬ УБИРАЕТ ТОЛЬКО МЕНЮ-ВИТРИНА, И ТОЛЬКО ПОКА ОНО ОТКРЫТО.
     Обычные окна панель не прячут намеренно (см. refreshPlayVisible): из неё
     переключаются между магазином, арсеналом и классами, и исчезающий ряд
     кнопок этот переход ломает.
     Но арсенал — не окно, а вид на витрину: камера уезжает к пушкам, и ряд
     кнопок вместе с подложкой оказывается прямо поверх модели. Такому меню
     даём ручку убрать панель на время показа и вернуть на закрытии.
     ⚠️ Возврат обязателен в ЛЮБОМ исходе закрытия, иначе игрок останется в
     лобби без единой кнопки. ]]
_G.SetLobbyMenuBarVisible = function(visible)
	barScreen.Enabled = visible and true or false
end

_G.OpenPartyModal = openModal

relayout()
print("[ЛоббиUI] экран собран: ИГРАТЬ, меню из " .. #MENU
	.. " кнопок, кристалл, модал «Создать пати»")
