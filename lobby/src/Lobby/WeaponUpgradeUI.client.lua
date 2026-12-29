--------------------------------------------------------------------
-- WeaponUpgradeUI.client.lua — АРСЕНАЛ (витрина пушек)
--
-- Слева пушка на носу боевого катера, справа имя, звёзды, характеристики «было → станет»
-- и одна кнопка: «Купить» / «Улучшить» / «Максимум», ниже карточки. Вид — ShowcaseScreen.
--
-- ⚠️ ЭТО НЕ ОКНО ПОВЕРХ ЛОББИ, А ВИТРИНА. Как в меню классов: камера уезжает
-- на парт Camera_Arsenal, персонаж замирает, а сама пушка — НАСТОЯЩАЯ модель
-- из Workspace, стоящая в Arsenal_Circle.
--
-- ⚠️ ПУШКИ НЕ КЛОНИРУЮТСЯ И НЕ УДАЛЯЮТСЯ. Они все стоят в мире на своих
-- местах, а меню лишь ГАСИТ лишние — локально, у одного клиента. Поэтому двое
-- в лобби одновременно видят каждый свою выбранную пушку, и никто никому не
-- мешает. Локальность держится на LocalTransparencyModifier и Enabled — эти
-- свойства не реплицируются и сервером не перетираются (в лобби он вообще не
-- трогает Transparency моделей).
--
-- Данные: WeaponUpgradeConfig (общий с игрой), баланс и уровни — атрибуты
-- игрока, покупка и прокачка — RemoteFunction WeaponUpgradeAction.
--------------------------------------------------------------------

local Players           = game:GetService("Players")
local TweenService      = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local Layout = require(ReplicatedStorage:WaitForChild("LobbyLayout"))
local Screen = require(ReplicatedStorage:WaitForChild("ShowcaseScreen"))
local Config        = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local upgradeRemote = ReplicatedStorage:WaitForChild("WeaponUpgradeAction")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
---------------------------------------------------------------- мелкие помощники

local ARSENAL_MODEL = "Arsenal_Circle"   -- модель-подставка со всеми пушками
local CAMERA_PART   = "Camera_Arsenal"   -- парт-ориентир: позиция И угол камеры

--[[ Модель конкретной пушки внутри витрины. Основное правило прежнее:
     имя модели = id из каталога.

     ⚠️ ПРИНИМАЕМ И ИМЯ С НОМЕРОМ: "Deffender_1" для id "Deffender".
     Пушки в витрину ставят копиями из мира, а Studio при дублировании сама
     дописывает суффикс. По точному имени такая модель не находилась, и ПВО в
     меню просто не появлялось — пустая подставка без единой ошибки в логе.
     Совпадением считаем только id целиком или id + "_": "Cannon" не должен
     цеплять "CannonBall", а "Pulemet_lvl_1" и "Pulemet_lvl_2" обязаны
     остаться разными пушками. ]]
local function matchesId(name, id)
	if name == id then return true end
	return #name > #id
		and string.sub(name, 1, #id) == id
		and string.sub(name, #id + 1, #id + 1) == "_"
end
local function partCount(inst)
	if inst:IsA("BasePart") then return 1 end
	local n = 0
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then n += 1 end
	end
	return n
end

local function bestMatch(list, id)
	local best, bestN
	for _, d in ipairs(list) do
		if (d:IsA("Model") or d:IsA("BasePart")) and matchesId(d.Name, id) then
			local n = partCount(d)
			if not bestN or n > bestN then best, bestN = d, n end
		end
	end
	return best
end
local arsenalRoot, cameraPart

local function findFirstNamed(name)
	return workspace:FindFirstChild(name) or workspace:FindFirstChild(name, true)
end

local function asPart(inst)
	if not inst then return nil end
	if inst:IsA("BasePart") then return inst end
	if inst:IsA("Model") then
		return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
	end
	return nil
end

-- ⚠️ ИЩЕМ ПРИ КАЖДОМ ОТКРЫТИИ, А НЕ ОДИН РАЗ НА СТАРТЕ.
-- Лобби собирают в Studio, модели переставляют и переименовывают; кэш на весь
-- сеанс означал бы «меню сломалось до перезахода». Тот же приём в меню классов.
--[[ ⚠️ ИМЯ ВИТРИНЫ СРАВНИВАЕМ БЕЗ ОГЛЯДКИ НА РЕГИСТР.
     FindFirstChild регистр учитывает, а в плейсе модель называется
     «Arsenal_circle» — с маленькой «c». Одна буква, и меню искало то, чего
     нет: подставка пустая, в логе одна строчка предупреждения.
     Заодно решаем спор одноимённых: если таких моделей в мире несколько
     (копия осталась от старой сцены), берём ту, в которой лежит БОЛЬШЕ пушек
     из каталога — витрина это та, где стоят пушки. Остальные называем в логе
     поимённо, чтобы лишнюю было видно и можно было удалить. ]]
local function findShowcase()
	local want = string.lower(ARSENAL_MODEL)
	local best, bestScore, others = nil, nil, {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if (d:IsA("Model") or d:IsA("Folder")) and string.lower(d.Name) == want then
			local score = 0
			for _, w in ipairs(Config.Weapons) do
				if bestMatch(d:GetChildren(), w.id) then score += 1 end
			end
			if not bestScore or score > bestScore then
				if best then table.insert(others, best:GetFullName()) end
				best, bestScore = d, score
			else
				table.insert(others, d:GetFullName())
			end
		end
	end
	if #others > 0 then
		warn(("[Арсенал] в мире несколько моделей «%s»: выбрана %s (пушек %d), "
			.. "мимо прошли: %s"):format(ARSENAL_MODEL, best and best:GetFullName() or "—",
			bestScore or 0, table.concat(others, ", ")))
	end
	return best
end

local cameraRest, deckAt, deckWidth   -- ракурс и точка пушки в покое
-- точка под пушку на носу катера
local function findDeck()
	local spot = findFirstNamed("GunSpot")
	return spot and spot:IsA("BasePart") and spot or nil
end
local function resolveWorldRefs()
	arsenalRoot = findShowcase()
	cameraPart = asPart(workspace:FindFirstChild(CAMERA_PART) or findFirstNamed(CAMERA_PART))
	-- метка качается вместе с кругом; ракурс берём один раз, спокойный
	cameraRest = cameraRest or (cameraPart and cameraPart.CFrame)
	local deck = not deckAt and findDeck()
	if deck then
		deckAt = deck.Position
		deckWidth = math.max(deck.Size.X, deck.Size.Y, deck.Size.Z)
	end
	if not arsenalRoot then
		warn("[Арсенал] в Workspace нет модели «" .. ARSENAL_MODEL .. "» — показывать нечего")
	end
	if not cameraPart then
		warn("[Арсенал] в Workspace нет парта «" .. CAMERA_PART .. "» — камера не поедет")
	end
end

--[[ ⚠️ ЧТО В ВИТРИНЕ ДЕКОРАЦИЯ, А ЧТО — ПУШКА.
     Раньше меню трогало только модели, названные точно как id из каталога, и
     этого не хватило: геометрия пушки может лежать под своим именем (её
     собрали в Studio из тулбокса), и тогда она видна ВСЕГДА — какую бы пушку
     игрок ни выбрал. Именно это и видно в лобби: на кругу стоит пушка, хотя
     выбрана другая.
     Поэтому правило перевёрнуто: всё, что лежит в витрине, считается пушкой и
     гасится, КРОМЕ явной декорации — подставки, спасательного круга и парта
     камеры. Список декораций проверяется по имени и по атрибуту, чтобы новую
     деталь можно было пометить прямо в Studio, не трогая код:
       поставь модели атрибут ShowcaseKeep = true — и она останется видимой. ]]
local KEEP_MARKS = { "platform", "life saver", "camera", "lifesaver", "stall" }

local function isDecor(inst)
	if inst:GetAttribute("ShowcaseKeep") == true then return true end
	local name = string.lower(inst.Name)
	for _, mark in ipairs(KEEP_MARKS) do
		if string.find(name, mark, 1, true) then return true end
	end
	return false
end


--[[ ⚠️ СНАЧАЛА ПРЯМЫЕ ДЕТИ ВИТРИНЫ, И ТОЛЬКО ПОТОМ ГЛУБЖЕ.
     Здесь стоял FindFirstChild(id, true) — рекурсивный поиск по ВСЕЙ витрине,
     и он побеждал разбор по именам ниже. Достаточно одной детали с таким
     именем внутри чужой пушки (крепёж, хитбокс, аттач), чтобы «моделью ПВО»
     оказалась она: настоящее ПВО при этом гасилось как чужое, а показывалась
     невидимая деталь. Снаружи — пустая подставка без единой ошибки.
     Пушки кладут прямо в витрину, поэтому её дети и есть правильный ответ.
     Если подходящих детей несколько, берём тот, в котором БОЛЬШЕ деталей:
     рядом с настоящей моделью часто лежит пустышка-заготовка. ]]

local function weaponModel(id)
	if not arsenalRoot then return nil end
	return bestMatch(arsenalRoot:GetChildren(), id)
		or bestMatch(arsenalRoot:GetDescendants(), id)
end

--[[ ⚠️ СНИМОК ВИДИМОСТИ, А НЕ «ВЕРНУТЬ НОЛЬ».
     У пушек бывают заведомо прозрачные детали — хитбоксы, крепёж, невидимые
     точки крепления. Показать их «Transparency = 0» значит проявить то, чего
     никто не рисовал. Поэтому запоминаем исходное значение каждого свойства и
     возвращаем именно его — приём взят из меню классов (там так прячут орб).
     Что гасим, кроме прозрачности: наклейки и текстуры, частицы, лучи, свет,
     таблички, промпты и подсветку — прозрачность их не берёт, они рисуются
     сами по себе и остались бы висеть в воздухе от «скрытой» пушки. ]]
local visSnapshot = {}   -- [Instance] = { prop = имя, val = исходное }

local function capture(inst)
	if visSnapshot[inst] ~= nil then return end
	if inst:IsA("BasePart") then
		visSnapshot[inst] = { prop = "part", val = inst.CanCollide, tr = inst.Transparency }
	elseif inst:IsA("Decal") or inst:IsA("Texture") then
		visSnapshot[inst] = { prop = "Transparency", val = inst.Transparency }
	elseif inst:IsA("ParticleEmitter") or inst:IsA("Trail") or inst:IsA("Beam")
		or inst:IsA("Fire") or inst:IsA("Smoke") or inst:IsA("Sparkles")
		or inst:IsA("Light") or inst:IsA("SurfaceGui") or inst:IsA("BillboardGui")
		or inst:IsA("ProximityPrompt") or inst:IsA("Highlight") then
		visSnapshot[inst] = { prop = "Enabled", val = inst.Enabled }
	end
end

local function setModelVisible(model, visible)
	if not model then return end
	for _, d in ipairs(model:GetDescendants()) do
		capture(d)
		local s = visSnapshot[d]
		if s then
			if s.prop == "part" then
				--[[ ⚠️ ГАСИМ ДВУМЯ СПОСОБАМИ СРАЗУ, И ЭТО НЕ ПЕРЕСТРАХОВКА.
				     LocalTransparencyModifier — честный локальный слой, он не
				     реплицируется. Но движок сбрасывает его сам в нескольких случаях
				     (перезапись CFrame, смена родителя, работа с персонажем), и деталь
				     тогда проявляется обратно. Прямая Transparency таких сюрпризов не
				     знает, а сервер лобби её не трогает вовсе — проверено по всем
				     четырём серверным скриптам, там нет ни одной записи Transparency
				     на модели Workspace. Поэтому пишем оба, а при показе возвращаем
				     ИСХОДНУЮ прозрачность из снимка, а не ноль: у пушек есть заведомо
				     прозрачные детали — хитбоксы и крепёж.
				     Коллизии и лучи снимаем отдельно: иначе игрок упрётся в невидимую
				     пушку, а клик мышью попадёт в неё вместо карточки. ]]
				d.LocalTransparencyModifier = visible and 0 or 1
				d.Transparency = visible and (s.tr or 0) or 1
				d.CanCollide = visible and s.val or false
				d.CanQuery = visible
				d.CanTouch = visible
			elseif s.prop == "Transparency" then
				d.LocalTransparencyModifier = visible and 0 or 1
				d.Transparency = visible and s.val or 1
			else
				--[[ ⚠️ ТАБЛИЧКИ И ПРОМПТЫ НЕ ВОЗВРАЩАЕМ ДАЖЕ ВЫБРАННОЙ ПУШКЕ.
				     Модели пушек приехали из тулбокса вместе со своими скриптами, и у
				     них своя надпись «Not loaded [F] Load» с промптом заряжания — в
				     витрине она висит поперёк модели и ничего не делает. В игре её
				     точно так же вырезает CannonControl (там прямо сказано: убить
				     старый скрипт заряжания, его промпт и остатки UI).
				     Частицы, лучи и свет возвращаем как было — это украшение модели. ]]
				local isChrome = d:IsA("SurfaceGui") or d:IsA("BillboardGui")
					or d:IsA("ProximityPrompt") or d:IsA("Highlight")
				d.Enabled = (visible and not isChrome) and s.val or false
			end
		end
	end
	if model:IsA("BasePart") then
		model.LocalTransparencyModifier = visible and 0 or 1
	end
end

--[[ ⚠️ ЧУЖОЙ UI МОЖЕТ ПРИЕХАТЬ ПОЗЖЕ НАС.
     Табличку «Not loaded» рисует серверный скрипт самой пушки, и появиться
     она может через секунду после того, как мы прошлись по модели. Поэтому
     подписываемся на витрину целиком и гасим такие таблички по факту
     появления. Подписка одна на всё дерево, ставится один раз. ]]
local chromeWatch
local function watchChrome()
	if chromeWatch or not arsenalRoot then return end
	chromeWatch = arsenalRoot.DescendantAdded:Connect(function(d)
		if d:IsA("SurfaceGui") or d:IsA("BillboardGui")
			or d:IsA("ProximityPrompt") or d:IsA("Highlight") then
			task.defer(function()
				if d.Parent then d.Enabled = false end
			end)
		end
	end)
end

-- Показать ровно одну пушку, остальные погасить. Всё локально.
--[[ Диагностика на первый показ: видно, какие модели пушек вообще нашлись в
     витрине и что выбрано. Без неё «ничего не показывается» неотличимо от
     «модели с таким именем нет». Печатается один раз за сеанс. ]]
local toldOnce = false
local dumpedOnce = false

-- пушка, стоящая сейчас на витрине: по ней бьёт эффект улучшения
local shownModel = nil
local frameSelectedWeapon

local function showOnly(id)
	if not arsenalRoot then return end
	watchChrome()
	if not toldOnce then
		toldOnce = true
		local found = {}
		for _, w in ipairs(Config.Weapons) do
			if weaponModel(w.id) then found[#found + 1] = w.id end
		end
		print(("[Арсенал] витрина «%s»: моделей найдено %d (%s), выбрана %s")
			:format(arsenalRoot.Name, #found, table.concat(found, ", "), tostring(id)))
	end
	--[[ ⚠️ СНАЧАЛА ГАСИМ ЧУЖИЕ, И ТОЛЬКО ПОТОМ ЗАЖИГАЕМ СВОЮ.
	     В один проход это ломалось на вложенности: если одна модель лежит ВНУТРИ
	     другой (а в витрине их складывают как удобно — группой, друг в друге),
	     то погашенная позже родительская модель гасила и уже показанную дочернюю.
	     Игрок жал «Пушка», она на кадр появлялась и тут же исчезала снова.
	     Два прохода снимают вопрос порядка целиком: что бы куда ни было вложено,
	     выбранная модель обрабатывается последней. ]]
	local mine = weaponModel(id)
	shownModel = mine   -- по ней играет эффект улучшения (см. pulseShownModel)

	-- 1) гасим всё, что не декорация и не выбранная пушка
	for _, child in ipairs(arsenalRoot:GetChildren()) do
		local keep = isDecor(child)
			or (mine ~= nil and (child == mine or mine:IsDescendantOf(child)))
		if not keep and (child:IsA("Model") or child:IsA("BasePart")) then
			setModelVisible(child, false)
		end
	end

	-- 2) и только потом зажигаем выбранную: если она вложена в погашенную
	--    группу, порядок решает всё
	if mine then
		setModelVisible(mine, true)

		--[[ ⚠️ САМОЛЕЧЕНИЕ: МОДЕЛЬ, У КОТОРОЙ ВИДИМЫХ ДЕТАЛЕЙ НЕ ОСТАЛОСЬ.
		     Показ возвращает ИСХОДНУЮ прозрачность из снимка — и это правильно
		     ровно до тех пор, пока снимок верен. Если он снят в неудачный момент
		     (деталь ещё не догрузилась, её уже кто-то погасил), в снимке лежит
		     единица, и «показ» ничего не показывает: подставка остаётся пустой, а
		     игрок не понимает, почему кнопка не работает.
		     Целиком невидимая модель — заведомо не замысел художника: такую никто
		     не ставил бы в витрину. Поэтому проявляем её принудительно и пишем в
		     лог, чтобы причина не потерялась. ]]
		local parts, visible = 0, 0
		for _, d in ipairs(mine:GetDescendants()) do
			if d:IsA("BasePart") then
				parts += 1
				if d.Transparency < 0.99 then visible += 1 end
			end
		end
		if parts > 0 and visible == 0 then
			for _, d in ipairs(mine:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Transparency = 0
					d.LocalTransparencyModifier = 0
					local snap = visSnapshot[d]
					if snap then snap.tr = 0 end
				end
			end
			warn(("[Арсенал] у модели «%s» в снимке все %d деталей были невидимыми —"
				.. " проявил принудительно. Проверь, та ли это модель и не осталась ли"
				.. " её прозрачность единицей в самом плейсе."):format(id, parts))
		end
	end

	--[[ ВРЕМЕННАЯ ДИАГНОСТИКА (убрать, когда витрина заработает).
	     Печатает состав витрины один раз: что внутри Arsenal_Circle, сколько у
	     каждого потомка деталей и сколько из них ВИДИМЫХ (Transparency < 1) в
	     исходном виде. По этой картинке видно, в какой именно модели лежит
	     настоящая геометрия пушки — переключать надо её, а не одноимённую
	     пустышку из четырёх невидимых деталей. ]]
	if not dumpedOnce then
		dumpedOnce = true
		print("[Арсенал] состав витрины «" .. arsenalRoot.Name .. "»:")
		for _, child in ipairs(arsenalRoot:GetChildren()) do
			local parts, visible, names = 0, 0, {}
			local function scan(inst)
				if inst:IsA("BasePart") then
					parts += 1
					local snap = visSnapshot[inst]
					local tr = snap and snap.tr or inst.Transparency
					if tr < 0.99 then visible += 1 end
					if #names < 4 then names[#names + 1] = inst.Name end
				end
				for _, d in ipairs(inst:GetChildren()) do scan(d) end
			end
			scan(child)
			print(("    %s [%s]: деталей %d, из них видимых %d (%s)")
				:format(child.Name, child.ClassName, parts, visible, table.concat(names, ", ")))
		end
	end
	if _G.LobbyCameraOwner == "Weapons" then frameSelectedWeapon(0.2) end
end

--[[ ⚠️ ВЫБОР ДЕЙСТВУЕТ И ПОСЛЕ ЗАКРЫТИЯ МЕНЮ.
     Сначала витрина возвращалась в исходный вид на закрытии — и игрок, выбрав
     пушку, тут же видел на подставке все семь разом. Витрина показывает ИМЕННО
     твою пушку всё время, пока ты в лобби; для соседа там стоит его. ]]
-- ⚠️ selectedId объявлена ниже по файлу, поэтому берём её через _G-независимую
-- ссылку: функция вызывается уже после загрузки всего скрипта.
local selectedIdRef
--[[ Витрина-помост (атрибут ShowAll): у каждой пушки своя тумба, поэтому пока
     меню закрыто, видны все. Меню открыли — остаётся одна выбранная, чтобы
     соседние не лезли в кадр. ]]
local function applySelectionToWorld()
	if not arsenalRoot or not selectedIdRef then return end
	if arsenalRoot:GetAttribute("ShowAll") and _G.LobbyCameraOwner ~= "Weapons" then
		for _, w in ipairs(Config.Weapons) do setModelVisible(weaponModel(w.id), true) end
		return
	end
	showOnly(selectedIdRef())
end

---------------------------------------------------------------- камера и персонаж

--[[ ⚠️ ЭТОТ БЛОК ПОВТОРЯЕТ МЕНЮ КЛАССОВ ОДИН В ОДИН, И ЭТО НАМЕРЕННО.
     Там уже прожжён баг «камера залипла в Scriptable»: Cancel() у твина не
     вызывает Completed, поэтому возврат управления нельзя вешать на его конец.
     Отсюда camTaken, restoreToken и безусловный bindCameraToChar по таймеру. ]]
local savedCF, camTween
local camTaken = false
local restoreToken = 0

local function moveCameraToDisplay()
	if not cameraPart then return end
	camera = workspace.CurrentCamera
	-- точка возврата общая с классами: пришли оттуда — вернёмся туда же, к персонажу
	if camera.CameraType ~= Enum.CameraType.Scriptable then _G.LobbyCameraHome = camera.CFrame end
	savedCF = _G.LobbyCameraHome
	restoreToken += 1
	camera.CameraType = Enum.CameraType.Scriptable
	camTaken = true
	-- ⚠️ ОТМЕЧАЕМСЯ ХОЗЯИНОМ КАМЕРЫ (см. пояснение у restoreCamera ниже).
	_G.LobbyCameraOwner = "Weapons"
	frameSelectedWeapon(0.7)
end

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
local function restoreCamera()
	if not camTaken then return end
	camTaken = false
	if _G.LobbyCameraOwner ~= "Weapons" then
		-- камеру уже увело другое меню — не трогаем её вовсе
		camTaken = false
		return
	end
	_G.LobbyCameraOwner = nil
	camera = workspace.CurrentCamera
	if camTween then camTween:Cancel() end
	restoreToken += 1
	local myToken = restoreToken
	if savedCF then
		camTween = TweenService:Create(camera,
			TweenInfo.new(0.4, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
			{ CFrame = savedCF })
		camTween:Play()
	end
	task.delay(0.42, function()
		if myToken ~= restoreToken then return end
		-- за эти полсекунды камеру мог забрать сосед — тогда возврат не наш
		if _G.LobbyCameraOwner ~= nil then return end
		bindCameraToChar()
	end)
end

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
	if savedAuto ~= nil then hum.AutoRotate = savedAuto end
end

---------------------------------------------------------------- данные

--[[ ⚠️ РУЧНАЯ ПУШКА В АРСЕНАЛЕ НЕ ПОКАЗЫВАЕТСЯ.
     Это личное оружие в руках, а витрина — про то, что ставится на плот. В
     каталоге она остаётся (прокачка у неё своя и работает в игре), но списка
     этого меню не касается. Понадобится вернуть — убери id из таблицы.
     ⚠️ Скрывать её надо ВЕЗДЕ, где меню перебирает каталог: и в списке, и при
     выборе по умолчанию, и в проходе по витрине — иначе «первая доступная»
     окажется именно ею, и подставка будет пустой. ]]
local HIDDEN_IN_ARSENAL = { Pirate_Gun = true }

local function inArsenal(id)
	return not HIDDEN_IN_ARSENAL[id]
end

local function isOwned(id)
	if not Config.UnlockById[id] then return true end   -- продаются только Unlocks
	return (player:GetAttribute(Config.UNLOCK_ATTR_PREFIX .. id) or 0) >= 1
end

local function starsOf(w)
	local bought = player:GetAttribute(Config.ATTR_PREFIX .. w.id) or 0
	return (w.baseStars or 0) + bought * Config.STARS_PER_UPGRADE
end

local function levelsOf(w)
	return math.floor(player:GetAttribute(Config.ATTR_PREFIX .. w.id) or 0)
end

local function balance()
	return math.floor(player:GetAttribute(Config.BALANCE_ATTR) or 0)
end

local function selectedId()
	local id = player:GetAttribute(Config.WEAPON_SELECTED_ATTR)
	if type(id) == "string" and Config.ById[id] and inArsenal(id) and isOwned(id) then return id end
	for _, w in ipairs(Config.Weapons) do
		if inArsenal(w.id) and isOwned(w.id) then return w.id end
	end
	return Config.Weapons[1] and Config.Weapons[1].id or ""
end
selectedIdRef = selectedId

---------------------------------------------------------------- экран

--[[ Чем пушка хороша — теми же числами, по которым она стреляет в океане.
     row: { что, база, единица, прибавка за уровень, потолок }. Без прибавки число
     не растёт, и стрелки «станет» у строки нет.
     buy: две причины купить, пока пушка закрыта. ]]
local DMG = Config.DMG_PER_STAR
local ABOUT = {
	Cannon = { color = "ff6a5a", rows = { { "Урон ядром", 100, "", DMG }, { "Снаряд", "ядро" } } },
	Deffender = { color = "35d6e8", rows = { { "Точность", 80, " %", 0.0375, 100 }, { "Радиус защиты", 120, "", 0.1 }, { "Заряды", 3 } } },
	MagmaCannon = { color = "ff8a3a", rows = { { "Урон", 100, "", DMG }, { "Огонь в секунду", 12, "", DMG }, { "Горит", 5, " с" } },
		buy = { { "100", "урона и пожар на борту" }, { "5 с", "горит всё, куда попал" } } },
	Big_Magma_Cannon = { color = "ff5a2b", rows = { { "Урон", 200, "", DMG }, { "Огонь в секунду", 24, "", DMG }, { "Горит", 5, " с" } } },
	Pulemet_lvl_1 = { color = "2fd3b4", rows = { { "Урон пули", 15, "", DMG }, { "Урон в секунду", 62.5, "", DMG }, { "Пуль в минуту", 250 } } },
	Pulemet_lvl_2 = { color = "ffb13d", rows = { { "Урон пули", 35, "", DMG }, { "Урон в секунду", 291.7, "", DMG }, { "Пуль в минуту", 500 } },
		buy = { { "500", "пуль в минуту" }, { "Вдвое", "больнее первого" } } },
}

local RARITY = { gray = "common", green = "uncommon", blue = "rare", epic = "epic" }
local list = {}
for _, w in ipairs(Config.Weapons) do
	if inArsenal(w.id) and ABOUT[w.id] then
		table.insert(list, { id = w.id, color = ABOUT[w.id].color, rarity = RARITY[w.rarity], weapon = w })
	end
end
local selected = ""
local isOpen = false
local openMenu, closeMenu, pick, refreshAll, act

local ui = Screen.create({
	name = "WeaponUpgradeGui", key = "Weapons", closeIcon = Config.CLOSE_ICON,
	rows = { { 66, 38 }, { 114, 44 }, { 160, 44 }, { 206, 44 } }, actionY = 266, cards = list,
	onPick = function(i) pick(list[i].id) end,
	onAction = function() act() end,
	onClose = function() closeMenu() end,
	refresh = function() refreshAll() end,
	onLayout = function() if _G.LobbyCameraOwner == "Weapons" then frameSelectedWeapon(0.12) end end,
})

local STAR_FULL = "rbxassetid://128165533748650"
local STAR_HALF = "rbxassetid://104758515646132"
local GAIN = Color3.fromHex("7dff8a")
local stars = {}
for i = 1, Config.MAX_DISPLAY_STARS do
	stars[i] = Screen.new("ImageLabel", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset((i - 1) * 42, 0), Size = UDim2.fromOffset(38, 38),
		ScaleType = Enum.ScaleType.Fit, Image = STAR_FULL, ZIndex = 4,
	}, ui.rows[1])
end
local lines = {}
for i = 1, 3 do
	local f = ui.rows[i + 1]
	local W = Screen.WIDTH
	local track = Screen.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.82, BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 7), ZIndex = 3,
	}, f)
	Screen.round(track, 4)
	local gain = Screen.new("Frame", { BackgroundColor3 = GAIN, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 4 }, track)
	Screen.round(gain, 4)
	local fill = Screen.new("Frame", { BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 5 }, track)
	Screen.round(fill, 4)
	lines[i] = {
		frame = f, track = track, gain = gain, fill = fill,
		what = Screen.text(f, 23, UDim2.fromOffset(0, 2), UDim2.fromOffset(W - 270, 30), Screen.LEFT),
		now = Screen.text(f, 30, UDim2.fromOffset(W - 260, 0), UDim2.fromOffset(120, 32), Screen.RIGHT),
		arrow = Screen.text(f, 22, UDim2.fromOffset(W - 136, 2), UDim2.fromOffset(32, 30), nil, GAIN),
		next = Screen.text(f, 30, UDim2.fromOffset(W - 100, 0), UDim2.fromOffset(100, 32), Screen.RIGHT, GAIN),
		-- тот же ряд для «почему купить»
		value = Screen.text(f, 36, UDim2.fromOffset(0, 0), UDim2.fromOffset(150, 42), Screen.RIGHT),
		why = Screen.text(f, 23, UDim2.fromOffset(168, 3), UDim2.fromOffset(W - 168, 36), Screen.LEFT),
	}
	lines[i].arrow.Text = ">"
end

local function valueAt(row, level)
	if type(row[2]) == "string" then return row[2] end
	local v = row[2] * (1 + (row[4] or 0) * level)
	return row[5] and math.min(row[5], v) or v
end
local function show(v, unit)
	if type(v) == "string" then return v end
	local r = math.floor(v * 10 + 0.5) / 10
	local s = r >= 1000 and Screen.price(r) or (r % 1 == 0 and tostring(math.floor(r)) or (("%.1f"):format(r):gsub("%.", ",")))
	return s .. (unit or "")
end

-- в карточке стоит сама пушка с круга, отдельные картинки не нужны
local pictured = {}
local function pictureCards()
	if not arsenalRoot then return end
	for i, item in ipairs(list) do
		local source = not pictured[i] and weaponModel(item.id)
		if source then
			pictured[i] = true
			local view = Screen.new("ViewportFrame", {
				BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4,
				Ambient = Color3.fromRGB(190, 190, 200), LightColor = Color3.fromRGB(255, 244, 225), LightDirection = Vector3.new(-1, -1.2, -0.6),
			}, ui.cards[i].clip)
			local copy = source:Clone()
			-- порядок потомков у копии тот же, что у оригинала: по нему берём родную прозрачность
			local originals = source:GetDescendants()
			for n, d in ipairs(copy:GetDescendants()) do
				if d:IsA("BasePart") then
					d.LocalTransparencyModifier = 0
					local snap = visSnapshot[originals[n]]
					if snap and snap.tr then d.Transparency = snap.tr end
				elseif d:IsA("LuaSourceContainer") or d:IsA("LayerCollector") or d:IsA("ProximityPrompt") then
					d:Destroy()
				end
			end
			copy.Parent = view
			local cf, size = copy:GetBoundingBox()
			local cam = Screen.new("Camera", { FieldOfView = 30 }, view)
			local main = copy:FindFirstChild("Main", true) or copy:FindFirstChildWhichIsA("BasePart", true)
			local yaw = select(2, main.CFrame:ToOrientation())
			local from = CFrame.Angles(0, yaw, 0) * Vector3.new(-1, 0.55, -1).Unit
			cam.CFrame = CFrame.lookAt(cf.Position + from * size.Magnitude * 1.75, cf.Position)
			view.CurrentCamera = cam
		end
	end
end

function refreshAll()
	if selected == "" or not Config.ById[selected] then selected = selectedId() end
	local w, about = Config.ById[selected], ABOUT[selected]
	if not w or not about then return end
	local owned, level, color = isOwned(w.id), levelsOf(w), Color3.fromHex(about.color)
	local top = Config.maxLevelsFor(w)
	for i, item in ipairs(list) do
		if isOwned(item.id) then ui.badge(i, nil) else ui.badge(i, "+", Screen.GREEN) end
	end
	ui.title.Text = w.name
	local lit = owned and starsOf(w) or 0
	for i, star in ipairs(stars) do
		star.Visible = owned
		star.Image = (lit < i and lit >= i - 0.5) and STAR_HALF or STAR_FULL
		star.ImageColor3 = lit >= i - 0.5 and Color3.new(1, 1, 1) or Color3.fromHex("55697d")
	end
	for i, l in ipairs(lines) do
		local row, buy = owned and about.rows[i], not owned and about.buy and about.buy[i]
		l.frame.Visible = (row or buy) ~= nil and (row or buy) ~= false
		l.track.Visible = row and row[4] ~= nil or false
		l.what.Text, l.now.Text, l.next.Text, l.arrow.Visible, l.value.Text, l.why.Text = "", "", "", false, "", ""
		if row then
			local now, nxt = valueAt(row, level), valueAt(row, level + 1)
			local grows = row[4] ~= nil and level < top and nxt > now
			l.what.Text, l.now.Text = row[1], show(now, row[3])
			-- без «станет» число встаёт к правому краю
			l.now.Position = UDim2.fromOffset(Screen.WIDTH - (grows and 260 or 120), 0)
			l.arrow.Visible = grows
			l.next.Text = grows and show(nxt, row[3]) or ""
			if row[4] then
				local full = valueAt(row, top)
				l.fill.BackgroundColor3 = color
				l.fill.Size = UDim2.fromScale(math.clamp(now / full, 0, 1), 1)
				l.gain.Size = UDim2.fromScale(grows and math.clamp(nxt / full, 0, 1) or 0, 1)
			end
		elseif buy then
			l.value.Text, l.why.Text, l.value.TextColor3 = buy[1], buy[2], color
		end
	end
	if not owned then
		ui.setAction(Screen.GREEN, "КУПИТЬ", Config.UnlockById[w.id].price)
	elseif level < top then
		ui.setAction(Screen.GREEN, "УЛУЧШИТЬ", Config.priceFor(w, starsOf(w)))
	else
		ui.setAction(Screen.STEEL, "МАКСИМУМ")
	end
end

local busyClient = false
local function invoke(action, id)
	if busyClient then return end
	busyClient = true
	local ok, res = pcall(function() return upgradeRemote:InvokeServer(action, id) end)
	busyClient = false
	if not ok or type(res) ~= "table" then return { ok = false, err = "Сервер не ответил" } end
	return res
end

--[[ ⚠️ ЗВУК ТОТ ЖЕ, ЧТО У ЕЖЕДНЕВНЫХ НАГРАД И СТАРОЙ ПРОКАЧКИ.
     Вариант выбирается атрибутом UpgradeSoundVariant: его переключает
     админ-панель («Level Up» против старого «дзыня»), и меню обязано его
     уважать — иначе тумблер в панели ни на что не влияет. ]]
local levelUpSound = Screen.new("Sound", {
	Name = "UpgradeLevelUp", SoundId = "rbxassetid://6079105785", Volume = 0.6,
}, game:GetService("SoundService"))
local chimeLow = Screen.new("Sound", {
	SoundId = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.25, PlaybackSpeed = 0.7,
}, game:GetService("SoundService"))
local chimeHigh = Screen.new("Sound", {
	SoundId = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.3, PlaybackSpeed = 0.95,
}, game:GetService("SoundService"))

local function playUpgradeSound()
	if player:GetAttribute("UpgradeSoundVariant") == "chime" then
		chimeLow:Play()
		task.delay(0.11, function() chimeHigh:Play() end)
	else
		levelUpSound:Play()
	end
end


--[[ ⚠️ МОДЕЛЬ ПУЛЬСИРУЕТ ЧЕРЕЗ ScaleTo, А ScaleTo — НЕ СВОЙСТВО.
     Твинить его напрямую нельзя, поэтому твиним число в NumberValue и на каждое
     изменение зовём ScaleTo. Базовый масштаб берём в момент удара и в него же
     возвращаемся: иначе повторные улучшения копили бы погрешность и пушка
     потихоньку раздувалась.
     Масштаб — локальная правка чужой (серверной) модели, как и всё остальное на
     этой витрине: у себя видно, серверу не уходит. ]]
local PULSE_PEAK = 1.10   -- +10%, как просили
local PULSE_UP   = 0.10   -- сек: рывок вверх
local PULSE_DOWN = 0.22   -- сек: возврат

local pulsing = false
local function pulseShownModel()
	local model = shownModel
	if pulsing or not model or not model.Parent or not model:IsA("Model") then return end

	local ok, base = pcall(function() return model:GetScale() end)
	if not ok or type(base) ~= "number" or base <= 0 then return end

	pulsing = true
	local nv = Instance.new("NumberValue")
	nv.Value = base
	nv.Changed:Connect(function(v)
		if model.Parent then pcall(function() model:ScaleTo(v) end) end
	end)

	TweenService:Create(nv, TweenInfo.new(PULSE_UP, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Value = base * PULSE_PEAK }):Play()
	task.delay(PULSE_UP + 0.01, function()
		TweenService:Create(nv, TweenInfo.new(PULSE_DOWN, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Value = base }):Play()
	end)
	task.delay(PULSE_UP + PULSE_DOWN + 0.15, function()
		-- добиваем ровно в базу: Back по дороге проскакивает мимо
		if model.Parent then pcall(function() model:ScaleTo(base) end) end
		nv:Destroy()
		pulsing = false
	end)
end


--[[ ⚠️ НЕКУПЛЕННУЮ ПУШКУ МОЖНО РАССМАТРИВАТЬ: она встаёт на круг, видны её сила
     и цена. На сервер выбор уходит только для купленных. ]]
function pick(id)
	selected = id
	for i, item in ipairs(list) do if item.id == id then ui.select(i) end end
	ui.dragX = 0
	showOnly(id)
	refreshAll()
	ui.slideIn()
	pulseShownModel()
	if isOwned(id) then task.spawn(invoke, "select", id) end
end

function act()
	local w = Config.ById[selected]
	if not w then return end
	local action = not isOwned(w.id) and "unlock" or levelsOf(w) < Config.maxLevelsFor(w) and "upgrade" or nil
	if not action then return ui.shake() end
	-- радуемся только после ответа сервера: покупку он мог и отклонить
	local res = invoke(action, w.id)
	if not res then return end
	if not res.ok then return ui.fail(tostring(res.err or "ОШИБКА")) end
	refreshAll()
	ui.celebrate()
	playUpgradeSound()
	pulseShownModel()
end

---------------------------------------------------------------- открытие и закрытие

-- Кадр строим по точке на носу, а не по пушке: у всех пушек он один, поэтому при выборе
-- камера не прыгает, а пушка всегда стоит на своём месте слева.
frameSelectedWeapon = function(duration)
	if not cameraRest or not deckAt then return end
	local viewport, center = Layout.projection(ui.previewPoint)
	local perUnit = 2 * math.tan(math.rad(camera.FieldOfView / 2)) / viewport.Y   -- студов на пиксель в метре от камеры
	-- пушка во всю свою половину
	local distance = deckWidth * 1.3 / (math.min(ui.previewSize.X * 1.2, ui.previewSize.Y * 1.5) * perUnit)
	local px = perUnit * distance
	local turn = cameraRest.Rotation
	local focus = deckAt + Vector3.new(0, deckWidth * 0.3, 0)
	local target = CFrame.new(focus) * turn
		* CFrame.new((viewport.X / 2 - center.X) * px, (center.Y - viewport.Y / 2) * px, distance)
	if camTween then camTween:Cancel() end
	camTween = TweenService:Create(camera, TweenInfo.new(duration, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { CFrame = target })
	camTween:Play()
end

--[[ Торговец у лавки арсенала реагирует на меню: машет, слушает, прощается.
     ⚠️ ЛОКАЛЬНО, БЕЗ СЕРВЕРА: у каждого игрока свой торговец, и на твоё меню
     должен реагировать только твой. Покупку сервер подтверждает сам
     (WeaponUpgradeService) и шлёт её только покупателю. Набора может не быть
     (старый плейс) — тогда молча ничего. ]]
local function tellMerchant(action)
	local kit = ReplicatedStorage:FindFirstChild("MerchantKit")
	local signal = kit and kit:FindFirstChild("MenuSignal")
	if signal then signal:Fire(action) end
end

function openMenu()
	if isOpen then return end
	isOpen = true
	tellMerchant("Open")
	resolveWorldRefs()
	pictureCards()
	ui.setVisible(true)
	freezePlayer()
	moveCameraToDisplay()
	pick(selectedId())
end

function closeMenu()
	if not isOpen then return end
	isOpen = false
	tellMerchant("Close")
	ui.setVisible(false)
	restoreCamera()
	selected = selectedId()
	applySelectionToWorld()
	unfreezePlayer()
end

-- реактивность без опроса: сервер меняет атрибуты — меню перерисовывается само
player.AttributeChanged:Connect(function(n)
	if n == Config.WEAPON_SELECTED_ATTR and not isOpen then
		selected = selectedId()
		applySelectionToWorld()
	elseif isOpen and (string.sub(n, 1, #Config.ATTR_PREFIX) == Config.ATTR_PREFIX
		or string.sub(n, 1, #Config.UNLOCK_ATTR_PREFIX) == Config.UNLOCK_ATTR_PREFIX) then
		refreshAll()
	end
end)

--[[ ⚠️ ВИТРИНУ НАСТРАИВАЕМ И БЕЗ ОТКРЫТИЯ МЕНЮ.
     Игрок заходит в лобби — на подставке уже стоит его пушка, а не все сразу.
     Модели приезжают не мгновенно, поэтому пробуем несколько раз: первые
     секунды Arsenal_Circle может ещё не догрузиться. ]]
task.spawn(function()
	for _ = 1, 20 do
		resolveWorldRefs()
		if arsenalRoot then
			applySelectionToWorld()
			return
		end
		task.wait(1)
	end
end)

ui.relayout()

--[[ ⚠️ ВХОД РОВНО ОДИН, И ИМЯ ЕГО МЕНЯТЬ НЕЛЬЗЯ: у кнопки «АРСЕНАЛ» ключ "Weapons". ]]
_G.OpenLobbyMenu_Weapons = openMenu
_G.CloseLobbyMenu_Weapons = closeMenu

---------------------------------------------------------------- качка витрины

--[[ ⚠️ КРУГ КАЧАЕТСЯ ЛОКАЛЬНО, У КАЖДОГО СВОЙ.
     Сервер эту модель не двигает вообще, поэтому качку рисует клиент: один
     PivotTo в кадр вместо шестидесяти CFrame по сети в секунду. Рассинхрона
     нет — круг стоит там же, где стоял, качается только картинка. Пушки едут
     вместе с ним сами: они лежат внутри модели, а PivotTo двигает всё дерево.

     ⚠️ ПЕРИОДЫ РАЗНЫЕ И НЕКРАТНЫЕ. Возьми одинаковые — движение сложится в
     заметный цикл, и вместо воды получится метроном. Три несовпадающих волны
     (высота, крен, кивок) плюс медленный разворот дают то самое «стоит и
     подрагивает», которое не читается как анимация.

     ⚠️ БАЗУ ЗАПОМИНАЕМ ОДИН РАЗ. Складывать смещение с текущим положением
     нельзя: ошибка копится каждый кадр, и за минуту круг уползает от берега. ]]
local BOB_HEIGHT = 0.22   -- студов вверх-вниз
local BOB_TIME   = 3.1    -- секунд на полный подъём-спуск
local ROLL_DEG   = 1.6    -- крен на борт
local ROLL_TIME  = 4.3
local PITCH_DEG  = 1.1    -- кивок носом
local PITCH_TIME = 5.7
local YAW_DEG    = 1.4    -- медленный разворот по течению
local YAW_TIME   = 9.0

--[[ ⚠️ КАЧКА ПЕРЕПИСЫВАЕТ CFrame ВСЕХ ДЕТАЛЕЙ КАЖДЫЙ КАДР.
     Поэтому прозрачность скрытых пушек держится не только на
     LocalTransparencyModifier: движок сбрасывает его при перезаписи CFrame, и
     погашенная пушка проявлялась бы обратно, стоило кругу качнуться. Прямую
     Transparency качка не трогает (см. setModelVisible). ]]
task.spawn(function()
	-- ждём витрину: модели лобби доезжают не мгновенно
	local root
	for _ = 1, 30 do
		root = workspace:FindFirstChild(ARSENAL_MODEL) or findFirstNamed(ARSENAL_MODEL)
		if root then break end
		task.wait(1)
	end
	if not root then return end
	if root:GetAttribute("Still") then return end   -- помост стоит на сваях, не качается

	local okPivot, base = pcall(function() return root:GetPivot() end)
	if not okPivot or not base then return end

	--[[ ⚠️ КАЧАЕМ ТОЛЬКО ЗАЯКОРЕННОЕ.
	     Неприкреплённую деталь PivotTo телепортирует, а физика тут же тянет её
	     обратно — модель начинает трястись и разъезжаться. Если внутри витрины
	     найдётся живая физика, лучше не качать вовсе и сказать об этом в лог,
	     чем ломать сцену. ]]
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and not d.Anchored then
			warn("[Арсенал] в витрине есть незаякоренная деталь «" .. d.Name
				.. "» — качку не включаю, иначе её растащит физикой")
			return
		end
	end

	--[[ Катер — четыре сотни деталей: двигаем их одним вызовом BulkMoveTo.
	     Пушки идут следом через PivotTo — их в это время может растягивать
	     pulseShownModel. Пока меню открыто, пушку можно покрутить на тумбе. ]]
	local deck, boat = findDeck(), root:FindFirstChild("Boat")
	if not deck or not boat then return end
	local spot = deck.Position
	local middle = boat:GetBoundingBox().Position
	local parts, rest, guns = {}, {}, {}
	for _, d in ipairs(boat:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 then
			table.insert(parts, d)
			table.insert(rest, d.CFrame)
		end
	end
	for _, w in ipairs(Config.Weapons) do
		local gun = root:FindFirstChild(w.id)
		if gun then table.insert(guns, { model = gun, rest = gun:GetPivot() }) end
	end
	local moved = table.create(#parts)
	local spin = 0
	local t0 = os.clock()
	RunService.RenderStepped:Connect(function()
		if not root.Parent then return end
		local t = os.clock() - t0
		local bob   = math.sin(t * (2 * math.pi / BOB_TIME)) * BOB_HEIGHT
		local roll  = math.sin(t * (2 * math.pi / ROLL_TIME)) * math.rad(ROLL_DEG)
		local pitch = math.sin(t * (2 * math.pi / PITCH_TIME)) * math.rad(PITCH_DEG)
		local yaw   = math.sin(t * (2 * math.pi / YAW_TIME)) * math.rad(YAW_DEG)
		if ui.dragging() then spin = ui.dragX * 0.012
		else
			spin *= 0.94
			ui.dragX = spin / 0.012
		end
		local sway = CFrame.new(middle + Vector3.new(0, bob, 0)) * CFrame.Angles(pitch, yaw, roll) * CFrame.new(-middle)
		for i, cf in ipairs(rest) do moved[i] = sway * cf end
		workspace:BulkMoveTo(parts, moved, Enum.BulkMoveMode.FireCFrameChanged)
		local turn = sway * CFrame.new(spot) * CFrame.Angles(0, spin, 0) * CFrame.new(-spot)
		for _, g in ipairs(guns) do g.model:PivotTo(turn * g.rest) end
	end)
end)
