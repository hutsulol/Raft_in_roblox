--[[
	ЗАМОК КОМНАТЫ: сервер принимает ровно ту компанию, ради которой создан.

	Лобби отправляет группу телепортом и кладёт в TeleportData её размер
	(playerCount). Первый приехавший запирает сервер на это число: соло — на
	одного, вдвоём — на двоих. Кто приедет сверх — уезжает В СВОЙ собственный
	свежий сервер, с теми же данными телепорта, с которыми приехал сюда.

	⚠️ ИМЕННО В СВОЙ, А НЕ ОБРАТНО В ЛОББИ.
	Первая версия возвращала лишнего в лобби, и со стороны игрока это выглядело
	как «запустило к чужому и сразу выкинуло, а свою игру так и не начало».
	Замок обязан не только не пускать чужого, но и довести человека туда, куда он
	собирался. В лобби высаживаем только если своего сервера выдать не вышло.

	⚠️ ЗАЧЕМ ЗАМОК, ЕСЛИ СЕРВЕР И ТАК ЗАРЕЗЕРВИРОВАН.
	Резерв (ReserveServer) закрывает главную дыру — публичный матчмейкинг, из-за
	которого двое, запускавшие соло по очереди, оказывались на одном плоту. Но
	резерв — обещание Roblox, а не наше: он не выдаётся в Studio, может не
	выдаться в рантайме (тогда лобби честно ругается в лог и всё равно отправляет
	игроков, чтобы никто не застрял), и попасть в чужую комнату можно ещё
	несколькими путями мимо матчмейкинга. Замок — наша собственная проверка на
	стороне назначения: он не зависит ни от чего внешнего.

	⚠️ НЕ ЗНАЕМ РАЗМЕР — НИКОГО НЕ ТРОГАЕМ.
	Зашли напрямую (Studio, тест по кнопке Play) — TeleportData пуст, размера
	нет. В этом случае замок не запирается вовсе: выгонять игрока из-за того, что
	мы не смогли прочитать его данные, — худшее из возможных поведений.

	⚠️ МЕСТА СЧИТАЕМ ВНУТРИ СВОЕЙ ПАРТИИ (RoomParty).
	Если резерв не выдался, свободное место доставалось посторонней группе, и её
	капитан становился вторым хозяином чужого плота. Поэтому сверяем хозяина и
	слот, а место капитана держим. Это же решение читает RaftSaveSystem: чужому
	не создаётся сессия, и чужой плот не уйдёт в его слот.
]]

local Players         = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local Workspace       = game:GetService("Workspace")

local RaftShared = require(game:GetService("ReplicatedStorage"):WaitForChild("RaftSaveShared"))
local RoomParty = require(script.Parent:WaitForChild("RoomParty"))
local LOG = "[Комната]"

-- Сколько мест в этой комнате. 0 — размер неизвестен, замок выключен.
local capacity = 0

-- Куда возвращать лишнего. Тем же способом, что и «Выйти в лобби» в RaftHealth:
-- жёсткой константы нет, зато Roblox помнит, откуда игрок телепортировался.
local function lobbyPlaceId()
	for _, p in ipairs(Players:GetPlayers()) do
		local ok, data = pcall(function() return p:GetJoinData() end)
		local src = ok and data and tonumber(data.SourcePlaceId)
		if src and src > 0 and src ~= game.PlaceId then return src end
	end
	return nil
end

local function joinData(player)
	local ok, data = pcall(function() return player:GetJoinData() end)
	if not ok or type(data) ~= "table" then return nil end
	-- Данные приходят через клиент: вместо таблицы может оказаться что угодно.
	return type(data.TeleportData) == "table" and data.TeleportData or nil
end

-- Сколько раз игрока уже перекидывали. Защита от карусели: если своё место
-- почему-то не даётся, лучше высадить в лобби, чем гонять по кругу.
local MAX_HOPS = 2

-- Вернуть в лобби. Запасной путь, когда своего сервера выдать не вышло.
local function sendBack(player, why)
	local placeId = lobbyPlaceId()
	if not placeId then
		-- Остаться ему нельзя: прав и сохранения у него здесь нет.
		warn(("%s %s лишний (%s), лобби неизвестно"):format(LOG, player.Name, why))
		player:Kick("Эта комната занята. Зайди снова через лобби.")
		return
	end
	warn(("%s %s → обратно в лобби (%s)"):format(LOG, player.Name, why))
	pcall(function()
		TeleportService:TeleportAsync(placeId, { player })
	end)
	-- Телепорт может сорваться уже после успешного вызова.
	task.delay(20, function()
		if player.Parent then player:Kick("Эта комната занята. Зайди снова через лобби.") end
	end)
end

-- ⚠️ ЛИШНЕГО НЕ ВЫСАЖИВАЕМ, А ОТПРАВЛЯЕМ В ЕГО СОБСТВЕННЫЙ МИР.
-- Первая версия просто возвращала его в лобби — и с точки зрения игрока это
-- выглядело как «запустило к чужому и сразу выкинуло, а свою игру так и не
-- начало». Замок обязан не только не пускать, но и доводить человека туда, куда
-- он собирался: резервируем ему свежий сервер и пересылаем ТЕ ЖЕ данные
-- телепорта, с которыми он приехал, — иначе потеряется и выбранный сейв, и
-- размер комнаты, и он приедет в чужой по смыслу мир.
-- Чужая группа приезжает по одному: код общий, иначе друзья разъедутся по разным мирам.
local codes = {}
local function reserveFor(player, td)
	local id = player.UserId
	if type(td) == "table" and td.raftOwnerId and not RoomParty.isOwn(td) then
		id = tostring(td.raftOwnerId) .. ":" .. tostring(td.saveSlot)
	end
	while codes[id] == "wait" do task.wait() end
	if codes[id] then return true, codes[id] end
	codes[id] = "wait"
	local ok, code = pcall(function() return TeleportService:ReserveServer(game.PlaceId) end)
	codes[id] = ok and code or nil
	return ok, code
end

local function forwardToOwnServer(player, td)
	local hops = (td and tonumber(td.roomHop)) or 0
	if hops >= MAX_HOPS then
		sendBack(player, "своё место не выдаётся, попыток исчерпано")
		return
	end

	local okReserve, code = reserveFor(player, td)
	if not (okReserve and code) then
		-- В Studio резерва нет вовсе, и это нормально: там просто в лобби.
		sendBack(player, "ReserveServer не дал сервер: " .. tostring(code))
		return
	end

	local data = {}
	if type(td) == "table" then
		for k, v in pairs(td) do data[k] = v end
	end
	data.roomHop = hops + 1

	local options = Instance.new("TeleportOptions")
	options.ReservedServerAccessCode = code
	options:SetTeleportData(data)

	warn(("%s %s приехал сверх мест (%d) — отправляем в его собственный мир")
		:format(LOG, player.Name, capacity))
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(game.PlaceId, { player }, options)
	end)
	if not ok then
		warn(("%s переслать %s не вышло: %s"):format(LOG, player.Name, tostring(err)))
		sendBack(player, "телепорт не прошёл")
		return
	end
	task.delay(20, function()
		if player.Parent then sendBack(player, "своё место не открылось") end
	end)
end

-- ⚠️ ГЛАВНАЯ СТРОКА ДЛЯ РАЗБОРА «ПОЧЕМУ Я ПОПАЛ К ЧУЖОМУ».
-- game.PrivateServerId непустой РОВНО тогда, когда сервер зарезервированный.
-- Пусто — значит лобби отправило игрока в общий матчмейкинг, и виноват не замок,
-- а телепорт на той стороне: либо ReserveServer не дал кода, либо сработал не тот
-- код лобби. Пустая строка тут закрывает половину возможных причин сразу.
local function logArrival(player, td)
	local private = game.PrivateServerId

	-- ⚠️ ЧТО СКАЗАЛО ЛОББИ. Три разных ответа — три разные причины:
	--   «да»    — лобби резерв получило, а сервер всё равно общий: значит код
	--             применился не к тому телепорту (ищи чужой _G.OnRoomFull);
	--   «нет»   — ReserveServer не выдал сервер, причина в логе ЛОББИ;
	--   «поля нет» — отправлял код СТАРЕЕ правки: в плейсе лобби лежит старая
	--             версия, её надо пересинкать и опубликовать.
	local said
	if td == nil then said = "данных нет (прямой заход)"
	elseif td.reserved == true then said = "лобби: резерв ПОЛУЧЕН"
	elseif td.reserved == false then said = "лобби: резерв НЕ ВЫДАЛСЯ"
	else said = "лобби: ПОЛЯ НЕТ — в плейсе лобби старый код!" end

	local okSrc, src = pcall(function() return player:GetJoinData().SourcePlaceId end)
	print(("%s %s зашёл | сервер %s | %s | мест %s | в мире %d | это место %d | из места %s")
		:format(LOG, player.Name,
			(private ~= "" and "ПРИВАТНЫЙ (" .. private:sub(1, 8) .. "…)"
				or "ОБЩИЙ — телепорт был без резерва!"),
			said,
			tostring(td and td.playerCount or "?"),
			#Players:GetPlayers(),
			game.PlaceId,
			tostring(okSrc and src or "?")))
end

local function onPlayer(player)
	local td = joinData(player)
	logArrival(player, td)

	-- Комнату занимает первый, у кого есть данные: порядок прибытия группы не гарантирован.
	local accepted, _, seats = RoomParty.admit(player, RaftShared.MAX_SLOTS)
	if seats and capacity ~= seats then
		capacity = seats
		Workspace:SetAttribute("RoomCapacity", capacity)
		print(("%s комната заперта на %d игрок(ов) — по данным телепорта"):format(LOG, capacity))
	end
	if accepted then return end

	forwardToOwnServer(player, td)
end

Players.PlayerRemoving:Connect(RoomParty.leave)
Players.PlayerAdded:Connect(onPlayer)
-- Кто-то мог войти, пока скрипт грузился.
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayer, p)
end
