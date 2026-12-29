--------------------------------------------------------------------
-- WeaponUpgradeUI.client.lua — АРСЕНАЛ (витрина пушек)
--
-- Меню собрано по хендоффу «Roblox Camera Shop.dc.html»: слева список
-- карточек (иконка, имя, звёзды, редкость, цена или «Куплено»), справа —
-- уровень и полосы характеристик, снизу — «Купить» / «Улучшить» /
-- «Макс. уровень» и «Закрыть».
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
local Theme = require(ReplicatedStorage:WaitForChild("LobbyMenuTheme"))
local Framing = require(ReplicatedStorage:WaitForChild("WeaponShowcaseFraming"))
local Config        = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local upgradeRemote = ReplicatedStorage:WaitForChild("WeaponUpgradeAction")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera
local C = {
	white = Theme.white, black = Color3.fromHex("081728"), gold = Theme.gold,
	starOff = Color3.fromHex("496074"), barBg = Color3.fromHex("203547"),
	dmgFill = Theme.success, rofFill = Theme.gold, nameMuted = Theme.secondary,
	itemBg = Theme.card, itemSel = Theme.selected, blueLabel = Theme.title,
	footerBg = Theme.panelBottom, greenOwned = Theme.success,
}
local FONT_DISPLAY = Theme.numberFont
local FONT_BOLD = Theme.bodyFont
local STAR_FULL = "rbxassetid://128165533748650"
local STAR_HALF = "rbxassetid://104758515646132"
local COIN_IMG  = "rbxassetid://91804834134790"

---------------------------------------------------------------- мелкие помощники

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end

--[[ ⚠️ РЕЖИМ ОБВОДКИ ВЫБИРАЕТСЯ ПО КЛАССУ. ОБЕ КРАЙНОСТИ УЖЕ ПРОБОВАЛИ.
     Border у TextLabel обводит ПРЯМОУГОЛЬНИК метки, а не буквы — каждая
     надпись оказывалась в рамке, и меню выглядело сеткой из коробочек.
     Contextual у КНОПКИ с пустым текстом обводить нечего — и кнопка осталась
     вовсе без чёрной рамки, из-за чего не совпадала с такой же в меню классов.
     Поэтому: тексту — Contextual (обводка по буквам), всему остальному —
     Border (рамка по краю). Ровно так же устроен помощник в ClassMenuUI. ]]
local function stroke(inst, thickness, color)
	return new("UIStroke", {
		Thickness = thickness, Color = color,
		ApplyStrokeMode = inst:IsA("TextLabel") and Enum.ApplyStrokeMode.Contextual
			or Enum.ApplyStrokeMode.Border,
	}, inst)
end

--[[ ⚠️ ПЕРЕНЕСЕНО ИЗ ClassMenuUI КАК ЕСТЬ (там это displayText).
     Текст с чёрной обводкой и жёсткой тенью: в Roblox нет text-shadow,
     поэтому тень — отдельная копия метки на N пикселей ниже, под основной.
     Копия, а не своя реализация: большая кнопка арсенала должна выглядеть
     ровно как кнопка классов, а любые «почти такие же» отличия видно сразу. ]]
local function displayText(parent, cfg)
	local main = new("TextLabel", {
		BackgroundTransparency = 1, FontFace = cfg.font, Text = cfg.text,
		TextSize = cfg.textSize, TextColor3 = cfg.color,
		Size = cfg.size, Position = cfg.pos,
		AnchorPoint = cfg.anchor or Vector2.new(0, 0),
		TextXAlignment = cfg.xAlign or Enum.TextXAlignment.Center,
		TextYAlignment = cfg.yAlign or Enum.TextYAlignment.Center,
		TextWrapped = cfg.wrapped or false, ZIndex = cfg.zIndex or 4,
	})
	if cfg.scaled then
		main.TextScaled = true
		new("UITextSizeConstraint", { MaxTextSize = cfg.textSize }, main)
	end
	if cfg.shadowY and cfg.shadowY > 0 then
		local sh = main:Clone()
		sh.Name = "Shadow"
		sh.TextColor3 = C.black
		sh.Position = cfg.pos + UDim2.fromOffset(0, cfg.shadowY)
		sh.ZIndex = main.ZIndex - 1
		if cfg.strokeT then stroke(sh, cfg.strokeT, C.black) end
		sh.Parent = parent
	end
	if cfg.strokeT then stroke(main, cfg.strokeT, C.black) end
	main.Parent = parent
	return main
end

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

local function resolveWorldRefs()
	arsenalRoot = findShowcase()
	cameraPart = asPart(workspace:FindFirstChild(CAMERA_PART) or findFirstNamed(CAMERA_PART))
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

---------------------------------------------------------------- каркас

local gui = new("ScreenGui", {
		--[[ ⚠️ ИМЯ МЕНЯТЬ НЕЛЬЗЯ: ПО НЕМУ ЛОББИ ПРЯЧЕТ СВОЮ ПАНЕЛЬ.
	     LobbyMainUI держит список MENU_GUIS и, увидев в нём видимый Root, убирает
	     нижний ряд кнопок и «ИГРАТЬ». Переименовали ScreenGui — и меню стало
	     открываться поверх них, наезжая на кнопки. ]]
	Name = "WeaponUpgradeGui", ResetOnSpawn = false, ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets, SafeAreaCompatibility = Enum.SafeAreaCompatibility.None,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 110,
}, playerGui)

-- Root видим только когда меню открыто; центр экрана кликов не ловит — там 3D
local root = new("Frame", {
	Name = "Root", BackgroundTransparency = 1, Active = false,
	Size = UDim2.fromScale(1, 1), Visible = false,
}, gui)

local chrome = new("Frame", {
	Name = "Chrome", BackgroundTransparency = 1, Active = false,
	Size = UDim2.fromScale(1, 1), Visible = false,
}, gui)
local CROSS_BASE = 62
local CROSS_SIZE = CROSS_BASE
local LEFT_W, PANEL_H, L_HEAD_H, ROW_H, ROW_GAP, FOOT_H = 354, 438, 58, 78, 10, 44
local RIGHT_W = 304

local panelHolder = new("Frame", {
	Name = "PanelHolder", BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(LEFT_W, PANEL_H),
}, chrome)
local panelScale = new("UIScale", {}, panelHolder)
local panel = new("Frame", {
	Name = "Panel", Size = UDim2.fromScale(1, 1), BorderSizePixel = 0,
}, panelHolder)
Theme.panel(panel)
Theme.heading(panel, "ОРУЖИЕ", 32, UDim2.fromOffset(8, 0), UDim2.fromOffset(LEFT_W - 16, L_HEAD_H))

local listScroll = new("ScrollingFrame", {
	Name = "Rows", BackgroundTransparency = 1, BorderSizePixel = 0,
	Position = UDim2.fromOffset(10, L_HEAD_H + 2),
	Size = UDim2.new(1, -20, 1, -(L_HEAD_H + FOOT_H + 10)),
	CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollBarThickness = 6, ScrollBarImageColor3 = C.blueLabel, ZIndex = 3,
}, panel)
new("UIListLayout", {
	FillDirection = Enum.FillDirection.Vertical, SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, ROW_GAP),
}, listScroll)
new("UIPadding", { PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3),
	PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 7) }, listScroll)

-- подвал с балансом — как в классах: он же подсказывает, хватает ли на покупку
local footer = new("Frame", {
	Name = "Footer", AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 0, 1, 0), Size = UDim2.fromOffset(LEFT_W, FOOT_H),
	BackgroundColor3 = C.footerBg, BorderSizePixel = 0, ZIndex = 3,
}, panel)
new("TextLabel", {
	BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 0),
	Size = UDim2.fromOffset(120, FOOT_H), FontFace = FONT_BOLD, TextSize = 16,
	TextColor3 = C.blueLabel, TextXAlignment = Enum.TextXAlignment.Left,
	Text = "БАЛАНС:", ZIndex = 4,
}, footer)
new("ImageLabel", {
	Name = "Coin", BackgroundTransparency = 1, Image = COIN_IMG,
	ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -130, 0.5, 0), Size = UDim2.fromOffset(24, 24), ZIndex = 4,
}, footer)
local balanceLbl = new("TextLabel", {
	Name = "Balance", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -16, 0, 0), Size = UDim2.fromOffset(120, FOOT_H),
	FontFace = FONT_DISPLAY, TextSize = 20, TextColor3 = C.gold,
	TextXAlignment = Enum.TextXAlignment.Right, Text = "0", ZIndex = 4,
}, footer)
stroke(balanceLbl, 2, C.black)

---------------------------------------------------------------- правая колонка

local details = new("Frame", {
	Name = "WeaponStats", AnchorPoint = Vector2.new(1, 0.5),
	Size = UDim2.fromOffset(RIGHT_W, 190), BorderSizePixel = 0,
}, chrome)
local detailsScale = new("UIScale", {}, details)
Theme.panel(details)
Theme.heading(details, "ХАРАКТЕРИСТИКИ", 27, UDim2.fromOffset(12, 7), UDim2.fromOffset(RIGHT_W - 24, 46))
local titleHolder = new("Frame", {
	Name = "Title", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 48),
	Size = UDim2.fromOffset(400, 62), BackgroundTransparency = 1,
}, chrome)
local titleScale = new("UIScale", {}, titleHolder)
Theme.heading(titleHolder, "АРСЕНАЛ", 46, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
local nameLabel = Theme.heading(titleHolder, "", 34, UDim2.fromScale(0, 1), UDim2.new(1, 0, 0, 42), Theme.white)
local levelRow = new("Frame", {
	Name = "LevelRow", BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 64),
	Size = UDim2.fromOffset(RIGHT_W - 32, 26), ZIndex = 3,
}, details)
new("TextLabel", {
	BackgroundTransparency = 1, Size = UDim2.fromOffset(104, 26),
	FontFace = FONT_BOLD, TextSize = 18, TextColor3 = Theme.secondary,
	TextXAlignment = Enum.TextXAlignment.Left, Text = "Уровень",
}, levelRow)
local levelStars = new("Frame", {
	BackgroundTransparency = 1, Position = UDim2.fromOffset(108, -1),
	Size = UDim2.fromOffset(160, 28),
}, levelRow)
new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder,
	VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 4),
}, levelStars)

local function makeStatBar(y, label, fill)
	local holder = new("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(16, y),
		Size = UDim2.fromOffset(RIGHT_W - 32, 26), ZIndex = 3,
	}, details)
	new("TextLabel", {
		BackgroundTransparency = 1, Size = UDim2.fromOffset(84, 26),
		FontFace = Theme.headingFont, TextSize = 18, TextColor3 = C.white,
		TextXAlignment = Enum.TextXAlignment.Left, Text = label,
	}, holder)
	local bg = new("Frame", {
		Position = UDim2.fromOffset(76, 6), Size = UDim2.new(1, -126, 0, 14),
		BackgroundColor3 = C.barBg, BorderSizePixel = 0,
	}, holder)
	new("UICorner", { CornerRadius = UDim.new(0, 7) }, bg)
	local bar = new("Frame", {
		Size = UDim2.fromScale(0, 1), BackgroundColor3 = fill, BorderSizePixel = 0,
	}, bg)
	new("UICorner", { CornerRadius = UDim.new(0, 7) }, bar)
	local value = new("TextLabel", {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(46, 26), BackgroundTransparency = 1, FontFace = FONT_BOLD,
		Text = "", TextSize = 15, TextColor3 = Theme.white, TextXAlignment = Enum.TextXAlignment.Right,
	}, holder)
	return { holder = holder, bar = bar, value = value }
end
local dmgBar = makeStatBar(104, "УРОН", C.dmgFill)
local rofBar = makeStatBar(143, "ТЕМП", C.rofFill)

---------------------------------------------------------------- кнопки

--[[ ⚠️ КНОПКА ОДНА НА ЧЕТЫРЕ СОСТОЯНИЯ И СТОИТ ТАМ ЖЕ, ГДЕ В МЕНЮ КЛАССОВ.
     Там она давно найдена: широкая, по центру экрана, на 120 пикселей выше
     нижней кромки — ровно над панелью лобби, ничего не перекрывая. Держим тот
     же размер, цвет и посадку: два меню-витрины должны ощущаться одним экраном,
     а не двумя разными игрушками.
     Состояния: КУПИТЬ → УЛУЧШИТЬ → МАКС. УРОВЕНЬ. Отдельной кнопки «ВЫБРАТЬ»
     нет — выбор делается щелчком по карточке, как и раньше.
     Монета и подпись лежат в общем ряду: раньше монета висела в углу кнопки
     поверх центрированного текста и налезала на длинные подписи. ]]
local ACT_W, ACT_H = 360, 68

local actionHolder = new("Frame", {
	Name = "ActionHolder", AnchorPoint = Vector2.new(0.5, 1),
	Size = UDim2.fromOffset(ACT_W, ACT_H),
	BackgroundTransparency = 1, ZIndex = 6,
}, chrome)
local actionScale = new("UIScale", { Scale = 1 }, actionHolder)

local actionBtn = new("TextButton", {
	Name = "Action", Size = UDim2.fromOffset(ACT_W, ACT_H),
	BackgroundColor3 = Theme.white, BorderSizePixel = 0, AutoButtonColor = false,
	Text = "", ZIndex = 6,
}, actionHolder)
-- ⚠️ БЕЗ UICorner: у кнопки в меню классов углы прямые, скругление сразу выдаёт
-- «другую» кнопку.
local actionGradient = Theme.actionButton(actionBtn)

--[[ ⚠️ КЕГЛЬ ПОСТОЯННЫЙ, БЕЗ TextScaled — И ЭТО ОТЛИЧИЕ ОТ МЕНЮ КЛАССОВ.
     Там подпись подгоняется под рамку: «УЛУЧШИТЬ — 50 000» длинная и ужимается,
     а короткая «УЛУЧШИТЬ — 480» растягивается до потолка. В итоге одна и та же
     кнопка в двух меню показывала БУКВЫ РАЗНОГО РАЗМЕРА — именно это и бросалось
     в глаза при сравнении.
     Поэтому кегль здесь фиксированный: цена меняет длину строки, а не её высоту.
     Самая длинная реальная подпись («УЛУЧШИТЬ — 12 000») при 28 занимает около
     250 пикселей из 320 доступных — запас есть. Появится цена длиннее — надо
     расширять кнопку, а не мельчить шрифт. ]]
local actionLabel = displayText(actionBtn, {
	-- 32, а не 34: в классах TextScaled ужимает длинную «УЛУЧШИТЬ — 50 000»
	-- примерно до этого размера, и на глаз кнопки совпадают. Поля по краям
	-- уменьшены с 20 до 10 пикселей — так самая длинная цена влезает без подгонки.
	text = "КУПИТЬ", font = Theme.headingFont, textSize = 32, color = C.white,
	size = UDim2.fromOffset(ACT_W - 20, ACT_H - 18), pos = UDim2.fromOffset(10, 9),
	strokeT = 2, shadowY = 4, zIndex = 7,
})

---------------------------------------------------------------- эффект прокачки

--[[ ⚠️ ЗВУК ТОТ ЖЕ, ЧТО У ЕЖЕДНЕВНЫХ НАГРАД И СТАРОЙ ПРОКАЧКИ.
     Вариант выбирается атрибутом UpgradeSoundVariant: его переключает
     админ-панель («Level Up» против старого «дзыня»), и меню обязано его
     уважать — иначе тумблер в панели ни на что не влияет. ]]
local levelUpSound = new("Sound", {
	Name = "UpgradeLevelUp", SoundId = "rbxassetid://6079105785", Volume = 0.6,
}, gui)
local chimeLow = new("Sound", {
	SoundId = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.25, PlaybackSpeed = 0.7,
}, gui)
local chimeHigh = new("Sound", {
	SoundId = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.3, PlaybackSpeed = 0.95,
}, gui)

local function playUpgradeSound()
	if player:GetAttribute("UpgradeSoundVariant") == "chime" then
		chimeLow:Play()
		task.delay(0.11, function() chimeHigh:Play() end)
	else
		levelUpSound:Play()
	end
end

--[[ Реакция на успешную прокачку: кнопка приседает и распрямляется, по ней
     проходит белая вспышка, от неё расходится кольцо, а полученная звезда
     подпрыгивает. Всё на твинах и без единого кадра ожидания: игрок должен
     увидеть, что нажатие СРАБОТАЛО, даже если цифры на экране изменились
     незаметно. ]]
local flash = new("Frame", {
	Name = "Flash", BackgroundColor3 = C.white, BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ZIndex = 9,
}, actionBtn)

local ring = new("Frame", {
	Name = "Ring", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(ACT_W, ACT_H),
	Visible = false, ZIndex = 5,
}, actionBtn)
local ringStroke = stroke(ring, 4, C.white)

local function punchStars()
	-- подпрыгивает последняя зажжённая звезда: именно её игрок только что купил
	local lit
	for i = 1, Config.MAX_DISPLAY_STARS do
		local icon = levelStars:FindFirstChild("Star" .. i)
		if icon and icon.ImageColor3 == C.gold then lit = icon end
	end
	if not lit then return end
	local base = lit.Size
	TweenService:Create(lit, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Size = UDim2.fromOffset(base.X.Offset * 1.5, base.Y.Offset * 1.5) }):Play()
	task.delay(0.14, function()
		TweenService:Create(lit, TweenInfo.new(0.18), { Size = base }):Play()
	end)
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

local function playUpgradeFx()
	playUpgradeSound()
	pulseShownModel()

	-- кнопка: короткое приседание и возврат
	if actionScale then
		local base = actionScale.Scale
		TweenService:Create(actionScale, TweenInfo.new(0.08), { Scale = base * 0.94 }):Play()
		task.delay(0.09, function()
			TweenService:Create(actionScale,
				TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = base }):Play()
		end)
	end

	-- белая вспышка по кнопке
	flash.BackgroundTransparency = 0.35
	TweenService:Create(flash, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()

	-- расходящееся кольцо
	ring.Size = UDim2.fromOffset(ACT_W, ACT_H)
	ringStroke.Transparency = 0
	ring.Visible = true
	TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = UDim2.fromOffset(ACT_W * 1.35, ACT_H * 2.1) }):Play()
	TweenService:Create(ringStroke, TweenInfo.new(0.45), { Transparency = 1 }):Play()
	task.delay(0.5, function() ring.Visible = false end)

	punchStars()
end

local actionMode = "buy"   -- buy | upgrade | max

actionBtn.MouseEnter:Connect(function()
	if actionMode ~= "max" then actionBtn.BackgroundColor3 = Color3.fromRGB(238, 255, 218) end
end)
actionBtn.MouseLeave:Connect(function() actionBtn.BackgroundColor3 = Theme.white end)

local closeBtn = new("ImageButton", {
	Name = "Close", AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(CROSS_SIZE, CROSS_SIZE),
	BackgroundTransparency = 1, Image = Config.CLOSE_ICON,
	ScaleType = Enum.ScaleType.Fit, AutoButtonColor = false, ZIndex = 8,
}, chrome)
local CROSS_HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
closeBtn.MouseEnter:Connect(function()
	TweenService:Create(closeBtn, CROSS_HOVER,
		{ Size = UDim2.fromOffset(CROSS_SIZE * 1.08, CROSS_SIZE * 1.08) }):Play()
end)
closeBtn.MouseLeave:Connect(function()
	TweenService:Create(closeBtn, CROSS_HOVER,
		{ Size = UDim2.fromOffset(CROSS_SIZE, CROSS_SIZE) }):Play()
end)


-- всплывающая ошибка от сервера
local toast = new("TextLabel", {
	Name = "Toast", BackgroundColor3 = Theme.panelBottom, BackgroundTransparency = 0.05,
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -8),
	Size = UDim2.fromOffset(ACT_W, 44), TextWrapped = true, ZIndex = 10,
	FontFace = FONT_BOLD, TextSize = 20, TextColor3 = C.white, Text = "", Visible = false,
}, actionHolder)
new("UIStroke", { Thickness = 2, Color = Theme.error, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, toast)

local toastToken = 0
local function showToast(text)
	toastToken += 1
	local my = toastToken
	toast.Text = text
	toast.Visible = true
	task.delay(2.5, function()
		if toastToken == my then toast.Visible = false end
	end)
end

---------------------------------------------------------------- карточки

local cards = {}   -- [id] = { frame, stroke, stars, priceLabel, ownedLabel, coin }

local function makeStarRow(parent, size)
	local row = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(size * 5 + 12, size) }, parent)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 3),
	}, row)
	local icons = {}
	for i = 1, Config.MAX_DISPLAY_STARS do
		icons[i] = new("ImageLabel", {
			LayoutOrder = i, BackgroundTransparency = 1, Image = STAR_FULL,
			ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromOffset(size, size),
			ImageColor3 = C.starOff,
		}, row)
	end
	return { row = row, icons = icons }
end

-- ⚠️ ПОЛОВИНКИ ЗВЁЗД НАСТОЯЩИЕ: шаг прокачки — 0.5 звезды (STARS_PER_UPGRADE),
-- и округление до целых врало бы игроку на каждом втором уровне.
local function paintStars(starRow, value)
	for i, icon in ipairs(starRow.icons) do
		if value >= i then
			icon.Image = STAR_FULL
			icon.ImageColor3 = C.gold
		elseif value >= i - 0.5 then
			icon.Image = STAR_HALF
			icon.ImageColor3 = C.gold
		else
			icon.Image = STAR_FULL
			icon.ImageColor3 = C.starOff
		end
	end
end

local selected = ""

--[[ ⚠️ СТРОКА СОБРАНА ПО МЕНЮ КЛАССОВ: тёмный корпус, чёрная рамка, у
     выбранной — белая; слева квадрат с иконкой на тёмной подложке, справа
     звёзды в углу, под именем «КУПЛЕНО» зелёным или цена с монетой.
     Высота 78 как там же; на телефоне выше — список листается пальцем, и на
     низких строках промах по соседней случается постоянно. ]]
local function buildCard(w, order)
	local rowH = ROW_H
	local card = new("TextButton", {
		Name = w.id, LayoutOrder = order, AutoButtonColor = false, Text = "",
		Size = UDim2.new(1, 0, 0, rowH),
		BackgroundColor3 = C.itemBg, BorderSizePixel = 0, ZIndex = 4,
	}, listScroll)
	local rim = stroke(card, 2, Theme.cardEdge)

	local iconBox = new("Frame", {
		Position = UDim2.fromOffset(8, (rowH - 56) / 2), Size = UDim2.fromOffset(56, 56),
		BackgroundColor3 = Theme.panelBottom, BorderSizePixel = 0, ZIndex = 5,
	}, card)
	Theme.artTile(iconBox, Color3.fromHex(w.color or "9a9a9a"))

	if w.icon and w.icon ~= "" then
		new("ImageLabel", {
			BackgroundTransparency = 1, Image = w.icon, ScaleType = Enum.ScaleType.Fit,
			Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(48, 48), ZIndex = 6,
		}, iconBox)
	else
		-- иконки в каталоге может не быть — рисуем первые буквы, а не пустоту
		new("TextLabel", {
			BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
			FontFace = FONT_DISPLAY, TextSize = 22, TextColor3 = C.nameMuted,
			Text = string.sub(w.name, 1, 2), ZIndex = 6,
		}, iconBox)
	end

	local nameLbl = new("TextLabel", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(76, 10),
		Size = UDim2.new(1, -179, 0, 26), FontFace = FONT_DISPLAY, TextSize = 18,
		TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Left,
		TextScaled = true, TextWrapped = true, Text = w.name, ZIndex = 5,
	}, card)
	new("UITextSizeConstraint", { MaxTextSize = 18 }, nameLbl)
	stroke(nameLbl, 2, C.black)

	-- звёзды в правом верхнем углу строки, как у классов
	local starRow = makeStarRow(card, 16)
	starRow.row.AnchorPoint = Vector2.new(1, 0)
	starRow.row.Position = UDim2.new(1, -10, 0, 10)
	starRow.row.ZIndex = 5

	local rarity = new("TextLabel", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(76, 40),
		Size = UDim2.fromOffset(150, 24), FontFace = FONT_BOLD, TextSize = 15,
		TextColor3 = Color3.fromHex(w.color or "9a9a9a"),
		TextXAlignment = Enum.TextXAlignment.Left, Text = w.rarityName or "", ZIndex = 5,
	}, card)

	local ownedLbl = new("TextLabel", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 42), Size = UDim2.fromOffset(150, 22),
		FontFace = FONT_BOLD, TextSize = 15, TextColor3 = C.greenOwned,
		TextXAlignment = Enum.TextXAlignment.Right, Text = "КУПЛЕНО",
		Visible = false, ZIndex = 5,
	}, card)

	local priceLbl = new("TextLabel", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 40), Size = UDim2.fromOffset(110, 24),
		FontFace = FONT_DISPLAY, TextSize = 18, TextColor3 = C.gold,
		TextXAlignment = Enum.TextXAlignment.Right, Text = "", Visible = false, ZIndex = 5,
	}, card)
	stroke(priceLbl, 2, C.black)

	local priceCoin = new("ImageLabel", {
		BackgroundTransparency = 1, Image = COIN_IMG, ScaleType = Enum.ScaleType.Fit,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -122, 0, 41),
		Size = UDim2.fromOffset(20, 20), Visible = false, ZIndex = 5,
	}, card)

	cards[w.id] = {
		frame = card, rim = rim, stars = starRow,
		owned = ownedLbl, price = priceLbl, coin = priceCoin,
	}
	return card
end

---------------------------------------------------------------- обновление

local refreshAll

local busyClient = false
local function invoke(action, id)
	if busyClient then return end
	busyClient = true
	local ok, res = pcall(function() return upgradeRemote:InvokeServer(action, id) end)
	busyClient = false
	if not ok or type(res) ~= "table" then
		showToast("Сервер не ответил")
		return
	end
	if not res.ok and res.err then showToast(res.err) end
	refreshAll()
	return res
end

local function selectWeapon(id)
	-- ⚠️ ПОВТОРНЫЙ КЛИК ПО ТОЙ ЖЕ КАРТОЧКЕ ТОЖЕ ПЕРЕРИСОВЫВАЕТ ВИТРИНУ.
	-- Раньше он выходил сразу: «уже выбрано». Но если модель к тому моменту
	-- почему-то погашена (её скрыли до того, как она догрузилась), игроку нечем
	-- было её вернуть — клик молчал. Дешевле показать ещё раз, чем объяснять.
	if selected == id then
		showOnly(id)
		return
	end
	--[[ ⚠️ НЕКУПЛЕННУЮ ПУШКУ МОЖНО РАССМАТРИВАТЬ.
	     Раньше клик по ней отвечал «сначала купи её» — то есть магазин прятал
	     товар от покупателя. Теперь выбор в меню = ПРОСМОТР: модель встаёт на
	     круг, показываются её характеристики и цена. На сервер выбор уходит
	     только для купленных (см. ниже) — витрина в лобби у остальных игроков
	     и пушка в бою от разглядывания не меняются. ]]
	selected = id
	showOnly(id)
	refreshAll()
	if isOwned(id) then
		task.spawn(invoke, "select", id)
	end
end

function refreshAll()
	if selected == "" or not Config.ById[selected] then selected = selectedId() end

	for _, w in ipairs(Config.Weapons) do
		local c = cards[w.id]
		if c then
			local owned = isOwned(w.id)
			local isSel = (w.id == selected)
			-- выбранная строка: светлее корпус и белая рамка (как в меню классов)
			c.frame.BackgroundColor3 = isSel and C.itemSel or C.itemBg
			c.rim.Color = isSel and Theme.rim or Theme.cardEdge
			paintStars(c.stars, owned and starsOf(w) or 0)
			c.owned.Visible = owned
			c.price.Visible = not owned
			c.coin.Visible = not owned
			if not owned then
				local unlock = Config.UnlockById[w.id]
				c.price.Text = tostring(unlock and unlock.price or 0)
			end
		end
	end

	balanceLbl.Text = tostring(balance())

	local w = Config.ById[selected]
	if not w then return end

	nameLabel.Text = w.name
	-- звёзды уровня справа: собираем ряд один раз, дальше только перекрашиваем
	if not levelStars:FindFirstChild("Star1") then
		for i = 1, Config.MAX_DISPLAY_STARS do
			new("ImageLabel", {
				Name = "Star" .. i, LayoutOrder = i, BackgroundTransparency = 1,
				Image = STAR_FULL, ScaleType = Enum.ScaleType.Fit,
				Size = UDim2.fromOffset(28, 28), ImageColor3 = C.starOff,
			}, levelStars)
		end
	end
	local stars = isOwned(w.id) and starsOf(w) or 0
	for i = 1, Config.MAX_DISPLAY_STARS do
		local icon = levelStars:FindFirstChild("Star" .. i)
		if icon then
			if stars >= i then
				icon.Image = STAR_FULL; icon.ImageColor3 = C.gold
			elseif stars >= i - 0.5 then
				icon.Image = STAR_HALF; icon.ImageColor3 = C.gold
			else
				icon.Image = STAR_FULL; icon.ImageColor3 = C.starOff
			end
		end
	end

	-- полосы: базовый процент × множитель за уровни, но не выше сотни
	local levels = levelsOf(w)
	local dmgPct = math.min(100, (w.baseDmgPct or 0) * Config.multFor(levels))
	dmgBar.bar.Size = UDim2.fromScale(dmgPct / 100, 1)
	dmgBar.value.Text = ("%d%%"):format(math.round(dmgPct))
	local hasRof = (w.baseRofPct or 0) > 0
	rofBar.holder.Visible = hasRof
	details.Size = UDim2.fromOffset(RIGHT_W, hasRof and 190 or 150)
	if hasRof then
		local rofPct = math.min(100, w.baseRofPct * Config.rofMultFor(levels))
		rofBar.bar.Size = UDim2.fromScale(rofPct / 100, 1)
		rofBar.value.Text = ("%d%%"):format(math.round(rofPct))
	end

	-- одна кнопка на три состояния: купить → улучшить → макс
	local owned = isOwned(w.id)
	local maxLevels = Config.maxLevelsFor(w)
	if not owned then
		actionMode = "buy"
		local unlock = Config.UnlockById[w.id]
		actionLabel.Text = "КУПИТЬ — " .. tostring(unlock and unlock.price or 0)
	elseif levels < maxLevels then
		actionMode = "upgrade"
		actionLabel.Text = "УЛУЧШИТЬ — " .. tostring(Config.priceFor(w, starsOf(w)))
	else
		actionMode = "max"
		actionLabel.Text = "МАКС. УРОВЕНЬ"
	end
	local aShadow = actionBtn:FindFirstChild("Shadow")
	if aShadow then aShadow.Text = actionLabel.Text end
	actionGradient.Color = actionMode == "max" and Theme.inactive or Theme.action
	actionBtn.BackgroundColor3 = Theme.white
end

---------------------------------------------------------------- открытие и закрытие

local previewCenter, previewSize
frameSelectedWeapon = function(duration)
	if not cameraPart or not previewSize then return end
	local marker = cameraPart.CFrame * CFrame.Angles(0, math.rad(-10), 0)
	local viewport, center = Layout.projection(previewCenter)
	local target = Framing.cameraFrame(marker, shownModel, viewport, camera.FieldOfView, center, previewSize)
	if camTween then camTween:Cancel() end
	camTween = TweenService:Create(camera, TweenInfo.new(duration, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { CFrame = target })
	camTween:Play()
end

local function fitScale()
	if gui.AbsoluteSize.X < 2 or gui.AbsoluteSize.Y < 2 then return end
	local d = Layout.showcase(gui.AbsoluteSize, true)
	panelScale.Scale = d.panelScale
	detailsScale.Scale = d.panelScale
	titleScale.Scale = d.scale
	actionScale.Scale = d.scale
	panelHolder.Position = UDim2.fromOffset(d.left.X, d.left.Y)
	details.Position = UDim2.fromOffset(d.right.X, d.right.Y)
	titleHolder.Position = UDim2.fromOffset(d.axis, d.titleY)
	actionHolder.Position = UDim2.fromOffset(d.axis, d.actionY)
	CROSS_SIZE = d.closeSize
	closeBtn.Size = UDim2.fromOffset(CROSS_SIZE, CROSS_SIZE)
	closeBtn.Position = UDim2.new(1, -d.closeInset, 0, d.closeInset)
	previewCenter, previewSize = d.previewCenter, d.previewSize
	if _G.LobbyCameraOwner == "Weapons" then frameSelectedWeapon(0.12) end
end

local isOpen = false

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

local function openMenu()
	if isOpen then return end
	isOpen = true
	tellMerchant("Open")
	resolveWorldRefs()
	fitScale()
	selected = selectedId()
	root.Visible = true
	chrome.Visible = true
	freezePlayer()
	showOnly(selected)
	moveCameraToDisplay()
	refreshAll()
end

local function closeMenu()
	if not isOpen then return end
	isOpen = false
	tellMerchant("Close")
	root.Visible = false
	chrome.Visible = false
	restoreCamera()
	-- на помосте снова видны все пушки; на старом круге остаётся выбранная
	applySelectionToWorld()
	unfreezePlayer()
end

closeBtn.Activated:Connect(closeMenu)
actionBtn.Activated:Connect(function()
	local w = Config.ById[selected]
	if not w then return end
	--[[ ⚠️ ЭФФЕКТ ИГРАЕМ ТОЛЬКО НА УСПЕХ, И ТОЛЬКО ПОСЛЕ ОТВЕТА СЕРВЕРА.
	     Сыграть его сразу по нажатию — значит поздравить игрока с покупкой,
	     которую сервер отклонил (не хватило пиратов, уже максимум, чужая
	     разблокировка). Ответ приходит быстро, а честность дороже. ]]
	local action = (actionMode == "buy") and "unlock"
		or (actionMode == "upgrade") and "upgrade" or nil
	if not action then return end
	local res = invoke(action, w.id)
	if res and res.ok then playUpgradeFx() end
end)

for i, w in ipairs(Config.Weapons) do
	if inArsenal(w.id) then
		local card = buildCard(w, i)
		card.Activated:Connect(function() selectWeapon(w.id) end)
	end
end

-- реактивность без опроса: сервер меняет атрибуты — меню перерисовывается само
player:GetAttributeChangedSignal(Config.BALANCE_ATTR):Connect(function()
	if isOpen then refreshAll() end
end)
player:GetAttributeChangedSignal(Config.WEAPON_SELECTED_ATTR):Connect(function()
	selected = selectedId()
	applySelectionToWorld()
	if isOpen then refreshAll() end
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
for _, w in ipairs(Config.Weapons) do
	player:GetAttributeChangedSignal(Config.ATTR_PREFIX .. w.id):Connect(function()
		if isOpen then refreshAll() end
	end)
	if Config.UnlockById[w.id] then
		player:GetAttributeChangedSignal(Config.UNLOCK_ATTR_PREFIX .. w.id):Connect(function()
			if isOpen then refreshAll() end
		end)
	end
end

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScale)
gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(fitScale)
Layout.gamepad(chrome, function() return cards[selected] and cards[selected].frame or closeBtn end, closeMenu, "Weapons")

--[[ ⚠️ ВХОД РОВНО ОДИН, И ИМЯ ЕГО МЕНЯТЬ НЕЛЬЗЯ.
     Нижняя панель лобби зовёт _G["OpenLobbyMenu_" .. key], а у кнопки «АРСЕНАЛ»
     key = "Weapons" (LobbyMainUI). Переименуешь — кнопка перестанет открывать
     что-либо, молча. ]]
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

	local t0 = os.clock()
	RunService.RenderStepped:Connect(function()
		if not root.Parent then return end
		local t = os.clock() - t0
		local bob   = math.sin(t * (2 * math.pi / BOB_TIME)) * BOB_HEIGHT
		local roll  = math.sin(t * (2 * math.pi / ROLL_TIME)) * math.rad(ROLL_DEG)
		local pitch = math.sin(t * (2 * math.pi / PITCH_TIME)) * math.rad(PITCH_DEG)
		local yaw   = math.sin(t * (2 * math.pi / YAW_TIME)) * math.rad(YAW_DEG)
		root:PivotTo(base
			* CFrame.new(0, bob, 0)
			* CFrame.Angles(pitch, yaw, roll))
	end)
end)
