-- LobbyServer.server.lua
-- Manages lobby pads: creation, joining, countdown, and teleport to ocean mode.
-- Place this in ServerScriptService.
-- Expects 3 parts in workspace named "LobbyPad_1", "LobbyPad_2", "LobbyPad_3"

local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")

local RaftShared = require(ReplicatedStorage:WaitForChild("RaftSaveShared"))
--[[ Границы зон считает общий с клиентом модуль — см. LobbyZone.lua.
     ⚠️ ЖДЁМ ЕГО С ТАЙМАУТОМ: WaitForChild без второго аргумента ждёт вечно, и
     не доехавший модуль остановил бы ВЕСЬ серверный скрипт лобби — ни зон, ни
     пати, ни телепорта. Не дождались — работаем по коробке детали зоны, как до
     появления модуля. ]]
local LobbyZone = nil
do
	local mod = ReplicatedStorage:FindFirstChild("LobbyZone")
	if mod then
		local ok, res = pcall(require, mod)
		if ok then LobbyZone = res end
	else
		--[[ ⚠️ НЕОБЯЗАТЕЛЬНЫЙ МОДУЛЬ ЖДЁМ В ОТДЕЛЬНОМ ПОТОКЕ, А НЕ НА СТАРТЕ.
		     Здесь стоял WaitForChild с таймаутом 10 с — и этого хватало, чтобы
		     положить ВЕСЬ экран лобби. Ниже по файлу создаётся RemoteEvent
		     «LobbyEvent», а его ждут и LobbyClient, и LobbyMainUI. Пока сервер
		     стоял в ожидании, ремоута не существовало: нижняя панель и кнопка
		     ИГРАТЬ не поднимались вовсе, и в Output висел только «Infinite
		     yield on LobbyEvent» — причём про сам LobbyServer не было ни
		     строчки, потому что он ещё не дошёл до первого print.
		     Ровно так лобби и «ломалось» после того, как LobbyZone добавили в
		     проект, но Studio его не получил (Rojo подключён до правки
		     default.project.json новые ветки не подхватывает).
		     Модуль нужен только для границ зон и подъезжает сам; до тех пор
		     зоны считаются по коробке детали, как было до его появления. ]]
		task.spawn(function()
			local late = ReplicatedStorage:WaitForChild("LobbyZone", 30)
			if late then
				local ok, res = pcall(require, late)
				if ok then
					LobbyZone = res
					print("[Lobby] LobbyZone подключён (с задержкой)")
					return
				end
			end
			warn("[Lobby] модуль LobbyZone не доехал — границы зон считаю по детали зоны")
		end)
	end
end

--[[ ⚠️ ID ОКЕАНА БЕРЁМ ИЗ ОБЩЕЙ КАРТЫ МЕСТ, А НЕ ВПИСЫВАЕМ РУКАМИ.
     Это число стояло в пяти файлах каждого лобби, а лобби три — полтора
     десятка копий, обязанных совпадать между собой и с реальностью. Ошибка в
     одной означает, что игрок уезжает в чужую среду и узнаёт об этом уже в
     океане. BuildInfo знает пары «лобби ↔ океан» и отдаёт океан ЭТОЙ среды.
     Число ниже — запасное, на случай Studio с чужим или нулевым PlaceId; там
     карта промолчит, и всё работает как раньше.
     Ждём модуль с таймаутом и под pcall: обязательный WaitForChild без срока
     однажды уже подвесил весь интерфейс лобби. ]]
local OCEAN_PLACE_ID = 77272676169005
do
	local ok, BuildInfo = pcall(function()
		return require(ReplicatedStorage:WaitForChild("BuildInfo", 5))
	end)
	if ok and BuildInfo and BuildInfo.oceanPlace then
		OCEAN_PLACE_ID = BuildInfo.oceanPlace(OCEAN_PLACE_ID)
	end
end

-- Only run in the lobby place, NOT in the ocean sub-place
if game.PlaceId == OCEAN_PLACE_ID then return end

local raftStore = nil
local storeOk, storeErr = pcall(function()
	raftStore = DataStoreService:GetDataStore("RaftSaveData_v1")
end)
if storeOk then
	print("[Lobby] DataStore connected OK")
else
	warn("[Lobby] DataStore failed: " .. tostring(storeErr))
end

-- Track which players chose to load their save
local playerLoadSave = {} -- [player] = true/false
local MAX_GROUP_SIZE = 5
local COUNTDOWN_TIME = 15
--[[ ⚠️ НЕПОЛНАЯ ПАТИ НЕ УЛЕТАЕТ. ЖДЁМ, ПОКА НАБЕРЁТСЯ.
     Я было пустил отсчёт с момента создания и отправлял тех, кто успел, — но
     это отправляло игрока одного в пати на двоих, чего он не заказывал.
     Теперь отсчёт запускается ТОЛЬКО когда состав собран, а до тех пор на
     табло висит Waiting.

     Пати на одного — тот же случай «состав собран», просто собирается сразу. ]]
--[[ ⚠️ СКОЛЬКО ЖДЁМ НЕДОСТАЮЩИХ, ПРЕЖДЕ ЧЕМ УЛЕТЕТЬ НЕПОЛНЫМ СОСТАВОМ.
     Раньше отсчёт запускало ТОЛЬКО заполнение: собрал пати на четверых,
     никто не зашёл — и лобби висело в зоне вечно, занимая её и для себя, и
     для остальных. Теперь у набора есть срок: истёк — уезжают те, кто
     стоит в зоне, а плита освобождается под новый набор.
     Срок считается от СОЗДАНИЯ лобби и не продлевается: он живёт в
     lobby.waitUntil, и любой перезапуск ожидания (например, когда собранная
     пати распалась) берёт остаток от него, а не сорок секунд заново. ]]
local WAIT_TIME = 40      -- секунд на набор, потом летим тем составом, что есть
-- Keep the full recruitment window. Only shorten departure once everyone is here.
local FULL_TIME = 1
local FULL_TIME_GROUP = 3

local function fullTimeFor(lobby)
	return ((lobby and lobby.maxPlayers or 1) > 1) and FULL_TIME_GROUP or FULL_TIME
end
local PAD_RANGE = 20 -- how far a player can be from pad before auto-removed

-- ─── RemoteEvents ───
local lobbyEvent = Instance.new("RemoteEvent")
lobbyEvent.Name = "LobbyEvent"
lobbyEvent.Parent = ReplicatedStorage

--[[ ⚠️ БЕЗ ЭТОГО РЕМОУТА АНИМАЦИЯ ПЕРЕХОДА НЕ ИГРАЕТ ВООБЩЕ.
     Шторку с «ирисом» рисует TeleportLoadingScreen.client, и запускается она
     ровно по этому событию. Создавала его система старых комнат
     (StartRoomQueue), которую убрали вместе с самими комнатами, — и клиент с
     тех пор десять секунд ждал его в ReplicatedStorage, не дожидался и честно
     писал в лог «iris animation disabled». Отсюда и «анимации нет после
     счётчика»: телепорт шёл, а показывать переход было некому. ]]
local prepareEvent = ReplicatedStorage:FindFirstChild("StartRoomTeleportPrepare")
if not prepareEvent then
	prepareEvent = Instance.new("RemoteEvent")
	prepareEvent.Name = "StartRoomTeleportPrepare"
	prepareEvent.Parent = ReplicatedStorage
end
-- A fresh reservation per launch. No separate ReserveServer round trip
-- and never merge a failed reservation into an unrelated public raft.
local function setOceanDestination(options)
	local id = game:GetService("HttpService"):GenerateGUID(false)
	local supported = pcall(function() options.ReservedServerId = id end)
	if not supported then options.ShouldReserveServer = true end
end

-- ─── Зоны телепорта ───
-- Лобби переделали: вместо трёх плоских падов LobbyPad_* теперь четыре модели
-- TeleportZone*, у каждой свой борт, табло и точка сбора.
--
-- ⚠️ «ПАДОМ» ДЛЯ ОСТАЛЬНОГО КОДА ОСТАЁТСЯ ДЕТАЛЬ, А НЕ МОДЕЛЬ.
-- Ниже всё построено на BasePart: pad.Position, pad.Touched, атрибуты дебаунса.
-- Подменить его Моделью — значит переписать половину файла ради одной строки
-- поиска. Поэтому от модели зоны берём ОДНУ деталь-триггер, а саму модель
-- держим рядом в zoneOf — она нужна только чтобы найти табло.
--
-- ⚠️ ИМЯ ДЕТАЛИ-ТРИГГЕРА ИЩЕМ С ЗАПАСОМ. Сборка в Studio живая: сегодня объём
-- зовётся ZoneContainer, завтра его переименуют. Поэтому идём по списку
-- кандидатов, а если ни один не подошёл — берём первую попавшуюся деталь и
-- ГРОМКО сообщаем, какую именно: молчащая зона отлаживается часами.
local ZONE_PREFIX = "TeleportZone"
local TRIGGER_NAMES = { "ZoneContainer", "LobbyPos", "Trigger", "Pad" }

local zoneOf = {}   -- [pad] = модель зоны

local function triggerPart(zone)
	for _, name in TRIGGER_NAMES do
		local part = zone:FindFirstChild(name, true)
		if part and part:IsA("BasePart") then return part, name end
	end
	local any = zone:FindFirstChildWhichIsA("BasePart", true)
	return any, any and "первая попавшаяся деталь" or nil
end

local function findLobbyPads()
	local zones = {}
	for _, d in workspace:GetDescendants() do
		if d:IsA("Model") and d.Name:sub(1, #ZONE_PREFIX) == ZONE_PREFIX then
			table.insert(zones, d)
		end
	end
	table.sort(zones, function(a, b) return a.Name < b.Name end)

	local pads = {}
	for _, zone in zones do
		local part, how = triggerPart(zone)
		if part then
			zoneOf[part] = zone
			table.insert(pads, part)
			print(("[Lobby] зона %s: триггер %s (%s)"):format(zone.Name, part.Name, how))
		else
			warn(("[Lobby] в зоне %s нет ни одной детали — она не сработает"):format(zone.Name))
		end
	end
	return pads
end

local lobbyPads = findLobbyPads()
if #lobbyPads == 0 then
	warn(("[Lobby] в Workspace нет моделей %s* — вставать некуда"):format(ZONE_PREFIX))
end

-- Падов-сейвов больше нет: загрузка идёт кнопкой в меню лобби, а не отдельной
-- зоной. Таблицу оставляем пустой, чтобы не потрошить ветки ниже.
local savePads = {}

-- ─── Lobby State ───
-- Each pad can hold one lobby
local lobbies = {} -- [pad] = {owner, maxPlayers, players = {player}, countdown, countdownThread, active}

--[[ ⚠️ ЗОНА ЗАНИМАЕТСЯ УЖЕ НА ВЫБОРЕ РАЗМЕРА, А НЕ ТОЛЬКО КОГДА ПАТИ СОЗДАНА.
     Раньше зона считалась свободной, пока в ней не создали лобби, — и второй
     игрок спокойно входил к тому, кто как раз выбирал размер пати: у одного
     окно выбора, у другого поверх него своё, а зона одна. Держим её за тем, кто
     первым открыл окно.

     ⚠️ РЕЗЕРВ ОБЯЗАН УМЕТЬ ПРОТУХАТЬ. Клиент может не прислать «отпускаю»
     никогда: вылет, разрыв связи, закрытая вкладка. Дозор ниже снимает резерв,
     как только игрок вышел из зоны, а таймаут страхует и от совсем немого
     клиента — иначе одна зона навсегда выпала бы из лобби. ]]
local claimedBy = {}   -- [pad] = player, кто сейчас выбирает размер
local claimedAt = {}   -- [pad] = os.clock() начала выбора
local CLAIM_TIMEOUT = 90

local function initLobby(pad)
	lobbies[pad] = {
		owner = nil,
		maxPlayers = 0,
		players = {},
		countdown = 0,
		countdownThread = nil,
		waiting = false,    -- идёт ожидание набора, а не отсчёт собранной пати
		waitUntil = nil,    -- os.clock(), когда набор истекает
		active = false, -- lobby has been created
		teleporting = false,
	}
end

for _, pad in lobbyPads do
	initLobby(pad)
end

-- ─── Табло над зоной ───
-- ⚠️ ТАБЛО У ЗОНЫ УЖЕ ЕСТЬ — СВОЁ, СВЁРСТАННОЕ В STUDIO.
-- Раньше скрипт сносил чужое и лепил своё; с новыми зонами так нельзя: там
-- BillboardGui с готовыми PlayerCount и StateLabel, и переписать его кодом
-- значит выкинуть работу художника. Ищем существующее, и только если его нет —
-- собираем запасное сами.
local function findLabels(pad)
	local zone = zoneOf[pad] or pad
	local bb = zone:FindFirstChildWhichIsA("BillboardGui", true)
	if not bb then return nil end
	local count = bb:FindFirstChild("PlayerCount", true) or bb:FindFirstChild("CountLabel", true)
	local state = bb:FindFirstChild("StateLabel", true) or bb:FindFirstChild("StatusLabel", true)
	if count and state then return bb, state, count end
	return nil
end

-- ⚠️ ТЕКСТ ТАБЛО В ПОКОЕ — АВТОРСКИЙ, ЕГО НЕ СОЧИНЯЕМ.
-- Я подставил сюда русские строки, и на них слетел шрифт: у подписи в Studio
-- выбран фонт без кириллицы, движок молча заменяет его на запасной. Поэтому
-- в покое возвращаем ровно ту строку, которая была свёрстана, а свои пишем
-- только для состояний, которых в вёрстке нет (отсчёт, загрузка).
local defaultText = {}
local function remember(label)
	if label and defaultText[label] == nil then defaultText[label] = label.Text end
end

--[[ ⚠️ ПУСТУЮ «ЗАВОДСКУЮ» СТРОКУ НА ТАБЛО НЕ ВОЗВРАЩАЕМ.
     defaultText снимается один раз, при первом обновлении табло. Если в этот
     момент подпись ещё не доехала из Studio (пусто), то запомнится пустота — и
     дальше зона в покое показывает НИЧЕГО. Живой набор при этом рисуется
     нормально, поэтому со стороны выглядит так: пока в пати кто-то есть, текст
     виден, вышел последний — табло опустело навсегда.
     Поэтому на пустой заготовке подставляем осмысленное значение и говорим об
     этом в лог: чинить надо вёрстку зоны, а не гадать. ]]
-- ⚠️ Свой счётчик предупреждений, а не warnOnce: тот объявлен НИЖЕ по файлу,
-- и обращение к нему отсюда ушло бы в глобальную область — то есть в nil.
local blankWarned = {}
local function restingText(label, fallback, zoneName)
	local d = defaultText[label]
	if d == nil or d == "" then
		if not blankWarned[label] then
			blankWarned[label] = true
			warn(("[Lobby] табло зоны %s: заводская подпись пустая — показываю %q")
				:format(tostring(zoneName), fallback))
		end
		return fallback
	end
	return d
end

-- ⚠️ БОРТИКИ ЗОНЫ: ПРОХОДИМЫ, ПОКА ИДЁТ НАБОР, И ЗАКРЫТЫ НА ОТСЧЁТЕ.
-- Смысл в том, чтобы на старте никто не выскочил и не влез в последний момент.
-- Держать их закрытыми ВСЁ время нельзя: тогда в зону не войти и набора не
-- будет вовсе. Состояние не хранится отдельно, а считается из лобби (см.
-- updateBillboard) — иначе оно рано или поздно разойдётся с реальностью.
--[[ ⚠️ ОДНОСТОРОННИЙ БОРТ: ВНУТРЬ НЕ ПУСКАЕТ, НАРУЖУ ВЫПУСКАЕТ.
     CanCollide сам по себе такого не умеет — он либо стена для всех, либо ни
     для кого. Поэтому борта уходят в свою группу столкновений, а те, кому
     положено проходить (владелец зоны и его пати), — в свою; между этими двумя
     группами столкновение выключено. Игрок внутри выходит сквозь борт, чужой
     снаружи упирается.

     ⚠️ ГРУППУ СТАВИМ ТОЛЬКО НАСТОЯЩИМ БОРТАМ.
     Когда объекта Border в зоне нет, поиск ниже возвращает ВСЮ модель — пол,
     табло, деталь-триггер. Перевести это в «сквозную для своих» группу значит
     уронить владельца сквозь пол. Нет Border — работаем по-старому, только
     CanCollide, и говорим об этом в лог: одностороннего входа не будет, но и
     ломать нечего. ]]
local PhysicsService = game:GetService("PhysicsService")
local WALL_GROUP = "LobbyZoneWall"
local PASS_GROUP = "LobbyZonePass"

--[[ ⚠️ НЕ ВЫШЛО ЗАРЕГИСТРИРОВАТЬ ГРУППЫ — НЕ ТРОГАЕМ ГРУППЫ ВООБЩЕ.
     RegisterCollisionGroup обёрнут в pcall не только ради «уже есть»: сорваться
     он может и по лимиту в 32 группы. А присваивание НЕсуществующей группы
     детали — это уже ошибка, и брошена она будет из верхнеуровневого цикла
     инициализации: файл оборвётся, и вместе с ним не подключатся ни приём
     событий, ни касание зон, ни дозор. Лобби умерло бы целиком там, где
     обещано было лишь «борт станет обычной стеной».
     Поэтому успех запоминаем флагом, и вся работа с группами идёт только под
     ним. ]]
local groupsReady = false
do
	pcall(function() PhysicsService:RegisterCollisionGroup(WALL_GROUP) end)
	pcall(function() PhysicsService:RegisterCollisionGroup(PASS_GROUP) end)
	local ok, err = pcall(function()
		PhysicsService:CollisionGroupSetCollidable(PASS_GROUP, WALL_GROUP, false)
	end)
	groupsReady = ok
	if not ok then
		warn("[Lobby] группы столкновений не настроены: " .. tostring(err)
			.. " — односторонних бортов не будет, зона просто не запирается")
	end
end

--[[ ⚠️ НЕТ ОБЪЕКТА Border — НЕ ТРОГАЕМ В ЗОНЕ НИЧЕГО.
     Прежний поиск при отсутствии Border брал ВСЮ модель зоны, и дальше setSealed
     менял CanCollide полу, табло и самой детали-триггеру: при «открыть» пол
     переставал держать игрока, при «закрыть» триггер становился стеной. То есть
     худший исход был не «борт не работает», а «зона сломана».
     И кэш здесь только на успех: Border мог просто не успеть догрузиться к
     первому обходу, а пустой список осел бы в кэше навсегда. ]]
-- Одно и то же предупреждение раз в сессию: борта проверяются в дозоре, и без
-- защёлки лог залило бы пятью строками в секунду.
local warnedOnce = {}
local function warnOnce(key, msg)
	if warnedOnce[key] then return end
	warnedOnce[key] = true
	warn("[Lobby] " .. msg)
end

local bordersCache = {}

local function borderParts(pad)
	if bordersCache[pad] then return bordersCache[pad] end
	local zone = zoneOf[pad]
	local found = zone and zone:FindFirstChild("Border", true)
	if not found then
		warnOnce("border_" .. tostring(zone and zone.Name or pad.Name),
			("в зоне %s нет объекта Border — запирать нечем, зона остаётся открытой")
				:format(zone and zone.Name or pad.Name))
		return {}   -- НЕ кэшируем: вдруг появится позже
	end

	local parts = {}
	for _, d in found:GetDescendants() do
		if d:IsA("BasePart") then table.insert(parts, d) end
	end
	if found:IsA("BasePart") then table.insert(parts, found) end

	if groupsReady then
		for _, part in parts do
			pcall(function() part.CollisionGroup = WALL_GROUP end)
		end
	end
	bordersCache[pad] = parts
	return parts
end

--[[ ⚠️ СКВОЗЬ БОРТ ХОДЯТ ПОСТОРОННИЕ, А НЕ УЧАСТНИКИ. ЭТО НЕ ОПЕЧАТКА.
     Раньше было наоборот: пати проходила сквозь стену, чужие упирались. И
     получалось не то, что нужно, — участник уходил из своей зоны когда угодно,
     а второй игрок не мог войти в набирающуюся пати.
     Нужно ровно обратное: собрал пати на двоих — сам заперт внутри, а тот,
     кого ждут, свободно заходит.
     Групп столкновений всего две, «можно» и «нельзя», поэтому право прохода
     глобальное: посторонний проходит сквозь ЛЮБОЙ борт. Зоны, куда ему нельзя
     (идёт выбор размера, мест нет, уже грузится), закрывает не стена, а дозор:
     он выносит лишнего на точку выхода. Стена держит только своих.
     Владелец выбора размера проходит: иначе он заперт в зоне до таймаута,
     если передумает и просто отойдёт. ]]
local function mayPassBorders(player)
	for _, pad in lobbyPads do
		if claimedBy[pad] == player then return true end
	end
	for _, pad in lobbyPads do
		local lobby = lobbies[pad]
		if lobby and lobby.active then
			for _, p in lobby.players do
				if p == player then return false end -- в пати — сидим в зоне
			end
		end
	end
	return true
end

--[[ ⚠️ ПЕРСОНАЖ СТОИТ ТОЛЬКО НА САМОМ ТЕЛЕПОРТЕ, А НЕ В ОЖИДАНИИ.
     Пока пати набирается и тикает отсчёт, ходить по зоне можно — замораживать
     там нечего. Замирает он в момент, когда его уже тянет в другой плейс:
     Roblox выдёргивает игрока через несколько секунд после команды, и всё это
     время он успевал отойти к границе или вовсе уйти.
     Сохранённые значения сбрасываем на респавне: у нового персонажа скорость
     своя, и восстанавливать старую было бы неверно. ]]
local frozenMove = {}   -- [player] = { ws, jp, jh }

local function setFrozen(player, want)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	if want then
		if frozenMove[player] then return end
		frozenMove[player] = { ws = hum.WalkSpeed, jp = hum.JumpPower, jh = hum.JumpHeight }
		hum.WalkSpeed, hum.JumpPower, hum.JumpHeight = 0, 0, 0
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	else
		local saved = frozenMove[player]
		if not saved then return end
		frozenMove[player] = nil
		-- ноль в сохранённом означает, что мы заморозили уже замороженного:
		-- возвращаем штатные значения, иначе игрок остался бы стоять
		hum.WalkSpeed  = (saved.ws or 0) > 0 and saved.ws or 16
		hum.JumpPower  = (saved.jp or 0) > 0 and saved.jp or 50
		hum.JumpHeight = (saved.jh or 0) > 0 and saved.jh or 7.2
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
	end
end

-- игрока уже грузит в другой плейс — значит, стоит на месте
local function shouldFreeze(player)
	for _, pad in lobbyPads do
		local lobby = lobbies[pad]
		if lobby and lobby.active and lobby.teleporting then
			for _, p in lobby.players do
				if p == player then return true end
			end
		end
	end
	return false
end

Players.PlayerRemoving:Connect(function(player)
	frozenMove[player] = nil
end)
Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function()
		frozenMove[player] = nil -- у нового персонажа своя скорость
	end)
end)

local charGroup = {}   -- [player] = "pass" | "default", чтобы не трогать физику зря

local function applyCharGroup(player, pass)
	if not groupsReady then return end
	local want = pass and "pass" or "default"
	local char = player.Character
	if not char then return end
	if charGroup[player] == want and char:GetAttribute("LobbyGroup") == want then return end
	-- ⚠️ ПОД pcall: ошибка здесь убила бы поток дозора целиком, а с ним и выход
	-- из пати по выходу из зоны, и снятие протухших резервов.
	local ok, err = pcall(function()
		for _, d in ipairs(char:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CollisionGroup = pass and PASS_GROUP or "Default"
			end
		end
	end)
	if not ok then
		warn("[Lobby] группа столкновений персонажа не сменилась: " .. tostring(err))
		return
	end
	char:SetAttribute("LobbyGroup", want)   -- переживает подмену персонажа
	charGroup[player] = want
end

--[[ ⚠️ ЗАПЕРТА НЕ ВСЯКАЯ ЗАНЯТАЯ ЗОНА, И ЭТО ГЛАВНОЕ ЗДЕСЬ.
     Соблазн простой: «пати есть — закрыто». Но тогда второй игрок физически не
     дойдёт до плиты, касания не будет, окна «Join» не будет, и пати навсегда
     останется на одного — ровно та жалоба, с которой всё началось.
     Вход закрываем в трёх случаях:
       • кто-то выбирает размер (чужому там делать нечего),
       • мест больше нет,
       • уже идёт отсчёт или телепорт — состав зафиксирован.
     В остальное время борт открыт: набирающаяся пати должна быть доступна.
     На ВЫХОД это не влияет никогда — он идёт через группы столкновений. ]]
--[[ ⚠️ БОРТ ТВЁРДЫЙ У ЛЮБОЙ ЗАНЯТОЙ ЗОНЫ — И ЭТО БОЛЬШЕ НЕ ПРО ВХОД.
     Раньше здесь решали, пускать ли внутрь, и потому боялись запереть
     набирающуюся пати: второй игрок упёрся бы в стену там, где его ждут.
     Теперь вход решают группы столкновений (посторонний проходит сквозь борт
     всегда) и дозор (лишнего выносит на точку выхода). Стене осталась одна
     задача — не выпускать своих. Значит она нужна везде, где есть кого не
     выпускать: пати набирается, уже грузится или идёт выбор размера. ]]
local function zoneLocked(pad)
	if claimedBy[pad] and claimedBy[pad].Parent then return true end
	local lobby = lobbies[pad]
	return (lobby and lobby.active) == true
end

local sealedNow = {}
local function setSealed(pad, sealed)
	--[[ ⚠️ БЕЗ РАБОЧИХ ГРУПП НЕ ЗАПИРАЕМ ВОВСЕ.
	     Односторонний борт держится на группах столкновений; без них стена
	     одинаково не пускает и внутрь, и наружу — то есть владелец окажется
	     заперт в собственной зоне до самого телепорта. Открытая зона в этом
	     случае меньшее зло: чужой сможет зайти, но никто не застрянет. ]]
	if sealed and not groupsReady then sealed = false end
	if sealedNow[pad] == sealed then return end   -- каждый кадр трогать физику незачем
	sealedNow[pad] = sealed
	local parts = borderParts(pad)
	for _, part in parts do
		part.CanCollide = sealed
	end
	-- Диагностика: если борт всё равно проходим, первым делом надо знать, СКОЛЬКО
	-- деталей нашлось. Ноль означает, что "Border" лежит не там, где его ищут.
	print(("[Lobby] %s: борт %s (деталей %d)"):format(
		zoneOf[pad] and zoneOf[pad].Name or pad.Name,
		sealed and "ЗАКРЫТ" or "открыт", #parts))
end

local function createBillboard(pad)
	if findLabels(pad) then return end   -- своё табло на месте, не трогаем

	local existing = pad:FindFirstChild("LobbyBillboard")
	if existing then existing:Destroy() end

	local bb = Instance.new("BillboardGui")
	bb.Name = "LobbyBillboard"
	bb.Size = UDim2.new(0, 120, 0, 50)
	bb.StudsOffset = Vector3.new(0, 5, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 80
	bb.Parent = pad

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "StatusLabel"
	statusLabel.Size = UDim2.new(1, 0, 0.5, 0)
	statusLabel.Position = UDim2.new(0, 0, 0, 0)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Text = "Waiting..."
	statusLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	statusLabel.TextStrokeTransparency = 0.3
	statusLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
	statusLabel.Font = Enum.Font.GothamBold
	statusLabel.TextScaled = true
	statusLabel.Parent = bb

	local countLabel = Instance.new("TextLabel")
	countLabel.Name = "CountLabel"
	countLabel.Size = UDim2.new(1, 0, 0.5, 0)
	countLabel.Position = UDim2.new(0, 0, 0.5, 0)
	countLabel.BackgroundTransparency = 1
	countLabel.Text = "0/5"
	countLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	countLabel.TextStrokeTransparency = 0.3
	countLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
	countLabel.Font = Enum.Font.GothamBold
	countLabel.TextScaled = true
	countLabel.Parent = bb

	return bb
end

--[[ ⚠️ skipSeal: ОБНОВИТЬ НАДПИСЬ, НО НЕ ЗАПИРАТЬ БОРТ.
     Табло и замок зоны меняются вместе — так задумано и так правильно почти
     везде. Ровно одно место требует их разделить: при создании пати надпись
     должна смениться немедленно, а борт обязан оставаться открытым, пока из
     зоны выталкивают посторонних (иначе человек получит импульс в закрытую
     стену и останется внутри). Отдельный флаг честнее, чем второй похожий
     обработчик рядом. ]]
local function updateBillboard(pad, skipSeal)
	local lobby = lobbies[pad]
	if not lobby then return end
	local _, statusLabel, countLabel = findLabels(pad)
	if not statusLabel or not countLabel then
		--[[ ⚠️ БЕЗ ЭТОГО ПРЕДУПРЕЖДЕНИЯ ОТКАЗ БЫЛ ВЕЧНЫМ И НЕМЫМ.
		     Подписи ищутся по именам (PlayerCount/CountLabel и
		     StateLabel/StatusLabel). Переименуют одну в Studio — и табло
		     навсегда застывает на том, что нарисовано, а по коду всё выглядит
		     работающим: «счёт не обновляется» неотличимо от «счёт не менялся». ]]
		warnOnce("billboard_" .. tostring(zoneOf[pad] and zoneOf[pad].Name or pad.Name),
			("табло зоны %s не найдено — нужны подписи PlayerCount и StateLabel")
				:format(zoneOf[pad] and zoneOf[pad].Name or pad.Name))
		return
	end
	remember(statusLabel)
	remember(countLabel)

	--[[ ⚠️ ТАБЛО ПЕРЕВЁРСТАНО: СВЕРХУ СЧЁТ, СНИЗУ ВРЕМЯ.
	     Раньше в нижней строке был текст состояния («Waiting for players…»),
	     теперь там секунды. Пишем только цифры — они одинаково выглядят в любом
	     шрифте, а слова на кириллице ломали фонт вёрстки (уже проходили).
	     Пока отсчёта нет, возвращаем ровно то, что нарисовано в Studio: это и
	     есть заявленное время ожидания, и придумывать своё число незачем. ]]
	if not lobby.active then
		local zoneName = zoneOf[pad] and zoneOf[pad].Name or pad.Name
		statusLabel.Text = restingText(statusLabel, "Waiting", zoneName)
		countLabel.Text = restingText(countLabel, "0/" .. MAX_GROUP_SIZE, zoneName)
	else
		countLabel.Text = #lobby.players .. "/" .. lobby.maxPlayers
		local full = #lobby.players >= lobby.maxPlayers

		--[[ ⚠️ ПОКА ПАТИ НЕ СОБРАНА — «Waiting», А НЕ ТИКАЮЩИЕ СЕКУНДЫ.
		     Секунды на неполном лобби читаются как «сейчас улетим», хотя игра
		     ещё ждёт людей, и игрок не понимает, чего он ждёт.

		     Сам таймер при этом ИДЁТ: без него пати, которую никто не дособрал,
		     висела бы вечно — этим мы уже обжигались. Просто не показываем его,
		     пока есть куда ждать. Последние секунды всё же показываем: вылет
		     без всякого предупреждения выглядит сбоем.  ]]
		local WARN_AT = 5
		if lobby.teleporting then
			statusLabel.Text = "0s"
		elseif full or (lobby.countdown > 0 and lobby.countdown <= WARN_AT) then
			statusLabel.Text = lobby.countdown .. "s"
		else
			statusLabel.Text = "Waiting"
		end
	end

	-- Замок едет вместе с табло: updateBillboard уже зовётся на КАЖДОЙ смене
	-- состояния лобби, и отдельный вызов setSealed рано или поздно забыли бы
	-- в одной из веток — например при отмене телепорта.
	-- ⚠️ ЗАКРЫВАЕМ СРАЗУ, КАК ЛОББИ СОЗДАНО, а не на отсчёте.
	-- Сначала я запирал зону только на countdown, чтобы к набору можно было
	-- подойти. По факту важнее другое: состав пати фиксируется в момент выбора
	-- размера, и выйти из зоны после этого нельзя.
	--[[ ⚠️ ЗАПИРАЕМ И НА ВРЕМЯ ВЫБОРА РАЗМЕРА, А НЕ ТОЛЬКО ПОД СОБРАННУЮ ПАТИ.
	     Пока владелец выбирает, сколько мест, зона уже занята им: чужому там
	     делать нечего, а через секунду его всё равно вытолкнет создание пати.
	     Проще не пускать сразу. Выйти это никому не мешает — борт односторонний
	     (см. группы столкновений выше). ]]
	if not skipSeal then
		setSealed(pad, zoneLocked(pad))
	end

	-- ⚠️ СВОБОДНА ЗОНА ИЛИ НЕТ — ОТДАЁМ АТРИБУТОМ.
	-- Клиенту это нужно, чтобы вести к ней стрелку, а гонять ради одного
	-- логического значения свой ремоут незачем: атрибуты реплицируются сами и
	-- переживают доезд игрока позже события.
	local zone = zoneOf[pad]
	if zone then zone:SetAttribute("Free", not lobby.active) end
end

-- Create billboards for all pads
for _, pad in lobbyPads do
	createBillboard(pad)
	updateBillboard(pad)
end

-- ─── Helpers ───
local function findPadForPlayer(player)
	for _, pad in lobbyPads do
		local lobby = lobbies[pad]
		if lobby then
			for _, p in lobby.players do
				if p == player then return pad end
			end
		end
	end
	return nil
end

local function isPlayerInAnyLobby(player)
	return findPadForPlayer(player) ~= nil
end

local function getNearestPad(player)
	local char = player.Character
	if not char then return nil end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return nil end

	local closest, closestDist = nil, math.huge
	for _, pad in lobbyPads do
		local dist = (hrp.Position - pad.Position).Magnitude
		if dist < closestDist then
			closest = pad
			closestDist = dist
		end
	end
	if closestDist <= PAD_RANGE then
		return closest
	end
	return nil
end

--[[ ⚠️ ПРОВЕРЯЕМ КОНТУР ЗОНЫ, А НЕ РАССТОЯНИЕ ДО ТОЧКИ.
     Зоны прямоугольные, разного размера и повёрнуты кто как: любой радиус
     будет либо выпускать игрока за борт, либо держать в пати того, кто уже
     ушёл. Сам контур строит общий с клиентом модуль LobbyZone — по аттачментам
     светящейся рамки, то есть ровно по той линии, которую видит игрок.
     Раньше здесь мерили border:GetBoundingBox(): по логу это давало 12.6×11.6
     студов при заметно меньшей рамке, да ещё и без учёта её поворота — отсюда
     «стою далеко, а меня считает». ]]

--[[ ⚠️ ВОЙТИ И ВЫЙТИ — РАЗНЫЕ ГРАНИЦЫ, И ЭТО НЕ ПРИДИРКА.
     Одна общая граница означала бы, что игрок, сошедший с рамки, ещё столько же
     студов числится в пати: отсчёт идёт, место занято, игра запускается — а
     человек уже бегает по лобби. Опустить её до нуля тоже нельзя: персонажа
     качает на кромке, и пати рассыпалась бы от каждого шага на месте.
     Поэтому вход почти без запаса, а выход — студом с небольшим позже. Разные
     пороги на вход и выход это гистерезис, он и убирает дребезг на кромке.
     Полтора студа, а затем 1.2 стояли, пока рамка мерилась приблизительно; по
     точному контуру такой запас — это почти шаг снаружи, за который игрок ещё
     числится в пати. 0.8 оставляет гистерезис в 0.4 студа: стоящего на месте
     персонажа так не качает. ]]
local ZONE_EXIT_MARGIN_XZ = 0.8

--[[ ⚠️ ЗАПАСЫ СТАЛИ МАЛЕНЬКИМИ ПОСЛЕ ПЕРЕХОДА НА АТТАЧМЕНТЫ, И ОДНО ИЗ ДРУГОГО.
     Прежние шесть, а потом полтора студа компенсировали кривую мерку: коробка
     модели Border была больше самой рамки, и запас поверх неё уводил границу
     совсем далеко. Теперь контур точный, и запас нужен только на полшага:
     HumanoidRootPart — это центр тела, а «стоять в рамке» игрок понимает как
     «ноги внутри». ]]
local ZONE_ENTER_MARGIN_XZ = 0.4
local ZONE_MARGIN_XZ = ZONE_ENTER_MARGIN_XZ   -- когда запас не назвали явно

local function zoneShape(pad)
	if not LobbyZone then return nil end
	local zone = zoneOf[pad]
	local shape = LobbyZone.shapeOf(zone, pad)
	if shape and not shape.exact then
		--[[ Аттачментов не нашлось — считаем по запасному контуру и говорим об
		     этом вслух: «окно открывается не там» иначе неотличимо от «рамку не
		     нашли». Ключ по имени зоны, чтобы жаловаться раз за сессию. ]]
		warnOnce("zoneshape_" .. tostring(zone and zone.Name or pad.Name),
			("зона %s меряется по %s — аттачментов рамки не нашлось")
				:format(zone and zone.Name or "?", shape.from))
	end
	return shape
end

-- Насколько игрок вышел за рамку: больше нуля — снаружи, столько студов.
local function zoneOffset(player, pad)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (hrp and pad and pad.Parent) then return nil end
	local shape = zoneShape(pad)
	if not shape then return nil end
	return LobbyZone.offset(shape, hrp.Position)
end

local FALLBACK_MARGIN_Y = 30   -- тот же запас по высоте, что и в модуле

local function isInsideZone(player, pad, margin)
	local m = margin or ZONE_MARGIN_XZ

	-- модуля нет — считаем по коробке детали зоны (см. оговорку у require)
	if not LobbyZone then
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if not (hrp and pad and pad.Parent) then return false end
		local rel = pad.CFrame:PointToObjectSpace(hrp.Position)
		local half = pad.Size * 0.5
		return math.abs(rel.X) <= half.X + m
			and math.abs(rel.Z) <= half.Z + m
			and math.abs(rel.Y) <= half.Y + FALLBACK_MARGIN_Y
	end

	local out, dy = zoneOffset(player, pad)
	if not out then return false end
	return out <= m and dy <= LobbyZone.MARGIN_Y
end

-- Занята ли зона для ЭТОГО игрока: чужой пати или чужим выбором размера.
local function zoneTakenFor(pad, player)
	local lobby = lobbies[pad]
	if lobby and lobby.active then return true end
	local holder = claimedBy[pad]
	return holder ~= nil and holder ~= player and holder.Parent ~= nil
end

local function releaseClaim(pad, player)
	if player and claimedBy[pad] ~= player then return false end
	claimedBy[pad] = nil
	claimedAt[pad] = nil
	return true
end

--[[ ⚠️ ОТБРАСЫВАЕМ СКОРОСТЬЮ, А НЕ ПЕРЕСТАНОВКОЙ.
     Поставить персонажа рядом было бы проще, но выглядит это как рывок кадра.
     Здесь честный толчок: задаём скорость от центра зоны наружу и вверх, дальше
     игрока несёт физика — и он приземляется сам, как после взрыва.
     Направление берём от центра к игроку: встань он ровно в центре, вектор
     схлопнулся бы в ноль и толкать было бы некуда — на этот случай запасная
     сторона. ]]
local BLAST_OUT = 70   -- в стороны
local BLAST_UP  = 45   -- вверх

local function blastOut(player, pad)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (hrp and pad and pad.Parent) then return end

	--[[ ⚠️ ИЗ ЦЕНТРА ЗОНЫ ТОЛКАЕМ К БЛИЖАЙШЕМУ КРАЮ, А НЕ «КУДА-НИБУДЬ».
	     Направление «от центра к игроку» верно, пока игрок не СТОИТ в центре, —
	     а после кнопки ИГРАТЬ сервер ставит его ровно туда, и вектор схлопывается
	     в ноль. Прежний запасной путь брал LookVector зоны: у повёрнутой в Studio
	     модели он может смотреть вверх, горизонтальная часть тогда почти ноль, и
	     дело кончалось грубым «толкаем по X».
	     Считаем в осях самой плиты, какая грань ближе, и выходим через неё —
	     тогда игрок вылетает наружу, а не вдоль зоны. ]]
	local rel = pad.CFrame:PointToObjectSpace(hrp.Position)
	local half = pad.Size * 0.5
	local dir
	if math.abs(rel.X) > 0.5 or math.abs(rel.Z) > 0.5 then
		dir = Vector3.new(hrp.Position.X - pad.Position.X, 0, hrp.Position.Z - pad.Position.Z)
	else
		--[[ ⚠️ ЗАПАСНОЕ НАПРАВЛЕНИЕ БЕРЁМ У ИГРОКА, А НЕ У ЗОНЫ.
		     Считать «ближайшую грань» в осях плиты можно лишь пока плита стоит
		     ровно. У повёрнутой модели (в этом проекте такое уже было с плотом)
		     горизонталь попадает в локальный Y, обе «стороны» оказываются
		     вертикальными, и после обнуления высоты остаётся ноль — то есть
		     всегда один и тот же толчок по мировому X.
		     Направление взгляда персонажа от поворота зоны не зависит: толкаем
		     спиной вперёд, как отдачей. ]]
		local look = hrp.CFrame.LookVector
		dir = Vector3.new(-look.X, 0, -look.Z)
	end
	dir = Vector3.new(dir.X, 0, dir.Z)
	dir = (dir.Magnitude > 0.05) and dir.Unit or Vector3.new(1, 0, 0)

	local hum = char:FindFirstChildWhichIsA("Humanoid")
	if hum then hum:ChangeState(Enum.HumanoidStateType.Freefall) end
	hrp.AssemblyLinearVelocity = dir * BLAST_OUT + Vector3.new(0, BLAST_UP, 0)
end

-- skipSeal пробрасывается в табло: см. комментарий у updateBillboard
local function broadcastLobbyState(pad, skipSeal)
	local lobby = lobbies[pad]
	if not lobby then return end

	local playerNames = {}
	for _, p in lobby.players do
		table.insert(playerNames, p.Name)
	end

	local state = {
		active = lobby.active,
		maxPlayers = lobby.maxPlayers,
		playerCount = #lobby.players,
		playerNames = playerNames,
		countdown = lobby.countdown,
		ownerName = lobby.owner and lobby.owner.Name or nil,
		teleporting = lobby.teleporting,
		isSavePad = savePads[pad] or false,
	}

	-- Send to all players in the lobby
	for _, p in lobby.players do
		lobbyEvent:FireClient(p, "lobbyState", pad, state)
	end

	updateBillboard(pad, skipSeal)
end

local function removePlayerFromLobby(player, pad)
	local lobby = lobbies[pad]
	if not lobby then return end

	local idx = table.find(lobby.players, player)
	if not idx then return end
	table.remove(lobby.players, idx)

	lobbyEvent:FireClient(player, "leftLobby")

	-- ⚠️ ВЫШЕЛ КТО УГОДНО — ОТСЧЁТ БОЛЬШЕ НЕ ОБОСНОВАН.
	-- Поток отсчёта проверит это и сам, но лишняя секунда «9s» на табло у
	-- распавшейся пати выглядит как обещание, которое никто не выполнит.
	-- ⚠️ Ожидание набора обнулять НЕЛЬЗЯ: ноль здесь означает «время вышло»,
	-- и поток ожидания тут же увёз бы оставшихся вместо того, чтобы ждать.
	if not lobby.waiting
		and lobby.active and #lobby.players < (lobby.maxPlayers or 1) then
		lobby.countdown = 0
	end

	--[[ ⚠️ СОСТОЯНИЕ РАССЫЛАЕМ ДО РОСПУСКА, А НЕ ПОСЛЕ.
	     initLobby не чистит таблицу, а кладёт в lobbies[pad] НОВУЮ, пустую.
	     Рассылка после него шла уже по пустому списку игроков — то есть никому:
	     оставшиеся узнавали о распаде только по leftLobby, а состав на экране
	     чинился лишь следующим событием. Порядок теперь такой: сначала всем
	     новое состояние, потом роспуск, потом табло. ]]
	broadcastLobbyState(pad)

	-- If owner left, disband
	local threadToCancel = nil
	if player == lobby.owner then
		-- Notify remaining players
		for _, p in lobby.players do
			lobbyEvent:FireClient(p, "leftLobby")
		end
		threadToCancel = lobby.countdownThread
		lobby.countdownThread = nil
		initLobby(pad)
	end

	updateBillboard(pad)

	--[[ ⚠️ ПОТОК ОТСЧЁТА ГАСИМ ПОСЛЕДНИМ ДЕЙСТВИЕМ, И ЭТО НЕ ПРИДИРКА.
	     Эту функцию зовёт в том числе САМ поток отсчёта — он сверяет состав
	     перед стартом. task.cancel в середине означал, что поток убивает себя
	     на полуслове: всё, что стоит ниже, уже не выполнялось — ни роспуск
	     зоны, ни обновление табло. Зона оставалась занятой пати, у которой нет
	     ни владельца, ни игроков, и освободить её было нечем. ]]
	--[[ ⚠️ СЕБЯ ОТМЕНИТЬ НЕЛЬЗЯ, А МЁРТВОГО — НЕЗАЧЕМ.
	     task.cancel на текущем потоке бросает «cannot cancel thread», и эта
	     ошибка улетала наружу, обрывая вызывающий код на полуслове (в логе —
	     LobbyServer:788 из removePlayerFromLobby). Случай штатный: эту функцию
	     зовёт в том числе сам поток отсчёта, а он и так завершится, потому что
	     после возврата сверяет состав. Гасим только ЧУЖОЙ живой поток и молча
	     переживаем отказ, если он успел закончиться сам. ]]
	if threadToCancel
		and threadToCancel ~= coroutine.running()
		and coroutine.status(threadToCancel) ~= "dead" then
		pcall(task.cancel, threadToCancel)
	end
end

-- ─── Access mode + active slot of a raft owner ───
-- Приоритет — атрибуты игрока (их ставит SaveMenuService мгновенно,
-- всегда актуальны). Если игрок не открывал меню сохранений — читаем
-- базу один раз (кэш на сессию). Объявлено ДО startCountdown, чтобы
-- телепорт-замыкание захватило локаль, а не nil-глобал.
local ownerInfoCache = {} -- [userId] = { access, activeSlot } (только фолбэк из базы)
local function getOwnerInfo(owner)
	-- owner — объект Player (владелец лобби)
	local attrAccess = owner:GetAttribute(RaftShared.ATTR_ACCESS)
	local attrSlot = owner:GetAttribute(RaftShared.ATTR_SLOT)
	if attrAccess ~= nil then
		return {
			access = RaftShared.normalizeAccess(attrAccess),
			activeSlot = math.clamp(math.floor(tonumber(attrSlot) or 1), 1, RaftShared.MAX_SLOTS),
		}
	end

	local userId = owner.UserId
	if ownerInfoCache[userId] then return ownerInfoCache[userId] end
	local info = { access = RaftShared.ACCESS_EVERYONE, activeSlot = 1 }
	if raftStore then
		local ok, raw = pcall(function()
			return raftStore:GetAsync(RaftShared.indexKey(userId))
		end)
		if ok and type(raw) == "table" then
			local idx = RaftShared.normalizeIndex(raw)
			info.access = idx.access
			info.activeSlot = idx.activeSlot
		end
	end
	ownerInfoCache[userId] = info
	return info
end

-- пускать ли игрока в лобби владельца при текущем режиме доступа.
-- Вся логика режимов живёт в RaftSaveShared.allowsJoin: добавление
-- режима не должно требовать правок в каждом месте проверки.
local function ownerAllows(owner, access, joiner)
	return RaftShared.allowsJoin(access, owner, joiner.UserId)
end

-- ⚠️ Объявлены ДО startCountdown: он зовёт обе, а в Lua имя, объявленное
-- ниже по файлу, внутри функции выше — молчаливый nil.
local startWaitTimer
local expireGathering

--[[ ⚠️ ДВА РАЗНЫХ ОТСЧЁТА В ОДНОЙ ФУНКЦИИ, И ОТЛИЧАЕТ ИХ ФЛАГ waiting.
     Первый — короткий, по собранной пати: если состав распался, его надо
     отменить (ниже так и сделано). Второй — ожидание набора: там неполный
     состав это норма, ради него всё и затевалось, и та же проверка убивала
     бы таймер сразу после запуска.
     Флаг живёт в самой пати, а не в переменной потока: его читают и
     removePlayerFromLobby, и табло. ]]
-- Some platform failures arrive after TeleportAsync has returned.
TeleportService.TeleportInitFailed:Connect(function(player, _, message, placeId)
	if placeId ~= OCEAN_PLACE_ID or player.Parent ~= Players then return end
	prepareEvent:FireClient(player, "cancel")
	lobbyEvent:FireClient(player, "teleportFailed", message)
	for pad, lobby in pairs(lobbies) do
		if lobby.teleporting and table.find(lobby.players, player) then
			lobby.teleporting = false
			lobby.countdown = 0
			broadcastLobbyState(pad)
			break
		end
	end
end)

local function startCountdown(pad, seconds, waiting)
	local lobby = lobbies[pad]
	if not lobby or lobby.teleporting then return end
	lobby.waiting = waiting == true

	-- Cancel existing countdown
	if lobby.countdownThread then
		task.cancel(lobby.countdownThread)
		lobby.countdownThread = nil
	end

	if not waiting and lobby.owner then
		-- The final access check still rereads current owner attributes.
		task.spawn(getOwnerInfo, lobby.owner)
	end
	lobby.countdown = seconds or COUNTDOWN_TIME
	broadcastLobbyState(pad)

	lobby.countdownThread = task.spawn(function()
		while lobby.countdown > 0 and lobby.active and not lobby.teleporting do
			task.wait(1)

			--[[ ⚠️ РАСПАВШИЙСЯ СОСТАВ ОСТАНАВЛИВАЕТ ОТСЧЁТ.
			     Отсчёт запускается по заполнению, но кто-то может выйти уже
			     после этого — и тогда он добегал до нуля с неполной пати, а
			     уезжал оставшийся один. Ровно это и видели: «зашёл-вышел
			     несколько раз, и запустило одного».
			     Возвращаем ожидание: обнуляем счётчик и выходим из потока.
			     Заполнится снова — отсчёт запустит joinExistingLobby. ]]
			if not lobby.waiting
				and lobby.active and #lobby.players < (lobby.maxPlayers or 1) then
				lobby.countdown = 0
				lobby.countdownThread = nil
				broadcastLobbyState(pad)
				--[[ ⚠️ ВОЗВРАЩАЕМСЯ В ОЖИДАНИЕ, А НЕ ЗАВИСАЕМ.
				     Пати распалась в последние секунды — раньше поток просто
				     выходил, и лобби оставалось без единого таймера: заполнится
				     снова или нет, теперь зависело только от чужой доброй воли.
				     Срок набора при этом НЕ продлевается: startWaitTimer берёт
				     остаток от waitUntil. ]]
				if lobby.active and startWaitTimer then startWaitTimer(pad) end
				return
			end

			lobby.countdown = lobby.countdown - 1
			broadcastLobbyState(pad)
		end

		--[[ ⚠️ ВЫШЛО ВРЕМЯ НАБОРА — РАСПУСКАЕМ, А НЕ ВЕЗЁМ НЕПОЛНУЮ ПАТИ.
		     Ниже идёт обычный хвост отсчёта, который увозит группу в океан. Для
		     ожидания он не годится: пати так и не собралась, и уезжать ей рано.
		     Вместо этого выносим всех на точку выхода и освобождаем плиту.
		     Проверка на неполный состав не лишняя: пати могла заполниться в тот
		     же кадр, и тогда правильный ответ — как раз обычный хвост. ]]
		if lobby.waiting and lobby.active and not lobby.teleporting
			and #lobby.players < (lobby.maxPlayers or 1) then
			expireGathering(pad)
			return
		end

		--[[ ⚠️ ПЕРЕД САМЫМ СТАРТОМ ПЕРЕСЧИТЫВАЕМ, КТО ЕЩЁ В ЗОНЕ.
		     Дозор выхода ходит пять раз в секунду, и последняя секунда отсчёта
		     всё равно оставляет щель: шаг в сторону ровно в этот момент — и
		     игра стартует с человеком, которого на плите уже нет. Здесь щели
		     нет: список сверяется в ту же секунду, в какую уезжает группа.
		     Никого не осталось — отсчёт отменяем, а не везём пустую пати. ]]
		if lobby.active and not lobby.teleporting then
			local stillHere = {}
			for _, p in lobby.players do table.insert(stillHere, p) end
			for _, p in stillHere do
				if not isInsideZone(p, pad, ZONE_EXIT_MARGIN_XZ) then
					removePlayerFromLobby(p, pad)
				end
			end
		end

		if lobby.active and not lobby.teleporting and #lobby.players > 0 then
			-- Teleport all players
			lobby.teleporting = true
			broadcastLobbyState(pad)

			-- режим доступа + активный слот владельца (из меню сохранений)
			local ownerInfo = getOwnerInfo(lobby.owner)

			-- доступ "только друзья": на момент запуска отсеиваем тех, кто
			-- перестал (или не был) другом владельца — например, вошёл в
			-- лобби до переключения владельца на "друзья"
			local playersToTeleport, rejected = {}, {}
			for _, p in lobby.players do
				if ownerAllows(lobby.owner, ownerInfo.access, p) then
					table.insert(playersToTeleport, p)
				else
					lobbyEvent:FireClient(p, "notFriend")
					lobbyEvent:FireClient(p, "leftLobby")
					table.insert(rejected, p)
				end
			end

			--[[ ⚠️ ОТСЕЯННОГО УБИРАЕМ И ИЗ СОСТАВА, А НЕ ТОЛЬКО С ЕГО ЭКРАНА.
			     Ему уходило leftLobby, клиент закрывал пати — а в lobby.players
			     он оставался. Дальше расхождение жило само по себе: на табло он
			     считался, сторож выхода проверял его как участника, а сам игрок
			     был уверен, что вышел. Список правим после обхода: менять его
			     во время цикла нельзя. ]]
			for _, p in rejected do
				local idx = table.find(lobby.players, p)
				if idx then table.remove(lobby.players, idx) end
			end
			if #rejected > 0 then broadcastLobbyState(pad) end

			if #playersToTeleport == 0 then
				lobby.teleporting = false
				lobby.countdown = 0
				broadcastLobbyState(pad)
				return
			end

			-- Play the iris while Roblox allocates the reserved server.
			for _, p in playersToTeleport do
				prepareEvent:FireClient(p)
			end

			local success, err = pcall(function()
				local teleportOptions = Instance.new("TeleportOptions")

				local teleportData = {}

				-- Always pass the lobby owner so only they get raft saves
				teleportData.raftOwnerId = lobby.owner.UserId
				teleportData.playerCount = #playersToTeleport -- RoomLock: после проверки доступа
				teleportData.accessMode = ownerInfo.access
				teleportData.saveSlot = ownerInfo.activeSlot

				if savePads[pad] and lobby.owner then
					-- Save pad: load the lobby owner's saved raft for everyone
					teleportData.loadSave = true
					teleportData.saveOwnerId = lobby.owner.UserId
				else
					-- Normal pad: check if any player wants to load their save
					--[[ ⚠️ ЕСЛИ ГРУЗИМ СЕЙВ — СКАЗАТЬ ОКЕАНУ, ЧЕЙ ИМЕННО ПЛОТ.
					     Метка loadSave отвечает только на вопрос «поднимать ли
					     сохранённый плот», но не на вопрос «чей». Без saveOwnerId
					     океан считает владельцем сейва КАЖДОГО приехавшего
					     (RaftSaveSystem: isOwner = not saveOwnerId), и первый
					     зашедший поднимает СВОЙ плот — в компании это означало бы,
					     что вместо плота хозяина встаёт плот случайного гостя.
					     Владелец пати он же и владелец сейва: слот берётся из его
					     атрибута строкой выше (ownerInfo.activeSlot). ]]
					local anyLoadSave = false
					for _, p in playersToTeleport do
						if playerLoadSave[p] then
							anyLoadSave = true
							break
						end
					end
					teleportData.loadSave = anyLoadSave
					if anyLoadSave then
						teleportData.saveOwnerId = lobby.owner.UserId
					end
				end

				teleportData.playerCount = #playersToTeleport
				teleportOptions:SetTeleportData(teleportData)
				setOceanDestination(teleportOptions)
				TeleportService:TeleportAsync(OCEAN_PLACE_ID, playersToTeleport, teleportOptions)
			end)

			if not success then
				warn("Teleport failed: " .. tostring(err))
				lobby.teleporting = false
				lobby.countdown = 0
				for _, p in lobby.players do
					-- ⚠️ ШТОРКУ СНИМАЕМ ОБЯЗАТЕЛЬНО. Она закрывает экран в расчёте
					-- на то, что игрока сейчас заберут с этого сервера; не уехали —
					-- и без отмены он остался бы перед чёрным кругом до перезахода.
					prepareEvent:FireClient(p, "cancel")
					lobbyEvent:FireClient(p, "teleportFailed", tostring(err))
				end
				broadcastLobbyState(pad)
			end
		end
	end)
end

--[[ Запуск (или перезапуск) ожидания набора. Отдельная функция, потому что
     зовётся из трёх мест: создание пати, распад собранной пати и вход
     игрока, который пати не дособрал. ]]
startWaitTimer = function(pad)
	local lobby = lobbies[pad]
	if not lobby or not lobby.active or lobby.teleporting then return end
	if not lobby.waitUntil then lobby.waitUntil = os.clock() + WAIT_TIME end
	-- секунду минимум: ноль означал бы «отсчёта нет» и таймер не запустился бы
	local left = math.max(1, math.ceil(lobby.waitUntil - os.clock()))
	startCountdown(pad, left, true)
end

-- ─── Check if player has a saved raft ───
local function checkPlayerSave(player)
	if not raftStore then
		warn("[Lobby] No DataStore, skipping save check for " .. player.Name)
		return false
	end
	local userId = player.UserId

	-- любой занятый слот в индексе = сейв есть; возвращаем активный слот
	local okIdx, rawIdx = pcall(function()
		return raftStore:GetAsync(RaftShared.indexKey(userId))
	end)
	if okIdx and type(rawIdx) == "table" then
		local idx = RaftShared.normalizeIndex(rawIdx)
		for i = 1, RaftShared.MAX_SLOTS do
			if idx.slots[i] then
				print("[Lobby] FOUND save (индекс) for " .. player.Name .. ", активный слот " .. idx.activeSlot)
				return true, idx.activeSlot
			end
		end
	end

	-- совместимость: старый сейв под слотом 1 без записи в индексе
	local success, data = pcall(function()
		return raftStore:GetAsync(RaftShared.slotKey(userId, 1))
	end)
	if success and type(data) == "table" and data.raft then
		print("[Lobby] FOUND legacy save for " .. player.Name)
		return true, 1
	elseif not success then
		warn("[Lobby] DataStore read error: " .. tostring(data))
	else
		print("[Lobby] No save found for " .. player.Name)
	end
	return false, nil
end

-- ─── Auto-check save on join ───
-- СТАРЫЙ авто-промпт «Continue?» ОТКЛЮЧЁН: загрузка сохранений теперь
-- идёт через меню «МОЙ ПЛОТ» на падах SaveGame (SaveMenuService),
-- поэтому «saveFound» больше не шлём, чтобы не всплывало старое окно.
local function checkAndNotifyPlayer(player)
	-- намеренно ничего не делаем (см. комментарий выше)
end

Players.PlayerAdded:Connect(function(player)
	print("[Lobby] PlayerAdded: " .. player.Name)
	checkAndNotifyPlayer(player)
end)

-- Also check for players already in game (in case script loads late)
for _, player in Players:GetPlayers() do
	print("[Lobby] Existing player found: " .. player.Name)
	checkAndNotifyPlayer(player)
end

-- ─── Events ───
--[[ ⚠️ ВХОД В УЖЕ СОБРАННУЮ ПАТИ — ОДНА ФУНКЦИЯ НА ДВА ПУТИ.
     Раньше эта логика жила только в ветке joinLobby, то есть срабатывала лишь
     после нажатия кнопки «Join» в отдельном окне. Окно это лишнее: игрок и так
     пришёл ногами в зону, где идёт набор, — само это действие и есть согласие.
     Теперь тем же кодом пользуется касание плиты, а ветка сообщения осталась
     для совместимости: старый клиент, если такой где-то ещё живёт, ничего не
     заметит.
     Возвращает причину отказа строкой — вызывающему решать, показывать её
     игроку или промолчать. ]]
--[[ ⚠️ ЗАЧИСЛЕНИЕ ЖДЁТ ВНУТРИ СЕБЯ — ОТСЮДА И БЫЛО «3/2».
     Проверка доступа лезет в базу за настройками владельца (GetAsync) и в
     сервис друзей: оба вызова ЖДУТ. Дозор ходит пять раз в секунду, и пока
     первый проход висел на ожидании, второй видел игрока всё ещё не в составе,
     проходил те же проверки и тоже доходил до вставки — один человек попадал в
     список дважды, счётчик показывал 3 из 2.
     Лечится двумя вещами сразу: защёлкой на время ожидания и ПОВТОРНОЙ
     проверкой состава после него. Одной защёлки мало — состав мог измениться
     и не из-за нас. ]]
local joining = {}
local exitDebugAt = {}   -- [зона+игрок] = когда печатали диагностику выхода

-- [player] = os.clock() последнего добровольного выхода. Столько секунд его не
-- зачисляют обратно, даже если он всё ещё стоит в зоне.
local leftAt = {}
--[[ ⚠️ ЧЕТЫРЕ СЕКУНДЫ БЫЛО СЛИШКОМ МНОГО.
     Кулдаун нужен ровно для одного: чтобы дозор не зачислил вышедшего обратно
     в тот же миг. Пока выход был плавным (растворение персонажа), запас имел
     смысл; теперь перенос мгновенный, и человек оказывается вне рамки за один
     кадр. Лишние секунды при этом стоили дорого: клиент разблокирует окно через
     LEAVE_BLOCK = 1.5 с, и в разрыве между полутора и четырьмя секундами игрок
     видит окно, а сервер его ещё не зачисляет — это и читается как «нажал, а
     ничего не происходит». Двух секунд хватает на перенос с запасом. ]]
local REJOIN_COOLDOWN = 2

--[[ ⚠️ ВЫШЕДШЕГО ПЕРЕНОСИМ НА ОБЩИЙ ПАРТ, А НЕ ТОЛКАЕМ.
     Толчок выглядел живее, но у него нет цели: куда именно улетит человек,
     зависит от того, где он стоял, и иногда он оставался у самой рамки — и
     сразу же считался вошедшим обратно.
     Точку ищем по имени Trigger рядом с зонами (сперва в папке, где лежат сами
     зоны, потом по всему миру): она одна на лобби и известна заранее.
     Не нашли — остаётся прежний толчок, чтобы выход всё равно уводил из зоны. ]]
local exitSpotCache = {}       -- [pad] = деталь точки выхода
local exitSpotMissAt = {}      -- [pad] = когда искали и не нашли

--[[ ⚠️ ИМЁН У ТОЧКИ ВЫХОДА НЕСКОЛЬКО, И ЭТО НЕ ПЕРЕСТРАХОВКА.
     Просили «на Trigger», но рядом с зонами в этом лобби лежат ещё Target и
     LobbyPos — те самые, к которым раньше вела дорожка. Какая деталь есть в
     конкретном месте, по коду не узнать, а промолчавший поиск выглядит как
     «кнопка не работает». Перебираем по порядку и раз в сессию пишем в лог,
     что именно нашли: если это не та деталь, будет видно сразу. ]]
local EXIT_NAMES = { "Trigger", "Target", "LobbyPos" }

--[[ ⚠️ ТОЧКА ВЫХОДА НЕ ДОЛЖНА ЛЕЖАТЬ ВНУТРИ ЗОНЫ, И ЭТО НЕ ТЕОРИЯ.
     Ищем деталь с именем Trigger, а «Trigger» — это ещё и одно из имён самой
     детали-триггера зоны (TRIGGER_NAMES выше). Рекурсивный поиск идёт по папке
     со ВСЕМИ зонами, поэтому он мог с чистой совестью вернуть плиту соседней
     зоны. Тогда выход переносил игрока не наружу, а в другую зону: дозор через
     пару секунд зачислял его в тамошнюю пати, счёт на табло откатывался назад —
     и со стороны это ровно «баннер обновляется с задержкой».
     Проверяем кандидата тем же контуром, которым считаем всё остальное. ]]
local function insideAnyZone(pos)
	for _, p in lobbyPads do
		local shape = zoneShape(p)
		if shape and LobbyZone.contains(shape, pos, 1) then return true end
	end
	return false
end

local EXIT_MISS_RETRY = 10   -- как часто повторять поиск, если не нашли

local function exitSpot(pad)
	local hit = exitSpotCache[pad]
	if hit and hit.Parent then return hit end

	--[[ ⚠️ НЕУДАЧУ ТОЖЕ ЗАПОМИНАЕМ, ХОТЬ И НЕНАДОЛГО.
	     Каждый промах — это до шести рекурсивных обходов по всему Workspace, и
	     платятся они прямо в обработчике нажатия. Деталь может доехать позже
	     (карта грузится не мгновенно), поэтому не «никогда больше», а раз в
	     десять секунд. ]]
	if os.clock() - (exitSpotMissAt[pad] or -math.huge) < EXIT_MISS_RETRY then
		return nil
	end

	local zone = zoneOf[pad]
	local holder = zone and zone.Parent
	for _, name in ipairs(EXIT_NAMES) do
		local spot = (holder and holder:FindFirstChild(name, true))
			-- ⚠️ workspace со строчной: голого Workspace в Luau нет, и эта строка
			-- падала бы прямо в поиске точки выхода
			or workspace:FindFirstChild(name, true)
		if spot and spot:IsA("BasePart") and not insideAnyZone(spot.Position) then
			exitSpotCache[pad] = spot
			print(("[Lobby] точка выхода из зоны %s: %s")
				:format(zone and zone.Name or pad.Name, spot:GetFullName()))
			return spot
		end
	end

	exitSpotMissAt[pad] = os.clock()
	warnOnce("exitspot", "ни одной детали " .. table.concat(EXIT_NAMES, "/")
		.. " ВНЕ зон не нашлось — выходящего просто вытолкнет")
	return nil
end

--[[ ⚠️ ПЕРЕНОС БЕЗ ЭФФЕКТА ЧИТАЕТСЯ КАК СБОЙ, А НЕ КАК ТЕЛЕПОРТ.
     Игрок мгновенно оказывается в другом месте: без вспышки и звука это
     выглядит рывком картинки. Ставим короткий всплеск в ОБЕИХ точках — откуда
     исчез и где появился, — и звук в точке появления.
     Всё это обычные детали в Workspace: их видят все игроки, а не только тот,
     кого перенесли, — иначе со стороны человек просто телепортируется рывком.
     Детали самоуничтожаются: узел живёт ровно столько, сколько длится всплеск. ]]
--[[ ⚠️ ПЕРЕНОС МГНОВЕННЫЙ, А ДЫМ РИСУЮТ КЛИЕНТЫ.
     Я делал растворение персонажа: прозрачность туда-обратно и пауза между
     ними. Просили не этого — от паузы перенос читался как задержка, а «поехавшая»
     прозрачность выглядела дефектом. Теперь PivotTo происходит сразу, а всё
     зрелище — это клуб дыма в точке появления.

     ⚠️ ЭФФЕКТ СТРОИТ КЛИЕНТ, А НЕ СЕРВЕР.
     Серверный ParticleEmitter должен ещё доехать до каждого клиента вместе со
     своей деталью, и на коротком всплеске это заметно: у меня он не появлялся
     вовсе. В меню классов тот же дым рисуется локально и работает — значит и
     здесь надо так же. Сервер только говорит «покажите дым вот тут». ]]
local TELEPORT_SOUND_ID = ""   -- ⚠️ id «вжуха»: пусто = тишина

local function sendToExit(player, pad)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return false end
	local spot = exitSpot(pad)
	if not spot then return false end
	-- от НИЖНЕЙ грани плюс рост: иначе игрок окажется внутри детали или над ней
	local floor = spot.Position.Y - spot.Size.Y / 2
	local to = Vector3.new(spot.Position.X, floor + 3.5, spot.Position.Z)

	char:PivotTo(CFrame.new(to))
	-- всем клиентам: дым в точке появления (см. разбор выше, почему не серверный)
	lobbyEvent:FireAllClients("teleportFX", to, TELEPORT_SOUND_ID)
	print(("[Lobby] %s перенесён на точку выхода"):format(player.Name))
	return true
end

--[[ ⚠️ НАБОР НЕ СОСТОЯЛСЯ: ВСЕХ ИЗ ЗОНЫ — НА ТОЧКУ ВЫХОДА, ПЛИТУ — В СВОБОДНЫЕ.
     Зовётся из потока ожидания, когда WAIT_TIME истёк, а мест не хватило.
     Порядок важен: сперва гасим пати (initLobby кладёт в lobbies[pad] новую
     пустую таблицу), и только потом переносим людей. Наоборот — и дозор
     выхода увидел бы участников пати за пределами зоны и вернул бы их
     обратно, а табло секунду показывало бы состав, которого уже нет.
     Право проходить сквозь борт снимаем каждому: оно даётся вместе с местом
     в пати, а места больше нет. ]]
expireGathering = function(pad)
	local lobby = lobbies[pad]
	if not lobby or not lobby.active then return end

	local leaving = {}
	for _, p in lobby.players do table.insert(leaving, p) end

	lobby.countdown = 0
	lobby.countdownThread = nil
	lobby.waiting = false
	initLobby(pad)

	for _, p in leaving do
		lobbyEvent:FireClient(p, "leftLobby")
		applyCharGroup(p, false)
		-- blastOut — запасной путь: точки выхода в месте может не оказаться,
		-- и тогда игрока просто выбрасывает импульсом наружу (как посторонних)
		if not sendToExit(p, pad) then blastOut(p, pad) end
	end

	updateBillboard(pad)
	print(("[Лобби] набор на %s не собрался за %d с — вынесено игроков: %d")
		:format((zoneOf[pad] and zoneOf[pad].Name) or pad.Name, WAIT_TIME, #leaving))
end

--[[ ⚠️ ОТКАЗ ПОМНИМ НЕСКОЛЬКО СЕКУНД, И ЭТО НЕ МИКРООПТИМИЗАЦИЯ.
     Дозор пробует зачислить всякого, кто стоит в зоне, пять раз в секунду. Если
     владелец пускает только друзей, каждая такая попытка — это отдельный запрос
     IsFriendsWith в веб, и ответ у всех будет один и тот же: нет. Пять запросов
     в секунду на игрока движок начинает придерживать, и ждать их приходится всё
     дольше. Спрашиваем раз в несколько секунд: за это время дружба не появится,
     а если появится — попытка повторится сама. ]]
local ACCESS_DENY_MEMORY = 5
local denyUntil = {}

local function joinExistingLobby(player, pad)
	if joining[player] then return false, "зачисление уже идёт" end
	local lobby = lobbies[pad]
	if not lobby or not lobby.active then return false, "нет пати" end
	local denyKey = lobby.owner and (player.UserId .. "_" .. lobby.owner.UserId) or nil
	if denyKey and os.clock() < (denyUntil[denyKey] or 0) then
		return false, "недавно отказано"
	end
	--[[ ⚠️ ПРОВЕРЯЕМ И ЭТО ЛОББИ ОТДЕЛЬНО, А НЕ ТОЛЬКО «В КАКОМ-ТО ЛИ ОН ПАТИ».
	     На экране уже видели «3/2»: состав перевалил за размер. Общая проверка
	     ищет игрока по ВСЕМ зонам и в теории покрывает этот случай, но она же и
	     самая хрупкая — стоит записи разъехаться, и человек попадает в список
	     дважды. Прямая проверка по этому лобби стоит один проход по списку и
	     закрывает вопрос окончательно. ]]
	for _, p in lobby.players do
		if p == player then return false, "уже здесь" end
	end
	if isPlayerInAnyLobby(player) then return false, "уже в пати" end
	if lobby.teleporting then return false, "уже уезжают" end
	if #lobby.players >= lobby.maxPlayers then return false, "мест нет" end

	-- доступ «друзья»/«никто»: пускаем только тех, кого разрешает владелец.
	-- ⚠️ ЗДЕСЬ ЖДЁМ — потому и защёлка вокруг.
	local allowed = true
	if lobby.owner then
		joining[player] = true
		local ok, res = pcall(function()
			return ownerAllows(lobby.owner, getOwnerInfo(lobby.owner).access, player)
		end)
		joining[player] = nil
		allowed = ok and res
	end
	if not allowed then
		if denyKey then denyUntil[denyKey] = os.clock() + ACCESS_DENY_MEMORY end
		return false, "notFriend"
	end

	--[[ ⚠️ ПЕРЕСЧЁТ ПОСЛЕ ОЖИДАНИЯ: за это время пати могла уехать, заполниться
	     или уже принять этого игрока другим проходом.

	     ⚠️ СРАВНИВАЕМ ТУ ЖЕ САМУЮ ТАБЛИЦУ, А НЕ ПРОСТО ЕЁ НАЛИЧИЕ.
	     Здесь стояло «lobbies[pad] and lobby.active», и это молча пропускало
	     худший случай. Роспуск пати (initLobby) не чистит таблицу, а кладёт в
	     lobbies[pad] НОВУЮ; старая остаётся жить в нашей локальной переменной
	     вместе с active = true. Проверка проходила, и игрок вставлялся в
	     осиротевший состав: клиент получал joinedLobby и рисовал ВЫЙТИ, а
	     сервер такого участника не видел вовсе — ни табло, ни сторож выхода,
	     ни кнопка выхода (все они смотрят lobbies[pad]). Человек оставался
	     «в пати» навсегда и где угодно на карте. ]]
	if lobbies[pad] ~= lobby or not lobby.active or lobby.teleporting then
		return false, "пати изменилась"
	end
	for _, p in lobby.players do
		if p == player then return false, "уже здесь" end
	end
	if #lobby.players >= lobby.maxPlayers then return false, "мест нет" end
	if not isInsideZone(player, pad, ZONE_ENTER_MARGIN_XZ) then return false, "вне зоны" end

	releaseClaim(pad, player)
	table.insert(lobby.players, player)
	--[[ ⚠️ ГРУППУ СТОЛКНОВЕНИЙ ДАЁМ СРАЗУ, НЕ ДОЖИДАЯСЬ ДОЗОРА.
	     Дозор ходит пять раз в секунду, и этой доли хватало, чтобы игрок успел
	     воткнуться в борт и лишь потом пройти — «толкает на миллисекунду».
	     Право проходить приходит вместе с местом в пати, а дозор остаётся
	     подстраховкой для респавнов и прочих случаев. ]]
	applyCharGroup(player, true)
	lobbyEvent:FireClient(player, "joinedLobby", pad)
	broadcastLobbyState(pad)

	-- Набрались раньше срока — не тянем остаток ожидания, стартуем коротко.
	if #lobby.players >= lobby.maxPlayers then
		startCountdown(pad, fullTimeFor(lobby))
	end
	return true
end

--[[ ⚠️ ВХОД В СВОБОДНУЮ ЗОНУ — ОТДЕЛЬНАЯ ФУНКЦИЯ, А НЕ ТОЛЬКО ВЕТКА КНОПКИ.
     Этот путь нужен двум местам: кнопке ИГРАТЬ и меню «МОЙ ПЛОТ», которое
     грузит сохранённый плот. Пока он жил внутри обработчика ремоута, второму
     месту оставалось только дублировать его целиком — а дублированный подбор
     зоны разошёлся бы с оригиналом в первый же правке.
     Возвращает true, если игрок поставлен в зону. ]]
local function goToFreeZone(player)
	-- ⚠️ ИГРАТЬ ВЕДЁТ В ЗОНУ, А НЕ ОТКРЫВАЕТ ОКНО НАПРЯМУЮ.
	-- Пати создаётся в конкретной зоне (createLobby ждёт pad), поэтому
	-- сперва ставим игрока в свободную, и уже оттуда идёт обычный путь —
	-- тот же, что и когда игрок пришёл в зону ногами.
	if isPlayerInAnyLobby(player) then return false end
	local char = player.Character
	if not (char and char:FindFirstChild("HumanoidRootPart")) then return false end

	local free
	for _, pad in lobbyPads do
		local lobby = lobbies[pad]
		-- зона, где кто-то уже выбирает размер, свободной не считается
		if lobby and not lobby.active and not zoneTakenFor(pad, player) then
			free = pad
			break
		end
	end

	--[[ ⚠️ СВОБОДНЫХ ЗОН НЕТ — ВСЁ РАВНО ВЕЗЁМ, ПРОСТО НЕ В ЗОНУ.
	     Раньше кнопка в этом случае только отвечала «мест нет» и оставляла
	     игрока там, где он стоял, — то есть на нажатие не происходило
	     ничего. Между тем ждать освобождения удобнее РЯДОМ с зонами: как
	     только чужая пати уедет, до плиты будет один шаг.
	     Точку сбора берём общую — деталь Target (или LobbyPos) в папке, где
	     лежат сами зоны. Она уже есть в лобби: к ней раньше вела дорожка со
	     стрелками. Нет её — не выдумываем место, а честно отвечаем «мест
	     нет», как и прежде. ]]
	if not free then
		local anyZone = zoneOf[lobbyPads[1]]
		local holder = anyZone and anyZone.Parent
		local spot = holder and (holder:FindFirstChild("Target", true)
			or holder:FindFirstChild("LobbyPos", true))
		if spot and spot:IsA("BasePart") then
			local floor = spot.Position.Y - spot.Size.Y / 2
			char:PivotTo(CFrame.new(
				Vector3.new(spot.Position.X, floor + 3.5, spot.Position.Z)))
			print(("[Lobby] %s: свободных зон нет — высадил у общей точки %s")
				:format(player.Name, spot:GetFullName()))
		else
			warn("[Lobby] свободных зон нет и общей точки (Target/LobbyPos) "
				.. "рядом с зонами тоже — игрока некуда поставить")
		end
		-- подсказку шлём в любом случае: игрок должен понимать, почему он
		-- стоит рядом с зонами, а окно не открылось
		lobbyEvent:FireClient(player, "noFreeZone")
		return false
	end

	--[[ ⚠️ ВЫСАЖИВАЕМ НА ПОЛ ЗОНЫ, А НЕ НА ВЕРХ ЕЁ ОБЪЁМА.
	     ZoneContainer — это коробка во всю зону, и она высокая. Я считал от
	     ВЕРХНЕЙ грани, поэтому игрока ставило над зоной, а не внутрь неё.
	     Пол — нижняя грань той же коробки; от неё и отмеряем рост
	     персонажа. Если в зоне есть своя точка (Target/LobbyPos), она
	     плоская, и низ с верхом у неё почти совпадают — формула та же. ]]
	local zone = zoneOf[free]
	local spot = zone and (zone:FindFirstChild("Target", true)
		or zone:FindFirstChild("LobbyPos", true))
	local base = (spot and spot:IsA("BasePart")) and spot or free
	local floor = base.Position.Y - base.Size.Y / 2
	char:PivotTo(CFrame.new(Vector3.new(base.Position.X, floor + 3.5, base.Position.Z)))

	-- ⚠️ Touched после телепорта не гарантирован: персонаж может встать уже
	-- внутри детали, не коснувшись её. Поэтому окно открываем сами — тем же
	-- сообщением, что шлёт касание.
	lobbyEvent:FireClient(player, "touchedPad", free)
	return true
end

--[[ ⚠️ ЗАГРУЗКА СЕЙВА ИЗ МЕНЮ «МОЙ ПЛОТ».
     Меню зовёт _G.SaveRoomJoin — и до сих пор её НИКТО не объявлял: функцию
     держал скрипт очереди на паде загрузки (StartRoomQueue), а пады убрали
     вместе со скриптом. Меню с тех пор честно отвечало «Лобби недоступно», то
     есть кнопка ЗАГРУЗИТЬ не работала вообще — ни разу с момента удаления.
     Своего пада загрузке больше не нужно: помечаем игрока «везу со своим
     сейвом» и ведём обычным путём — в зону, где он соберёт пати (хоть один) и
     уедет. Слот меню уже записало в атрибут игрока, а при отправке в океан
     уходит loadSave = true (см. сборку teleportData выше). ]]
_G.SaveRoomJoin = function(player)
	if typeof(player) ~= "Instance" then return false, "no_player" end
	if isPlayerInAnyLobby(player) then return false, "busy" end

	local char = player.Character
	if not (char and char:FindFirstChild("HumanoidRootPart")) then
		return false, "no_room"
	end

	playerLoadSave[player] = true
	if not goToFreeZone(player) then
		-- свободных зон нет: игрока уже высадили у общей точки и сказали ему об
		-- этом, метку загрузки снимаем — уезжать не с чем
		playerLoadSave[player] = false
		return false, "no_room"
	end

	print(("[Lobby] %s грузит сохранённый плот — ведём в зону"):format(player.Name))
	return true
end

lobbyEvent.OnServerEvent:Connect(function(player, action, data, data2)
	if action == "continueSave" then
		-- Player chose "Yes" — teleport them solo to their saved raft
		playerLoadSave[player] = true
		task.spawn(function()
			local info = getOwnerInfo(player)
			prepareEvent:FireClient(player)

			local success, err = pcall(function()
				local teleportOptions = Instance.new("TeleportOptions")
				teleportOptions:SetTeleportData({
					loadSave = true,
					raftOwnerId = player.UserId,
					saveSlot = info.activeSlot,
					accessMode = info.access,
					-- Размер комнаты для замка на стороне океана (RoomLock):
					-- «продолжить» — всегда в одиночку.
					playerCount = 1,
				})
				setOceanDestination(teleportOptions)
				TeleportService:TeleportAsync(OCEAN_PLACE_ID, {player}, teleportOptions)
			end)
			if not success then
				warn("Continue teleport failed: " .. tostring(err))
				prepareEvent:FireClient(player, "cancel")
				lobbyEvent:FireClient(player, "teleportFailed", tostring(err))
			end
		end)
		return

	elseif action == "declineSave" then
		-- Player chose "No" — just dismiss, they can use pads normally
		playerLoadSave[player] = false
		return

	elseif action == "requestPadState" then
		-- Player stepped on a pad, send current state
		local pad = data
		if not pad or not lobbies[pad] then return end
		local lobby = lobbies[pad]

		local playerNames = {}
		for _, p in lobby.players do
			table.insert(playerNames, p.Name)
		end

		local state = {
			active = lobby.active,
			maxPlayers = lobby.maxPlayers,
			playerCount = #lobby.players,
			playerNames = playerNames,
			countdown = lobby.countdown,
			ownerName = lobby.owner and lobby.owner.Name or nil,
			teleporting = lobby.teleporting,
			isSavePad = savePads[pad] or false,
		}
		lobbyEvent:FireClient(player, "padState", pad, state)

	elseif action == "createLobby" then
		-- data = pad, data2 = maxPlayers
		local pad = data
		local maxPlayers = data2
		if not pad or not lobbies[pad] then return end
		if isPlayerInAnyLobby(player) then return end

		local lobby = lobbies[pad]
		if lobby.active then return end -- already created
		-- ⚠️ Создать пати можно только СТОЯ в зоне: клиент шлёт pad сам, и без
		-- этой проверки игру можно было бы запустить с другого конца лобби.
		if not isInsideZone(player, pad, ZONE_ENTER_MARGIN_XZ) then
			lobbyEvent:FireClient(player, "leftLobby")
			return
		end

		-- If this is a save pad, verify player has save data
		if savePads[pad] then
			local hasSave = checkPlayerSave(player)
			if not hasSave then
				lobbyEvent:FireClient(player, "noSaveData")
				return
			end
		end

		if typeof(maxPlayers) ~= "number" then return end
		maxPlayers = math.clamp(math.floor(maxPlayers), 1, MAX_GROUP_SIZE)

		lobby.active = true
		lobby.owner = player
		lobby.maxPlayers = maxPlayers
		lobby.players = {player}
		lobby.teleporting = false
		applyCharGroup(player, true)   -- владелец выходит из своей зоны свободно

		--[[ ⚠️ РЕЗЕРВ СНИМАЕМ СРАЗУ: ДАЛЬШЕ ЗОНУ ДЕРЖИТ САМА ПАТИ.
		     Забудешь — и зона останется «занятой выбором» ещё полторы минуты
		     после того, как владелец уедет или выйдет: борт заперт, чужим
		     отказ, а табло при этом честно показывает «свободна». ]]
		releaseClaim(pad, player)

		lobbyEvent:FireClient(player, "joinedLobby", pad)

		--[[ ⚠️ ТАБЛО МЕНЯЕМ СРАЗУ, НЕ ДОЖИДАЯСЬ ЦИКЛА НИЖЕ.
		     Единственная рассылка стояла ПОСЛЕ выталкивания посторонних, а тот
		     цикл на каждого соседа зовёт joinExistingLobby — то есть спрашивает
		     базу о владельце и веб о дружбе. Пока эти ответы идут, состав уже
		     зафиксирован, но на табло висит прежняя надпись: ровно то, на что
		     жаловались — «долгая задержка фактического обновления баннера».
		     Борт при этом запирать нельзя (см. комментарий ниже), поэтому шлём
		     с skipSeal: надпись новая, стена ещё открыта. ]]
		broadcastLobbyState(pad, true)

		--[[ ⚠️ ЧУЖИЕ, СТОЯВШИЕ НА ПЛИТЕ, ВЫЛЕТАЮТ ИМЕННО ЗДЕСЬ.
		     Пати уже создана и состав зафиксирован, значит любой посторонний в
		     зоне — лишний: он не уедет с группой, но занимает место, мешает
		     смотреть и сбивает с толку владельца.
		     Момент выбран не случайно: до этой строки состава ещё нет (некого
		     считать своим), а позже зону запечатает updateBillboard, и лишний
		     остался бы заперт внутри вместе с пати.
		     На joinLobby это не влияет: приглашённый заходит ПОСЛЕ и попадает в
		     lobby.players, а мы смотрим состав в момент выталкивания. ]]
		--[[ ⚠️ СОСЕДА ПО ПЛИТЕ СНАЧАЛА ПРОБУЕМ ВЗЯТЬ В ПАТИ, И ТОЛЬКО ПОТОМ ГОНИМ.
		     Первая версия выталкивала всех подряд — но по замыслу тот, кто стоит
		     в зоне во время набора, и есть участник. Выталкивание остаётся для
		     единственного честного случая: мест больше нет. ]]
		for _, other in ipairs(Players:GetPlayers()) do
			-- запас входной: сосед зачисляется по тем же правилам, что и все
			if other ~= player and isInsideZone(other, pad, ZONE_ENTER_MARGIN_XZ) then
				local taken = false
				if #lobby.players < lobby.maxPlayers then
					taken = joinExistingLobby(other, pad)
				end
				if taken then
					print(("[Lobby] %s зачислен в пати зоны %s — стоял рядом")
						:format(other.Name, pad.Name))
				else
					-- ⚠️ Уводим так же, как кнопка ВЫЙТИ: на точку выхода зоны.
					-- Толчок оставлен запасным вариантом — импульс мог не вынести
					-- игрока за границу, и он оставался стоять в чужой пати.
					leftAt[other] = os.clock()
					if not sendToExit(other, pad) then blastOut(other, pad) end
					lobbyEvent:FireClient(other, "zoneBusy")
					print(("[Lobby] %s вынесен из зоны %s — мест в пати нет")
						:format(other.Name, pad.Name))
				end
			end
		end

		-- ⚠️ Состояние рассылаем ПОСЛЕ выталкивания: рассылка внутри себя
		-- обновляет табло, а оно запирает борт. Сделай наоборот — и посторонний
		-- получил бы импульс в уже закрытую стену и остался бы внутри.
		broadcastLobbyState(pad)

		-- Пати на одного собрана в момент создания — сразу короткий отсчёт.
		-- Остальным даём срок на набор: не дособрались за WAIT_TIME — улетают
		-- те, кто стоит в зоне, а плита освобождается (см. startWaitTimer).
		if maxPlayers == 1 then
			startCountdown(pad, fullTimeFor(lobby))
		else
			lobby.waitUntil = os.clock() + WAIT_TIME
			startWaitTimer(pad)
		end

	elseif action == "joinLobby" then
		-- Осталось ради совместимости: сам вход живёт в joinExistingLobby, и
		-- обычным путём игрока зачисляет уже касание плиты.
		local pad = data
		if typeof(pad) ~= "Instance" then return end
		local ok, why = joinExistingLobby(player, pad)
		if not ok and why == "notFriend" then
			lobbyEvent:FireClient(player, "notFriend")
		elseif not ok and why == "вне зоны" then
			lobbyEvent:FireClient(player, "leftLobby")
		end

	elseif action == "goToZone" then
		-- тело переехало в goToFreeZone: тем же путём ходит меню «МОЙ ПЛОТ»
		goToFreeZone(player)
	elseif action == "claimZone" then
		-- Игрок открыл окно выбора размера: держим зону за ним.
		local pad = data
		if typeof(pad) ~= "Instance" or not lobbies[pad] then return end
		if not isInsideZone(player, pad, ZONE_ENTER_MARGIN_XZ) then return end
		if zoneTakenFor(pad, player) then
			lobbyEvent:FireClient(player, "zoneBusy")
			return
		end
		claimedBy[pad] = player
		claimedAt[pad] = os.clock()

	elseif action == "releaseZone" then
		--[[ Окно закрыто. Второй аргумент — надо ли вытолкнуть игрока.
		     ⚠️ ТОЛКАЕМ ТОЛЬКО ПО ЗАКРЫТИЮ КРЕСТИКОМ, А НЕ ПРИ ЛЮБОМ ОТПУСКАНИИ.
		     Окно закрывается ещё и само, когда игрок ушёл с плиты ногами, — там
		     толкать некого и незачем: он и так снаружи, а пинок в спину выглядел
		     бы как баг. ]]
		local pad, push = data, data2
		if typeof(pad) ~= "Instance" or not lobbies[pad] then return end

		--[[ ⚠️ ТОЛЧОК НЕ ЗАВИСИТ ОТ ТОГО, ЧИСЛИЛСЯ ЛИ ЗА ИГРОКОМ РЕЗЕРВ.
		     Раньше вся ветка выходила, если резерв зоны за игроком не числился,
		     и это была главная причина «отталкивания нет»: резерв ставится,
		     только если сервер видел игрока внутри в момент claimZone, а после
		     кнопки ИГРАТЬ он ровно в эту секунду переставляет персонажа сам —
		     позиция на сервере ещё старая, claimZone отбрасывается, и крестик
		     потом молча ничего не делает.
		     Резерв и толчок — разные вопросы: первый про «кто держит зону»,
		     второй про «этот человек закрыл окно, стоя на плите». ]]
		releaseClaim(pad, player)

		if push ~= true then return end
		if not isInsideZone(player, pad, ZONE_ENTER_MARGIN_XZ) then
			-- не молчим: «не вынесло» иначе неотличимо от «сообщение не дошло»
			print(("[Lobby] %s закрыл окно вне зоны %s — выносить некого")
				:format(player.Name, pad.Name))
			return
		end

		--[[ ⚠️ ВЫНОСИМ ПЕРЕНОСОМ, А НЕ ТОЛЧКОМ, И ЭТО ГЛАВНОЕ ЗДЕСЬ.
		     Толчок задавал персонажу скорость с сервера. Сетевой владелец
		     персонажа — клиент, и он же считает его физику: серверная скорость
		     на стоящем игроке гасится Humanoid-ом почти сразу, поэтому «вылет»
		     то был, то нет, и жалоба «крестик ничего не делает» держалась.
		     Перенос на точку выхода ничего не просит у физики — он просто
		     ставит персонажа в другое место, и работает всегда. Заодно
		     закрытие окна выглядит ровно как кнопка ВЫЙТИ: то же место, тот же
		     дым, тот же звук. Толчок остаётся запасным вариантом на случай,
		     если точки выхода в лобби нет вовсе. ]]
		leftAt[player] = os.clock()   -- дозор не втянет обратно, пока он уходит
		local moved = sendToExit(player, pad)
		if not moved then
			blastOut(player, pad)
		end
		print(("[Lobby] %s закрыл окно — %s из зоны %s")
			:format(player.Name, moved and "перенесён" or "вытолкнут", pad.Name))

	elseif action == "leaveLobby" then
		--[[ ⚠️ КНОПКУ ЖМУТ И НЕ БУДУЧИ В ПАТИ.
		     Раньше выход искал зону ТОЛЬКО по составу пати, и если игрок просто
		     стоял в зоне с открытым окном, findPadForPlayer возвращал nil —
		     ветка целиком пропускалась, и нажатие не делало ровно ничего.
		     Поэтому вторым заходом ищем зону, в которой он физически стоит. ]]
		local pad = findPadForPlayer(player)
		if not pad then
			for _, p in lobbyPads do
				if isInsideZone(player, p, ZONE_ENTER_MARGIN_XZ) then pad = p break end
			end
			if pad then
				releaseClaim(pad, player)
				leftAt[player] = os.clock()
				if not sendToExit(player, pad) then blastOut(player, pad) end
				lobbyEvent:FireClient(player, "leftLobby")
				print(("[Lobby] %s вышел из зоны %s (в пати не был)")
					:format(player.Name, pad.Name))
			end
			return
		end
		if pad then
			removePlayerFromLobby(player, pad)
			--[[ ⚠️ ВЫШЕЛ — ЗНАЧИТ ВЫШЕЛ, И ЗОНА ЕГО НЕ ЗАБИРАЕТ ОБРАТНО.
			     Состав теперь набирается по присутствию: стоишь в зоне — ты в
			     пати. Для кнопки ВЫЙТИ это означало, что через долю секунды
			     дозор зачислял игрока снова, и нажатие выглядело как «ничего не
			     происходит» — ровно то, на что жаловались.
			     Поэтому выталкиваем его наружу и на несколько секунд помечаем
			     «только что вышел»: за это время он успевает уйти, а дозор его
			     не трогает. ]]
			leftAt[player] = os.clock()
			local moved = sendToExit(player, pad)
			if not moved then
				-- точки выхода нет — уводим хотя бы толчком
				blastOut(player, pad)
			end
			print(("[Lobby] %s вышел из пати зоны %s — %s")
				:format(player.Name, pad.Name, moved and "перенесён на точку выхода" or "вытолкнут"))
		end
	end
end)

-- ─── Touch detection: show UI when stepping on pad ───
for _, pad in lobbyPads do
	pad.Touched:Connect(function(hit)
		local char = hit.Parent
		if not char then return end
		local player = Players:GetPlayerFromCharacter(char)
		if not player then return end

		-- Don't fire if already in a lobby
		if isPlayerInAnyLobby(player) then return end

		--[[ ⚠️ КАСАНИЕ КОНТЕЙНЕРА — ЕЩЁ НЕ ВХОД В ЗОНУ.
		     ZoneContainer крупнее светящейся рамки, и Touched срабатывает, когда
		     игрок только задел его край — по рамке он в этот момент снаружи.
		     Окно успевало открыться и тут же закрывалось сторожем: мигание на
		     ровном месте. Спрашиваем те же границы, что и всё остальное. ]]
		if not isInsideZone(player, pad, ZONE_ENTER_MARGIN_XZ) then return end

		--[[ ⚠️ ИДЁТ НАБОР — ЗАЧИСЛЯЕМ СРАЗУ, БЕЗ ОКНА И КНОПКИ «JOIN».
		     Игрок пришёл ногами в зону, где собирают пати: это и есть согласие,
		     переспрашивать его отдельным окном незачем. Раньше здесь уходил
		     touchedPad, клиент запрашивал состояние и рисовал старое синее окно
		     «Join Lobby» — второе окно об одном и том же, да ещё на латинице.
		     Отказы молчаливые, кроме «не друг»: остальные (мест нет, уже
		     уезжают) видны на табло зоны и без сообщения. ]]
		do
			local lobby = lobbies[pad]
			if lobby and lobby.active then
				local ok, why = joinExistingLobby(player, pad)
				if not ok and why == "notFriend" then
					lobbyEvent:FireClient(player, "notFriend")
				end
				return
			end
		end

		--[[ ⚠️ ЗДЕСЬ БЛОКИРУЕТ ТОЛЬКО ЧУЖОЙ ВЫБОР РАЗМЕРА, А НЕ СОБРАННАЯ ПАТИ.
		     Первая версия проверяла zoneTakenFor, то есть «занята хоть чем-то», —
		     и этим убила ПРИСОЕДИНЕНИЕ. Второй игрок, подойдя к набирающейся
		     пати, получал zoneBusy вместо touchedPad, до окна «Join» дело не
		     доходило, joinLobby никто не слал — и лобби уезжало с одним
		     человеком, хотя рядом стоял второй. Ровно на это и жаловались.
		     Выбор размера — другое дело: там владелец ещё решает, сколько мест,
		     и второе такое же окно на той же плите смысла не имеет. ]]
		if claimedBy[pad] and claimedBy[pad] ~= player and claimedBy[pad].Parent then
			lobbyEvent:FireClient(player, "zoneBusy")
			return
		end

		-- Debounce per player
		local key = "TouchDebounce_" .. player.UserId
		if pad:GetAttribute(key) then return end
		pad:SetAttribute(key, true)
		task.delay(1, function()
			if pad then pad:SetAttribute(key, nil) end
		end)

		lobbyEvent:FireClient(player, "touchedPad", pad)
	end)
end

--[[ ⚠️ ВЫШЕЛ ИЗ ЗОНЫ — ВЫШЕЛ ИЗ ПАТИ.
     Без этого можно было встать в зону, дождаться окна, отойти и спокойно
     бегать по лобби, пока идёт отсчёт: место в пати занято, а игрока там нет.
     ⚠️ ПРОВЕРЯЕМ ПЯТЬ РАЗ В СЕКУНДУ, А НЕ ДВА.
     Полсекунды плюс запас границы складывались в заметную фору: игрок успевал
     отойти от зоны и всё ещё числился в ней — этого хватало, чтобы отсчёт
     добежал до конца и игра стартовала с пустой плиты. Проверка стоит трёх
     сравнений на игрока, чаще опрашивать не жалко.
     На телепорте не трогаем: состав уже зафиксирован, и выдёргивать из него
     в последний момент нельзя. ]]
task.spawn(function()
	while true do
		task.wait(0.2)

		--[[ ⚠️ ОБОРОТ ДОЗОРА ПОД pcall, И ЭТО НЕ ПЕРЕСТРАХОВКА.
		     Тело трогает персонажей, группы столкновений и борта — всё это
		     инстансы, которые в любой момент могут исчезнуть под руками
		     (респавн, выход игрока, догрузка карты). Непойманная ошибка здесь
		     прекращает поток НАВСЕГДА: молча перестают сниматься резервы зон,
		     запираться борта и зачисляться новички, а по коду всё выглядит
		     рабочим. Пусть лучше один оборот пропадёт с записью в лог. ]]
		local sweepOk, sweepErr = pcall(function()

		--[[ Кто сейчас вправе проходить сквозь борта. Ведём это здесь, одним
		     местом на всех: при респавне персонаж приходит в обычной группе, и
		     любой «выдай права по событию» рано или поздно пропустил бы такой
		     случай — игрок остался бы заперт в своей же зоне. ]]
		for _, plr in ipairs(Players:GetPlayers()) do
			applyCharGroup(plr, mayPassBorders(plr))
			-- пока состав зафиксирован и игра ищется — персонаж стоит
			setFrozen(plr, shouldFreeze(plr))
		end

		for _, pad in lobbyPads do
			--[[ ⚠️ РЕЗЕРВ СНИМАЕМ ЗДЕСЬ ЖЕ, ГДЕ СЛЕДИМ ЗА ВЫХОДОМ.
			     Клиент шлёт «отпускаю», когда закрывает окно, но полагаться
			     только на это нельзя: вылет, разрыв связи, закрытая вкладка — и
			     зона осталась бы занятой навсегда. Условий два: игрок ушёл с
			     плиты или сидит в выборе неприлично долго. ]]
			local holder = claimedBy[pad]
			setSealed(pad, zoneLocked(pad))
			if holder then
				local gone = holder.Parent == nil
					or not isInsideZone(holder, pad, ZONE_EXIT_MARGIN_XZ)
				local stale = os.clock() - (claimedAt[pad] or 0) > CLAIM_TIMEOUT
				if gone or stale then
					releaseClaim(pad, holder)
					if stale and not gone then
						warn(("[Lobby] %s держал зону %s дольше %d с — резерв снят")
							:format(holder.Name, pad.Name, CLAIM_TIMEOUT))
					end
				end
			end

			--[[ ⚠️ ПОКА ИДЁТ ВЫБОР РАЗМЕРА, В ЗОНЕ ТОЛЬКО ТОТ, КТО ВЫБИРАЕТ.
			     Борт запирается тем же тиком (setSealed выше по циклу), но одной
			     стены мало: между шагом на плиту и запиранием проходит доля
			     секунды, а тому, кто УЖЕ внутри, стена не мешает вовсе. Так двое
			     и оказывались в одной зоне с двумя окнами выбора размера.
			     Лишних выносим той же дорогой, что и кнопка ВЫЙТИ: на точку
			     выхода зоны, а если её нет — толчком.
			     Секундная пауза по leftAt нужна на случай, когда точка выхода
			     стоит вплотную к границе: без неё дозор телепортировал бы
			     игрока каждый тик. ]]
			local claimer = claimedBy[pad]
			if claimer and claimer.Parent then
				for _, other in ipairs(Players:GetPlayers()) do
					if other ~= claimer and other.Parent
						and os.clock() - (leftAt[other] or 0) > 1
						and isInsideZone(other, pad, ZONE_ENTER_MARGIN_XZ)
					then
						leftAt[other] = os.clock()
						if not sendToExit(other, pad) then blastOut(other, pad) end
						lobbyEvent:FireClient(other, "zoneBusy")
						print(("[Lobby] %s вынесен из зоны %s — там выбирают размер пати")
							:format(other.Name, pad.Name))
					end
				end
			end

			local lobby = lobbies[pad]

			--[[ ⚠️ СОСТАВ НАБИРАЕМ ПО ФАКТУ «СТОИТ В ЗОНЕ», А НЕ ПО КАСАНИЮ.
			     Touched срабатывает в момент столкновения — а игрок мог УЖЕ
			     стоять на плите, когда владелец выбрал размер: касания не будет,
			     и человек остаётся снаружи состава, хотя физически он внутри.
			     Ровно на это и жаловались: «зашёл сразу, не засчитало; вышел и
			     зашёл — засчитало». Плюс у касания есть защёлка на секунду,
			     которая тот же случай усугубляет.
			     Здесь смотрим на положение: пока в пати есть места, всякий, кто
			     стоит в зоне и ни в какой пати не состоит, зачисляется. ]]
			if lobby and lobby.active and not lobby.teleporting
				and #lobby.players < lobby.maxPlayers then
				for _, plr in ipairs(Players:GetPlayers()) do
					local justLeft = os.clock() - (leftAt[plr] or -math.huge) < REJOIN_COOLDOWN
					--[[ ⚠️ ТОТ ЖЕ ЗАПАС, ЧТО У ВХОДА, И ЭТО КЛЮЧЕВОЕ.
					     Здесь стоял вызов без запаса, то есть по умолчанию шесть
					     студов, а выход считался по двум. Между двумя и шестью
					     возникало мёртвое кольцо: дозор исключал игрока за выход
					     и тем же проходом зачислял обратно за «присутствие». Со
					     стороны — человек стоит далеко от плиты и числится в
					     очереди, а выйти не может. ]]
					if plr.Parent and not justLeft
						and isInsideZone(plr, pad, ZONE_ENTER_MARGIN_XZ)
						and not isPlayerInAnyLobby(plr) then
						--[[ ⚠️ ЗАЧИСЛЯЕМ В ОТДЕЛЬНОМ ПОТОКЕ — ДОЗОР ЖДАТЬ НЕ ДОЛЖЕН.
						     joinExistingLobby спрашивает режим доступа владельца
						     (при первом обращении это запрос в базу) и дружбу
						     (запрос в веб). Оба ЖДУТ ответа: по логу Studio база
						     отвечала через шесть секунд. Стоя прямо в цикле, они
						     останавливали ВЕСЬ дозор — пока висит один запрос,
						     никого не исключают за выход, не снимают резерв зоны
						     и не обновляют табло. Отсюда и «долгая задержка при
						     выходе и обновлении баннера»: тормозила не проверка
						     рамки, а очередь за ней.
						     Защёлка joining[player] внутри ставится до первого
						     ожидания, поэтому параллельные попытки не размножатся:
						     task.spawn выполняет тело сразу, до первого yield. ]]
						task.spawn(joinExistingLobby, plr, pad)
					end
				end
			end
		end

		end)
		if not sweepOk then
			warn("[Lobby] дозор споткнулся: " .. tostring(sweepErr))
		end
	end
end)

--[[ ⚠️ ВЫХОД ИЗ ПАТИ СТЕРЕЖЁТ ОТДЕЛЬНЫЙ ПОТОК, И ЭТО НЕ ДУБЛИРОВАНИЕ.
     Раньше проверка стояла последней в теле большого дозора — после групп
     столкновений, снятия резервов и зачисления новичков. Непойманная ошибка в
     любом из тех шагов убивает поток НАВСЕГДА: while-цикл не «пропускает
     оборот», он прекращается вместе с потоком. Вход при этом продолжает
     работать — он событийный, через Touched и ремоуты, — а выход не работает
     совсем. Ровно так и звучала жалоба: «на вход считает по рамке, а выхожу за
     рамку — всё равно считает».
     Здесь только два действия: посмотреть, где игрок, и вычеркнуть его. Ни
     сети, ни физики, ни бортов. Тело обёрнуто в pcall — этот сторож обязан
     пережить что угодно, включая ошибку в removePlayerFromLobby.
     Шаг мельче, чем у общего дозора: выход должен читаться мгновенно, а стоит
     он один проход по составу пати. ]]
local EXIT_WATCH_STEP = 0.12

task.spawn(function()
	while true do
		task.wait(EXIT_WATCH_STEP)

		local ok, err = pcall(function()
			for _, pad in lobbyPads do
				local lobby = lobbies[pad]
				if lobby and lobby.active and not lobby.teleporting then
					-- копия списка: removePlayerFromLobby меняет его на ходу
					local inside = {}
					for _, p in lobby.players do table.insert(inside, p) end

					for _, p in inside do
						local out, dy = zoneOffset(p, pad)
						local zoneName = zoneOf[pad] and zoneOf[pad].Name or pad.Name

						--[[ ⚠️ ДИАГНОСТИКА — РАЗ В ДВЕ СЕКУНДЫ НА ИГРОКА.
						     Печатаем ровно то, по чему принимается решение:
						     сколько студов до ближайшей стороны рамки (минус —
						     внутри, плюс — снаружи), чем эта рамка измерена и
						     сколько точек её задало. Спор «я снаружи, а меня
						     считает» решается одной строкой лога. ]]
						local dbgKey = tostring(pad) .. tostring(p.UserId)
						if out and os.clock() - (exitDebugAt[dbgKey] or 0) > 2 then
							exitDebugAt[dbgKey] = os.clock()
							local shape = zoneShape(pad)
							print(("[Lobby] %s в зоне %s: до края %+.1f студа (по высоте %+.1f), рамка по %s (%d точек) → %s")
								:format(p.Name, zoneName, out, dy,
									shape and shape.from or "?",
									shape and (shape.points or #shape.verts) or 0,
									out <= ZONE_EXIT_MARGIN_XZ and "внутри" or "СНАРУЖИ"))
						end

						--[[ ⚠️ ВЫСОТУ ТОЖЕ СМОТРИМ, А НЕ ТОЛЬКО ГОРИЗОНТАЛЬ.
						     Запас по высоте огромный (LobbyZone.MARGIN_Y), но не
						     бесконечный: улетевший или провалившийся под карту
						     игрок обязан выпасть из состава.
						     Нет персонажа (out == nil) — не трогаем: это респавн,
						     а не уход, и вычёркивать за смерть было бы наказанием
						     на ровном месте. ]]
						local outside
						if out then
							local yLimit = LobbyZone and LobbyZone.MARGIN_Y or FALLBACK_MARGIN_Y
							outside = out > ZONE_EXIT_MARGIN_XZ or dy > yLimit
						else
							-- без модуля offset не считается: спрашиваем прямой проверкой
							outside = not isInsideZone(p, pad, ZONE_EXIT_MARGIN_XZ)
						end
						if p.Parent and outside then
							--[[ ⚠️ БЕЗ LobbyZone `out` == nil, И %.1f ЭТОГО НЕ ПЕРЕЖИВАЛ.
							     string.format падал ровно здесь — ДО вызова
							     removePlayerFromLobby. Сторож ловил ошибку своим
							     pcall и печатал «споткнулся», но игрок оставался в
							     пати навсегда: из зоны не выкидывало вообще.
							     Срабатывало только на запасном пути (модуль зон не
							     доехал), поэтому в проде, где LobbyZone на месте,
							     баг не проявлялся ни разу.
							     Расстояние в сообщении — деталь, а не условие:
							     печатаем его, когда оно посчитано. ]]
							if out then
								print(("[Lobby] %s исключён из пати зоны %s — вышел за рамку на %.1f студа")
									:format(p.Name, zoneName, out))
							else
								print(("[Lobby] %s исключён из пати зоны %s — вышел за пределы зоны")
									:format(p.Name, zoneName))
							end
							removePlayerFromLobby(p, pad)
						end
					end
				end
			end
		end)

		if not ok then
			--[[ Не warnOnce: если сторож спотыкается постоянно, это надо видеть
			     постоянно — молчаливо работающий вполсилы выход хуже шумного лога. ]]
			warn("[Lobby] сторож выхода споткнулся: " .. tostring(err))
		end
	end
end)

-- ─── Cleanup on player leaving ───
Players.PlayerRemoving:Connect(function(player)
	playerLoadSave[player] = nil
	-- ушёл из игры — отпускаем зону, которую он держал выбором
	for _, pad in lobbyPads do
		if claimedBy[pad] == player then releaseClaim(pad, player) end
	end
	charGroup[player] = nil
	leftAt[player] = nil
	local pad = findPadForPlayer(player)
	if pad then
		removePlayerFromLobby(player, pad)
	end
end)
