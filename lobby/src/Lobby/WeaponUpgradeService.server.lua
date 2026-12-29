--------------------------------------------------------------------
-- WeaponUpgradeService.server.lua (лобби)
-- Единый сервис экономики лобби (общая с игрой база PirateProgress_v1):
--   • загрузка баланса «Pirate» и уровней прокачки в атрибуты игрока;
--   • прокачка пушек (RemoteFunction "WeaponUpgradeAction");
--   • начисление паков «Купить пираты» (RemoteFunction "PirateShopAction",
--     ВРЕМЕННО без Robux — заменить на MarketplaceService.ProcessReceipt);
--   • админ-сбросы (RemoteFunction "AdminAction").
--
-- Все три операции живут в одном скрипте, потому что делят серверный
-- КЭШ данных игрока: ответы клиенту мгновенные (валидация по кэшу),
-- запись в DataStore — асинхронно с ретраями; при расхождении с базой
-- (прокачка не прошла валидацию по базе) состояние откатывается
-- повторным чтением.
--------------------------------------------------------------------

local Players           = game:GetService("Players")
local DataStoreService  = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))

local REFRESH_DELAY = 6 -- сек: повторное чтение после входа (гонка с сейвом игры)
local LOG_TAG = "[LobbyEconomy]"

local store
do
	local ok, err = pcall(function()
		store = DataStoreService:GetDataStore(Config.DATASTORE_NAME)
	end)
	if not ok then
		warn(LOG_TAG .. " DataStore недоступен: " .. tostring(err))
	end
end

local function ensureRemote(name)
	local r = ReplicatedStorage:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteFunction")
		r.Name = name
		r.Parent = ReplicatedStorage
	end
	return r
end

local upgradeRemote = ensureRemote("WeaponUpgradeAction")
local shopRemote    = ensureRemote("PirateShopAction")
local adminRemote   = ensureRemote("AdminAction")
local dailyRemote   = ensureRemote("DailyRewardsAction")
local classRemote   = ensureRemote("ClassAction")

local cache          = {} -- [player] = { pirate = n, upgrades = {[id]=stars}, daily } — серверная копия базы
local appliedSavedAt = {} -- [player] = savedAt применённых данных
local busy           = {} -- [player] = true во время денежной операции
local pendingWrites  = {} -- [player] = сколько записей в базу ещё в полёте

local function keyFor(userId)
	return Config.KEY_PREFIX .. userId
end

local function applyData(player, data)
	data = type(data) == "table" and data or {}
	local upgrades = {}
	local rawUps = type(data.upgrades) == "table" and data.upgrades or {}
	for _, w in ipairs(Config.Weapons) do
		local stars = math.clamp(math.floor(tonumber(rawUps[w.id]) or 0), 0, Config.maxLevelsFor(w))
		upgrades[w.id] = stars
		player:SetAttribute(Config.ATTR_PREFIX .. w.id, stars)
	end
	local pirate = math.max(0, math.floor(tonumber(data.pirate) or 0))
	player:SetAttribute(Config.BALANCE_ATTR, pirate)

	local rawDaily = type(data.daily) == "table" and data.daily or {}
	local daily = {
		claimed = math.clamp(math.floor(tonumber(rawDaily.claimed) or 0), 0, #Config.DAILY_REWARDS),
		lastClaimAt = math.max(0, math.floor(tonumber(rawDaily.lastClaimAt) or 0)),
	}
	player:SetAttribute(Config.DAILY_CLAIMED_ATTR, daily.claimed)
	player:SetAttribute(Config.DAILY_LAST_ATTR, daily.lastClaimAt)

	-- ежедневка v2: открытые дни, маска забранных, предметы (см. Config.DAILY_V2)
	local rawD2 = type(data.daily2) == "table" and data.daily2 or {}
	local daily2 = { unlockedDay = rawD2.unlockedDay, mask = rawD2.mask, lastUnlock = rawD2.lastUnlock }
	Config.dailyAdvance(daily2, os.time())   -- только нормализация; запись — в maybeAdvanceDaily
	local rawItems = type(data.dailyItems) == "table" and data.dailyItems or {}
	local dailyItems = {}
	for _, r in ipairs(Config.DAILY_V2) do
		if r.kind == "item" then
			dailyItems[r.id] = rawItems[r.id] and true or false
			player:SetAttribute(Config.DAILY_ITEM_PREFIX .. r.id, dailyItems[r.id])
		end
	end
	-- ⚠️ ДНИ БЕРЁМ ИЗ БАЗЫ КАК ЕСТЬ: продвижение по времени пишет maybeAdvanceDaily,
	-- иначе открытый здесь день жил бы только в кэше и после перезахода «отыгрывался».
	if type(data.daily2) == "table" then
		daily2.unlockedDay = math.clamp(math.floor(tonumber(rawD2.unlockedDay) or 1), 1, #Config.DAILY_V2)
		daily2.mask = math.clamp(math.floor(tonumber(rawD2.mask) or 0), 0, 2 ^ #Config.DAILY_V2 - 1)
		daily2.lastUnlock = math.max(1, math.floor(tonumber(rawD2.lastUnlock) or 1))
	else
		daily2.fresh = true   -- в базе ещё нет: первая запись сделает maybeAdvanceDaily
	end
	player:SetAttribute(Config.DAILY_UNLOCKED_ATTR, daily2.unlockedDay)
	player:SetAttribute(Config.DAILY_MASK_ATTR, daily2.mask)
	player:SetAttribute(Config.DAILY_UNLOCK_AT_ATTR, daily2.lastUnlock)

	-- классы: уровни (0..3) и выбранный класс. Выбранным может быть
	-- только купленный класс (уровень >= 1), иначе сбрасываем в "".
	local rawClass = type(data.class) == "table" and data.class or {}
	local rawLevels = type(rawClass.levels) == "table" and rawClass.levels or {}
	local classLevels = {}
	for _, c in ipairs(Config.Classes) do
		local lvl = math.clamp(math.floor(tonumber(rawLevels[c.id]) or 0), 0, Config.MAX_CLASS_LEVEL)
		classLevels[c.id] = lvl
		player:SetAttribute(Config.CLASS_LEVEL_PREFIX .. c.id, lvl)
	end
	local selected = rawClass.selected
	if type(selected) ~= "string" or not Config.ClassById[selected] or (classLevels[selected] or 0) < 1 then
		selected = ""
	end
	player:SetAttribute(Config.CLASS_SELECTED_ATTR, selected)

	-- разблокировки пушек (магазин): куплена → атрибут 1, иначе 0.
	-- Игра читает эти же атрибуты и не выдаёт заблокированное в рулетке.
	local rawUnlocks = type(data.unlocks) == "table" and data.unlocks or {}
	local unlocks = {}
	for _, u in ipairs(Config.Unlocks) do
		local owned = rawUnlocks[u.id] and true or false
		unlocks[u.id] = owned
		player:SetAttribute(Config.UNLOCK_ATTR_PREFIX .. u.id, owned and 1 or 0)
	end

	-- Рекорд выживания: лобби его только ПОКАЗЫВАЕТ (табличка над головой).
	-- Пишет игра, в момент наступления нового дня — см. DaysRecord.server.lua
	-- в проекте океана. Здесь ни одной записи, чтобы лобби не могло откатить
	-- число, пока игрок в это же время выживает на другом сервере.
	player:SetAttribute(Config.DAYS_RECORD_ATTR,
		math.max(0, math.floor(tonumber(data.daysRecord) or 0)))

	--[[ ⚠️ ВЫБРАННАЯ ПУШКА: САНИТАЙЗ ТОТ ЖЕ, ЧТО У КЛАССА.
	     Выбранной может быть только та, что у игрока есть: неизвестный id или
	     незакрытая разблокировка сбрасываются в пустую строку. Иначе после
	     правки каталога или отката покупки в витрине повисла бы пушка, которой
	     у человека нет, и игра выдала бы её же в бою. ]]
	local selWeapon = data.selectedWeapon
	if type(selWeapon) ~= "string" or not Config.ById[selWeapon] then
		selWeapon = ""
	elseif Config.UnlockById[selWeapon] and not unlocks[selWeapon] then
		selWeapon = ""
	end
	player:SetAttribute(Config.WEAPON_SELECTED_ATTR, selWeapon)

	cache[player] = {
		pirate = pirate, upgrades = upgrades, daily = daily, unlocks = unlocks,
		daily2 = daily2, dailyItems = dailyItems,
		class = { selected = selected, levels = classLevels },
		selectedWeapon = selWeapon,
	}
	appliedSavedAt[player] = tonumber(data.savedAt) or 0
end

local function readAndApply(player, force)
	if not store then
		applyData(player, nil)
		return
	end
	local ok, data = pcall(function()
		return store:GetAsync(keyFor(player.UserId))
	end)
	if not ok then
		warn(LOG_TAG .. " не удалось загрузить " .. player.Name .. ": " .. tostring(data))
		return
	end
	if not player.Parent then return end
	-- не затираем более свежее состояние (например, только что купленное),
	-- если это не принудительный откат; пока есть незавершённые записи,
	-- фоновое чтение пропускаем — оно бы применило устаревшую базу
	local savedAt = type(data) == "table" and tonumber(data.savedAt) or 0
	if not force then
		if (pendingWrites[player] or 0) > 0 then return end
		if appliedSavedAt[player] ~= nil and savedAt < (appliedSavedAt[player] or 0) then
			return
		end
	end
	applyData(player, data)
end

Players.PlayerAdded:Connect(function(player)
	task.spawn(function()
		readAndApply(player)
		task.wait(REFRESH_DELAY)
		if player.Parent then readAndApply(player) end
	end)
end)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(readAndApply, player)
end

Players.PlayerRemoving:Connect(function(player)
	cache[player] = nil
	appliedSavedAt[player] = nil
	busy[player] = nil
	pendingWrites[player] = nil
end)

-- асинхронная запись в базу с ретраями; onDone(ok, err) — по завершении
local function asyncWrite(player, label, transform, onDone)
	pendingWrites[player] = (pendingWrites[player] or 0) + 1
	task.spawn(function()
		local ok, err
		for attempt = 1, 3 do
			ok, err = pcall(function()
				store:UpdateAsync(keyFor(player.UserId), transform)
			end)
			if ok then break end
			task.wait(attempt)
		end
		if pendingWrites[player] then
			pendingWrites[player] = math.max(0, pendingWrites[player] - 1)
		end
		if not ok then
			warn(LOG_TAG .. " запись «" .. label .. "» не прошла (" .. player.Name .. "): " .. tostring(err))
		end
		if onDone then onDone(ok, err) end
	end)
end

---------------------------------------------------------------- прокачка

local function doUpgrade(player, weapon)
	local st = cache[player]
	if not store then
		return { ok = false, err = "База данных недоступна" }
	end
	if not st then
		return { ok = false, err = "Данные ещё загружаются" }
	end

	local stars = st.upgrades[weapon.id] or 0
	if stars >= Config.maxLevelsFor(weapon) then
		return { ok = false, err = "Уже максимум" }
	end
	local price = Config.priceFor(weapon, stars)
	if st.pirate < price then
		return { ok = false, err = "Не хватает пиратов" }
	end

	-- мгновенно применяем по кэшу; базу пишем асинхронно
	st.pirate -= price
	st.upgrades[weapon.id] = stars + 1
	player:SetAttribute(Config.BALANCE_ATTR, st.pirate)
	player:SetAttribute(Config.ATTR_PREFIX .. weapon.id, stars + 1)
	appliedSavedAt[player] = os.time()

	local failReason
	asyncWrite(player, "upgrade " .. weapon.id, function(old)
		old = type(old) == "table" and old or {}
		local ups = type(old.upgrades) == "table" and old.upgrades or {}
		local sStars = math.clamp(math.floor(tonumber(ups[weapon.id]) or 0), 0, Config.maxLevelsFor(weapon))
		if sStars >= Config.maxLevelsFor(weapon) then
			failReason = "max"
			return nil -- отмена записи
		end
		local sPrice = Config.priceFor(weapon, sStars)
		local sBalance = tonumber(old.pirate) or 0
		if sBalance < sPrice then
			failReason = "funds"
			return nil
		end
		ups[weapon.id] = sStars + 1
		old.upgrades = ups
		old.pirate = sBalance - sPrice
		old.savedAt = os.time()
		return old
	end, function(ok)
		if (not ok or failReason) and player.Parent then
			-- база не согласилась (или запись не прошла) — точечная
			-- компенсация ИМЕННО этой покупки: полная перезагрузка из
			-- базы откатила бы и другие незавершённые операции
			-- (ежедневку, пак магазина)
			warn(LOG_TAG .. " откат прокачки " .. weapon.id .. " у " .. player.Name
				.. " (" .. tostring(failReason or "write error") .. ")")
			local st2 = cache[player]
			if st2 then
				st2.pirate += price
				st2.upgrades[weapon.id] = stars
				player:SetAttribute(Config.BALANCE_ATTR, st2.pirate)
				player:SetAttribute(Config.ATTR_PREFIX .. weapon.id, stars)
			end
		end
	end)

	print(string.format("%s %s прокачал %s до %d★ (баланс %d)",
		LOG_TAG, player.Name, weapon.id, stars + 1, st.pirate))
	return { ok = true, stars = stars + 1, pirate = st.pirate }
end

-- ── РАЗБЛОКИРОВКА пушки (единоразовая покупка доступности) ──
-- После неё пушка начинает выпадать в ночной рулетке игры, и проценты
-- выпадения остальных призов пересчитываются автоматически.
local function doUnlock(player, entry)
	local st = cache[player]
	if not store then
		return { ok = false, err = "База данных недоступна" }
	end
	if not st then
		return { ok = false, err = "Данные ещё загружаются" }
	end
	if st.unlocks[entry.id] then
		return { ok = false, err = "Уже разблокировано" }
	end
	local price = entry.price
	if st.pirate < price then
		return { ok = false, err = "Не хватает пиратов" }
	end

	-- мгновенно применяем по кэшу; базу пишем асинхронно
	st.pirate -= price
	st.unlocks[entry.id] = true
	player:SetAttribute(Config.BALANCE_ATTR, st.pirate)
	player:SetAttribute(Config.UNLOCK_ATTR_PREFIX .. entry.id, 1)
	appliedSavedAt[player] = os.time()

	local failReason
	asyncWrite(player, "unlock " .. entry.id, function(old)
		old = type(old) == "table" and old or {}
		local un = type(old.unlocks) == "table" and old.unlocks or {}
		if un[entry.id] then
			failReason = "owned"
			return nil -- отмена записи: в базе уже куплено
		end
		local sBalance = tonumber(old.pirate) or 0
		if sBalance < price then
			failReason = "funds"
			return nil
		end
		un[entry.id] = true
		old.unlocks = un
		old.pirate = sBalance - price
		old.savedAt = os.time()
		return old
	end, function(ok)
		if not player.Parent then return end
		local st2 = cache[player]
		if failReason == "owned" then
			-- в базе разблокировка уже была: деньги вернуть, но пушку ОСТАВИТЬ открытой
			if st2 then
				st2.pirate += price
				player:SetAttribute(Config.BALANCE_ATTR, st2.pirate)
			end
		elseif not ok or failReason then
			-- база не согласилась — точечный откат именно этой покупки
			warn(LOG_TAG .. " откат разблокировки " .. entry.id .. " у " .. player.Name
				.. " (" .. tostring(failReason or "write error") .. ")")
			if st2 then
				st2.pirate += price
				st2.unlocks[entry.id] = false
				player:SetAttribute(Config.BALANCE_ATTR, st2.pirate)
				player:SetAttribute(Config.UNLOCK_ATTR_PREFIX .. entry.id, 0)
			end
		end
	end)

	print(string.format("%s %s разблокировал %s за %d (баланс %d)",
		LOG_TAG, player.Name, entry.id, price, st.pirate))
	return { ok = true, pirate = st.pirate }
end

--[[ Торговец у лавки арсенала: радуется покупке/прокачке, разводит руками, когда
     не хватило пиратов. Зовём ТОЛЬКО по итогу серверной операции — клиент
     поздравление подделать не может. Набора нет — молча ничего. ]]
local function tellMerchant(player, result)
	local kit = ReplicatedStorage:FindFirstChild("MerchantKit")
	local react = kit and kit:FindFirstChild("React")
	if not react or type(result) ~= "table" then return end
	if result.ok then
		react:Fire("Purchase", player)
	elseif result.err == "Не хватает пиратов" then
		react:Fire("Decline", player)
	end
end

upgradeRemote.OnServerInvoke = function(player, action, weaponId)
	if action == "get" then
		local state = {
			pirate = player:GetAttribute(Config.BALANCE_ATTR) or 0,
			upgrades = {}, unlocks = {},
			selected = player:GetAttribute(Config.WEAPON_SELECTED_ATTR) or "",
		}
		for _, w in ipairs(Config.Weapons) do
			state.upgrades[w.id] = player:GetAttribute(Config.ATTR_PREFIX .. w.id) or 0
		end
		for _, u in ipairs(Config.Unlocks) do
			state.unlocks[u.id] = (player:GetAttribute(Config.UNLOCK_ATTR_PREFIX .. u.id) or 0) >= 1
		end
		return state
	end
	if action == "select" then
		--[[ ⚠️ ВЫБОР НИЧЕГО НЕ СТОИТ И НИЧЕГО НЕ СПИСЫВАЕТ.
		     Поэтому он не занимает busy[player] (тот сторожит денежные операции) и
		     пишет одним полем: остальные ключи записи трогать нельзя, в этом же
		     ключе живут баланс, прокачка, классы и рекорд дней. ]]
		local weapon = Config.ById[weaponId]
		if not weapon then
			return { ok = false, err = "Неизвестная пушка" }
		end
		if Config.UnlockById[weaponId]
			and (player:GetAttribute(Config.UNLOCK_ATTR_PREFIX .. weaponId) or 0) < 1 then
			return { ok = false, err = "Сначала купи её" }
		end
		player:SetAttribute(Config.WEAPON_SELECTED_ATTR, weaponId)
		local st = cache[player]
		if st then st.selectedWeapon = weaponId end
		asyncWrite(player, "select " .. weaponId, function(old)
			old = type(old) == "table" and old or {}
			old.selectedWeapon = weaponId
			old.savedAt = os.time()
			return old
		end)
		return { ok = true, selected = weaponId }
	end
	if action == "unlock" then
		local entry = Config.UnlockById[weaponId]
		if not entry then
			return { ok = false, err = "Неизвестная пушка" }
		end
		if busy[player] then
			return { ok = false, err = "Подожди…" }
		end
		busy[player] = true
		local result = doUnlock(player, entry)
		busy[player] = nil
		tellMerchant(player, result)
		return result
	end
	if action ~= "upgrade" then
		return { ok = false, err = "Неизвестное действие" }
	end
	local weapon = Config.ById[weaponId]
	if not weapon then
		return { ok = false, err = "Неизвестная пушка" }
	end
	if busy[player] then
		return { ok = false, err = "Подожди…" }
	end
	busy[player] = true
	local result = doUpgrade(player, weapon)
	busy[player] = nil
	tellMerchant(player, result)
	return result
end

---------------------------------------------------------------- магазин пиратов
--[[ ⚠️ ВЫДАЧА ПАКОВ ВЫКЛЮЧЕНА — ЭТО БЫЛА ДЫРА В ЭКОНОМИКЕ.
     Здесь стояла заглушка «пока без Robux»: нажатие на цену начисляло пак
     сразу. Ничего, кроме нажатия, для этого не требовалось, а база у лобби
     и у игры общая (PirateProgress_v1) — то есть любой игрок мог накрутить
     себе любой баланс и увезти его в мир.
     Пока нет настоящей покупки, ответ один: отказ с понятным текстом.
     ⚠️ КОГДА БУДЕТ ДОНАТ, ФЛАГА НИЖЕ НЕДОСТАТОЧНО. Начислять пак можно
     только из MarketplaceService.ProcessReceipt по productId: это
     единственное место, где Roblox подтверждает оплату. Вызов клиента
     доверенным не становится ни при каком флаге. ]]
local SHOP_ENABLED = false
local SHOP_OFF_TEXT = "Покупка пиратов пока не введена"

shopRemote.OnServerInvoke = function(player, action, packIndex)
	if action ~= "buy" then
		return { ok = false, err = "Неизвестное действие" }
	end
	if not SHOP_ENABLED then
		return { ok = false, err = SHOP_OFF_TEXT }
	end
	local pack = Config.SHOP_PACKS[tonumber(packIndex) or 0]
	if not pack then
		return { ok = false, err = "Неизвестный пак" }
	end
	if not store then
		return { ok = false, err = "База данных недоступна" }
	end
	local st = cache[player]
	if not st then
		return { ok = false, err = "Данные ещё загружаются" }
	end
	if busy[player] then
		return { ok = false, err = "Подожди…" }
	end
	busy[player] = true

	st.pirate += pack.amount
	player:SetAttribute(Config.BALANCE_ATTR, st.pirate)
	appliedSavedAt[player] = os.time()

	asyncWrite(player, "shop pack " .. pack.amount, function(old)
		old = type(old) == "table" and old or {}
		old.pirate = math.max(0, math.floor((tonumber(old.pirate) or 0) + pack.amount))
		old.savedAt = os.time()
		return old
	end, function(ok)
		if not ok and player.Parent then
			-- запись не прошла — точечно откатываем начисление
			warn(LOG_TAG .. " откат пака " .. pack.amount .. " у " .. player.Name .. " (write error)")
			local st2 = cache[player]
			if st2 then
				st2.pirate = math.max(0, st2.pirate - pack.amount)
				player:SetAttribute(Config.BALANCE_ATTR, st2.pirate)
			end
		end
	end)

	print(string.format("%s %s получил пак %d монет (баланс %d)",
		LOG_TAG, player.Name, pack.amount, st.pirate))
	busy[player] = nil
	return { ok = true, pirate = st.pirate }
end

---------------------------------------------------------------- ежедневные награды

local function setDaily2Attrs(player, d)
	player:SetAttribute(Config.DAILY_UNLOCKED_ATTR, d.unlockedDay)
	player:SetAttribute(Config.DAILY_MASK_ATTR, d.mask)
	player:SetAttribute(Config.DAILY_UNLOCK_AT_ATTR, d.lastUnlock)
end

--[[ ⚠️ ОТКРЫТИЕ ДНЯ ПИШЕМ В БАЗУ СРАЗУ, А НЕ ТОЛЬКО В КЭШ.
     День открывается по времени (раз в 24 ч от lastUnlock). Если открыть его
     лишь в кэше, перезаход заново посчитал бы «с прошлого открытия прошли
     сутки» от старой метки — а при записи мы сравниваем с базой. Поэтому
     продвижение повторяется по базе внутри UpdateAsync: два сервера (лобби
     открыто дважды) не откроют один день дважды — второй увидит свежую метку. ]]
local function maybeAdvanceDaily(player)
	local st = cache[player]
	if not st or not store or busy[player] then return end
	local d = st.daily2
	local now = os.time()
	local was = { d.unlockedDay, d.mask, d.lastUnlock }
	local changed = Config.dailyAdvance(d, now) or d.fresh
	d.fresh = nil
	if not changed then return end
	setDaily2Attrs(player, d)
	appliedSavedAt[player] = now
	print(string.format("%s %s: ежедневка — открыт день %d", LOG_TAG, player.Name, d.unlockedDay))
	asyncWrite(player, "daily advance", function(old)
		old = type(old) == "table" and old or {}
		local od = type(old.daily2) == "table" and old.daily2 or {}
		if not Config.dailyAdvance(od, now) and type(old.daily2) == "table" then
			return nil   -- база уже продвинута (другой сервер) — ничего не пишем
		end
		old.daily2 = { unlockedDay = od.unlockedDay, mask = od.mask, lastUnlock = od.lastUnlock }
		old.savedAt = os.time()
		return old
	end, function(ok)
		if not ok and player.Parent and cache[player] then
			local d2 = cache[player].daily2
			d2.unlockedDay, d2.mask, d2.lastUnlock = was[1], was[2], was[3]
			setDaily2Attrs(player, d2)
		end
	end)
end

-- дни открываются и пока игрок сидит в лобби: таймер дошёл до нуля — день открыт
task.spawn(function()
	while true do
		task.wait(5)
		for player in pairs(cache) do
			if player.Parent then task.spawn(maybeAdvanceDaily, player) end
		end
	end
end)

local function rewardText(r)
	return r.kind == "pirate" and ("+" .. r.amount .. " пиратов") or ("предмет " .. tostring(r.id))
end

dailyRemote.OnServerInvoke = function(player, action, day)
	if action ~= "claim" then
		return { ok = false, err = "Неизвестное действие" }
	end
	if not store then
		return { ok = false, err = "База данных недоступна" }
	end
	local st = cache[player]
	if not st then
		return { ok = false, err = "Данные ещё загружаются" }
	end
	day = math.floor(tonumber(day) or 0)
	local reward = Config.DAILY_V2[day]
	if not reward then
		return { ok = false, err = "Нет такого дня" }
	end
	if busy[player] then
		return { ok = false, err = "Подожди…" }
	end
	maybeAdvanceDaily(player)
	local d = st.daily2
	local bit = 2 ^ (day - 1)
	if day > d.unlockedDay then
		return { ok = false, err = "День ещё не открыт" }
	end
	if bit32.btest(d.mask, bit) then
		return { ok = false, err = "Уже забрано" }
	end
	busy[player] = true

	-- мгновенно по кэшу, база — асинхронно с проверкой по ней же
	local now = os.time()
	d.mask = bit32.bor(d.mask, bit)
	if reward.kind == "pirate" then
		st.pirate += reward.amount
		player:SetAttribute(Config.BALANCE_ATTR, st.pirate)
	else
		st.dailyItems[reward.id] = true
		player:SetAttribute(Config.DAILY_ITEM_PREFIX .. reward.id, true)
	end
	setDaily2Attrs(player, d)
	appliedSavedAt[player] = now

	local failReason
	asyncWrite(player, "daily claim day " .. day, function(old)
		old = type(old) == "table" and old or {}
		local od = type(old.daily2) == "table" and old.daily2 or {}
		Config.dailyAdvance(od, now)
		if day > od.unlockedDay then failReason = "locked" return nil end
		if bit32.btest(od.mask, bit) then failReason = "claimed" return nil end
		od.mask = bit32.bor(od.mask, bit)
		old.daily2 = { unlockedDay = od.unlockedDay, mask = od.mask, lastUnlock = od.lastUnlock }
		if reward.kind == "pirate" then
			old.pirate = math.max(0, math.floor((tonumber(old.pirate) or 0) + reward.amount))
		else
			local items = type(old.dailyItems) == "table" and old.dailyItems or {}
			items[reward.id] = true
			old.dailyItems = items
			if reward.captain then
				-- капитан — навсегда на аккаунте (океан ставит его в команду молча)
				local caps = type(old.captains) == "table" and old.captains or {}
				caps[reward.captain] = true
				old.captains = caps
			end
		end
		old.savedAt = os.time()
		return old
	end, function(ok)
		if (not ok or failReason) and player.Parent then
			-- точечный откат именно этого дня (как у прокачки)
			warn(LOG_TAG .. " откат ежедневки (день " .. day .. ") у " .. player.Name
				.. " (" .. tostring(failReason or "write error") .. ")")
			local st2 = cache[player]
			if st2 then
				st2.daily2.mask = bit32.band(st2.daily2.mask, bit32.bnot(bit))
				if reward.kind == "pirate" then
					st2.pirate = math.max(0, st2.pirate - reward.amount)
					player:SetAttribute(Config.BALANCE_ATTR, st2.pirate)
				else
					st2.dailyItems[reward.id] = false
					player:SetAttribute(Config.DAILY_ITEM_PREFIX .. reward.id, false)
				end
				setDaily2Attrs(player, st2.daily2)
			end
		end
	end)

	print(string.format("%s %s забрал ежедневную награду: день %d, %s", LOG_TAG, player.Name, day, rewardText(reward)))
	busy[player] = nil
	return { ok = true, day = day, kind = reward.kind, amount = reward.amount, id = reward.id, captain = reward.captain, pirate = st.pirate }
end

---------------------------------------------------------------- админ-панель

local function isAdmin(player)
	if table.find(Config.ADMIN_USER_IDS or {}, player.UserId) then
		return true
	end
	return game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId
end

adminRemote.OnServerInvoke = function(player, action, argA, argB)
	if not isAdmin(player) then
		return { ok = false, err = "Нет прав" }
	end
	if not store then
		return { ok = false, err = "База данных недоступна" }
	end
	local st = cache[player]
	if not st then
		return { ok = false, err = "Данные ещё загружаются" }
	end
	if busy[player] then
		return { ok = false, err = "Подожди…" }
	end
	busy[player] = true

	local result
	if action == "resetBalance" then
		st.pirate = 0
		player:SetAttribute(Config.BALANCE_ATTR, 0)
		appliedSavedAt[player] = os.time()
		asyncWrite(player, "admin resetBalance", function(old)
			old = type(old) == "table" and old or {}
			old.pirate = 0
			old.savedAt = os.time()
			return old
		end)
		print(LOG_TAG .. " " .. player.Name .. ": баланс сброшен (админ)")
		result = { ok = true }
	elseif action == "resetUpgrades" then
		st.upgrades = {}
		for _, w in ipairs(Config.Weapons) do
			player:SetAttribute(Config.ATTR_PREFIX .. w.id, 0)
		end
		appliedSavedAt[player] = os.time()
		asyncWrite(player, "admin resetUpgrades", function(old)
			old = type(old) == "table" and old or {}
			old.upgrades = {}
			old.savedAt = os.time()
			return old
		end)
		print(LOG_TAG .. " " .. player.Name .. ": уровни прокачки сброшены (админ)")
		result = { ok = true }
	elseif action == "resetUnlocks" then
		st.unlocks = {}
		for _, u in ipairs(Config.Unlocks) do
			player:SetAttribute(Config.UNLOCK_ATTR_PREFIX .. u.id, 0)
		end
		appliedSavedAt[player] = os.time()
		asyncWrite(player, "admin resetUnlocks", function(old)
			old = type(old) == "table" and old or {}
			old.unlocks = {}
			old.savedAt = os.time()
			return old
		end)
		print(LOG_TAG .. " " .. player.Name .. ": разблокировки пушек сброшены (админ)")
		result = { ok = true }
	elseif action == "resetClasses" then
		st.class = { selected = "", levels = {} }
		for _, c in ipairs(Config.Classes) do
			st.class.levels[c.id] = 0
			player:SetAttribute(Config.CLASS_LEVEL_PREFIX .. c.id, 0)
		end
		player:SetAttribute(Config.CLASS_SELECTED_ATTR, "")
		appliedSavedAt[player] = os.time()
		asyncWrite(player, "admin resetClasses", function(old)
			old = type(old) == "table" and old or {}
			old.class = { selected = "", levels = {} }
			old.savedAt = os.time()
			return old
		end)
		print(LOG_TAG .. " " .. player.Name .. ": классы сброшены (админ)")
		result = { ok = true }
	elseif action == "dailySet" then
		-- тест анимаций (кнопка АДМИН в меню наград): «сегодня» = день argA,
		-- первые argB дней забраны — как todayIndex / claimedDays в макете.
		-- Метка открытия = сейчас, чтобы день не «перещёлкнулся» сам.
		local day = math.clamp(math.floor(tonumber(argA) or 1), 1, #Config.DAILY_V2)
		local cnt = math.clamp(math.floor(tonumber(argB) or 0), 0, #Config.DAILY_V2)
		local mask = 2 ^ cnt - 1
		local now = os.time()
		st.daily2 = { unlockedDay = day, mask = mask, lastUnlock = now }
		setDaily2Attrs(player, st.daily2)
		appliedSavedAt[player] = now
		asyncWrite(player, "admin dailySet", function(old)
			old = type(old) == "table" and old or {}
			old.daily2 = { unlockedDay = day, mask = mask, lastUnlock = now }
			old.savedAt = os.time()
			return old
		end)
		print(string.format("%s %s: ежедневка — день %d, забрано %d (админ)", LOG_TAG, player.Name, day, cnt))
		result = { ok = true }
	elseif action == "dailyNextDay" then
		-- тест: «прошли сутки» — сдвигаем метку открытия назад и продвигаем
		st.daily2.lastUnlock -= Config.DAILY_COOLDOWN
		local shifted = st.daily2.lastUnlock
		asyncWrite(player, "admin dailyNextDay", function(old)
			old = type(old) == "table" and old or {}
			local od = type(old.daily2) == "table" and old.daily2 or {}
			od.lastUnlock = shifted
			old.daily2 = od
			old.savedAt = os.time()
			return old
		end, function()
			if player.Parent then maybeAdvanceDaily(player) end
		end)
		print(LOG_TAG .. " " .. player.Name .. ": ежедневка +1 день (админ)")
		result = { ok = true }
	elseif action == "resetDaily" then
		st.daily = { claimed = 0, lastClaimAt = 0 }
		-- v2: цикл с начала (день 1 открыт сейчас), предметы ежедневки забираются
		local resetNow = os.time()
		st.daily2 = { unlockedDay = 1, mask = 0, lastUnlock = resetNow }
		setDaily2Attrs(player, st.daily2)
		for id in pairs(st.dailyItems) do
			st.dailyItems[id] = false
			player:SetAttribute(Config.DAILY_ITEM_PREFIX .. id, false)
		end
		player:SetAttribute(Config.DAILY_CLAIMED_ATTR, 0)
		player:SetAttribute(Config.DAILY_LAST_ATTR, 0)
		appliedSavedAt[player] = os.time()
		local resetAt = os.time()
		asyncWrite(player, "admin resetDaily", function(old)
			old = type(old) == "table" and old or {}
			-- если в базе уже более свежий клейм — сброс устарел, отменяем
			local cur = type(old.daily) == "table"
				and math.floor(tonumber(old.daily.lastClaimAt) or 0) or 0
			if cur >= resetAt then return nil end
			old.daily = { claimed = 0, lastClaimAt = 0 }
			old.daily2 = { unlockedDay = 1, mask = 0, lastUnlock = resetNow }
			old.dailyItems = {}
			old.savedAt = os.time()
			return old
		end)
		print(LOG_TAG .. " " .. player.Name .. ": ежедневка сброшена (админ)")
		result = { ok = true }
	elseif action == "resetDaysRecord" then
		--[[ ⚠️ ЕДИНСТВЕННОЕ МЕСТО, ГДЕ РЕКОРД ВЫЖИВАНИЯ ИДЁТ ВНИЗ.
		     Океан пишет его только через math.max (DaysRecord.server.lua) — иначе
		     короткий заход стирал бы честно набранные тридцать дней. Поэтому
		     раздутое число (сервер, где сутки крутили вручную, или старый баг с
		     зачётом чужого дня) убирается только отсюда, руками админа.
		     Правим ТОЛЬКО поле daysRecord: в том же ключе лежат баланс, прокачка
		     и классы, и трогать их незачем. ]]
		player:SetAttribute(Config.DAYS_RECORD_ATTR, 0)
		appliedSavedAt[player] = os.time()
		if ReplicatedStorage:FindFirstChild("DaysTop") then
			task.spawn(require(ReplicatedStorage.DaysTop).remove, player.UserId)   -- и с доски лучших
		end
		asyncWrite(player, "admin resetDaysRecord", function(old)
			old = type(old) == "table" and old or {}
			old.daysRecord = 0
			old.savedAt = os.time()
			return old
		end)
		print(LOG_TAG .. " " .. player.Name .. ": рекорд выживания сброшен (админ)")
		result = { ok = true }
	else
		result = { ok = false, err = "Неизвестное действие" }
	end

	busy[player] = nil
	return result
end

---------------------------------------------------------------- классы
-- Покупка/прокачка/выбор класса живут В ЭТОМ ЖЕ сервисе, потому что
-- делят баланс «Pirate» (один кэш-владелец) — иначе два сервиса дрались
-- бы за атрибут баланса и рассинхронивались. Пишем в тот же ключ базы,
-- трогая только old.class и (при покупке) old.pirate.

-- поднять класс на +1 уровень (покупка 0→1 или прокачка N→N+1)
local function doClassLevelUp(player, class)
	if not store then return { ok = false, err = "База данных недоступна" } end
	local st = cache[player]
	if not st then return { ok = false, err = "Данные ещё загружаются" } end
	local cl = st.class
	local level = cl.levels[class.id] or 0
	if level >= Config.MAX_CLASS_LEVEL then
		return { ok = false, err = "Уже максимум" }
	end
	local price = Config.classPriceFor(class, level)
	-- монеты не берём за то, чего в игре ещё нет, и за класс, который продаётся за Robux
	if class.soon or not price then return { ok = false, err = "Скоро" } end
	if st.pirate < price then
		return { ok = false, err = "Не хватает пиратов" }
	end
	local newLevel = level + 1
	local wasUnowned = level == 0
	local prevSelected = cl.selected -- чтобы вернуть прежний выбор при откате

	-- оптимистично применяем по кэшу; базу пишем асинхронно
	st.pirate -= price
	cl.levels[class.id] = newLevel
	player:SetAttribute(Config.BALANCE_ATTR, st.pirate)
	player:SetAttribute(Config.CLASS_LEVEL_PREFIX .. class.id, newLevel)
	local autoSelected = false
	if wasUnowned then
		-- покупка сразу делает класс выбранным (активным)
		cl.selected = class.id
		player:SetAttribute(Config.CLASS_SELECTED_ATTR, class.id)
		autoSelected = true
	end
	appliedSavedAt[player] = os.time()

	local failReason
	asyncWrite(player, "class " .. class.id .. " ->" .. newLevel, function(old)
		old = type(old) == "table" and old or {}
		local oc = type(old.class) == "table" and old.class or {}
		local ol = type(oc.levels) == "table" and oc.levels or {}
		local sLevel = math.clamp(math.floor(tonumber(ol[class.id]) or 0), 0, Config.MAX_CLASS_LEVEL)
		if sLevel >= Config.MAX_CLASS_LEVEL then failReason = "max"; return nil end
		local sPrice = Config.classPriceFor(class, sLevel)
		local sBalance = tonumber(old.pirate) or 0
		if sBalance < sPrice then failReason = "funds"; return nil end
		ol[class.id] = sLevel + 1
		oc.levels = ol
		if sLevel == 0 then oc.selected = class.id end -- покупка → выбран
		old.class = oc
		old.pirate = sBalance - sPrice
		old.savedAt = os.time()
		return old
	end, function(ok)
		if (not ok or failReason) and player.Parent then
			warn(LOG_TAG .. " откат класса " .. class.id .. " у " .. player.Name
				.. " (" .. tostring(failReason or "write error") .. ")")
			local st2 = cache[player]
			if st2 then
				st2.pirate += price
				st2.class.levels[class.id] = level
				player:SetAttribute(Config.BALANCE_ATTR, st2.pirate)
				player:SetAttribute(Config.CLASS_LEVEL_PREFIX .. class.id, level)
				if autoSelected then
					st2.class.selected = prevSelected
					player:SetAttribute(Config.CLASS_SELECTED_ATTR, prevSelected)
				end
			end
		end
	end)

	print(string.format("%s %s: класс %s → ур.%d (баланс %d)",
		LOG_TAG, player.Name, class.id, newLevel, st.pirate))
	return { ok = true, level = newLevel, pirate = st.pirate, selected = cl.selected }
end

-- выбрать (экипировать) уже купленный класс — без списания
local function doClassSelect(player, class)
	local st = cache[player]
	if not st then return { ok = false, err = "Данные ещё загружаются" } end
	if (st.class.levels[class.id] or 0) < 1 then
		return { ok = false, err = "Класс не куплен" }
	end
	if st.class.selected == class.id then
		return { ok = true, selected = class.id }
	end
	st.class.selected = class.id
	player:SetAttribute(Config.CLASS_SELECTED_ATTR, class.id)
	appliedSavedAt[player] = os.time()
	asyncWrite(player, "class select " .. class.id, function(old)
		old = type(old) == "table" and old or {}
		local oc = type(old.class) == "table" and old.class or {}
		local ol = type(oc.levels) == "table" and oc.levels or {}
		if (math.floor(tonumber(ol[class.id]) or 0)) < 1 then return nil end
		oc.selected = class.id
		old.class = oc
		old.savedAt = os.time()
		return old
	end)
	return { ok = true, selected = class.id }
end

-- Класс за Robux: сразу все три бонуса. Зовёт только LobbyProducts по чеку.
-- true — лишь когда запись дошла до базы: иначе Roblox пришлёт чек ещё раз.
do
	local grant = Instance.new("BindableFunction")
	grant.Name = "GrantClass"
	grant.OnInvoke = function(player, classId)
		local class = Config.ClassById[classId]
		if not (class and class.robux and store) then return false end
		local ok, err = pcall(function()
			store:UpdateAsync(keyFor(player.UserId), function(old)
				old = type(old) == "table" and old or {}
				local oc = type(old.class) == "table" and old.class or {}
				local ol = type(oc.levels) == "table" and oc.levels or {}
				ol[classId] = Config.MAX_CLASS_LEVEL
				oc.levels, oc.selected = ol, classId
				old.class = oc
				old.savedAt = os.time()
				return old
			end)
		end)
		if not ok then warn(LOG_TAG .. " класс " .. classId .. " не записан: " .. tostring(err)) return false end
		local st = cache[player]
		if st then
			st.class.levels[classId], st.class.selected = Config.MAX_CLASS_LEVEL, classId
			appliedSavedAt[player] = os.time()
		end
		player:SetAttribute(Config.CLASS_LEVEL_PREFIX .. classId, Config.MAX_CLASS_LEVEL)
		player:SetAttribute(Config.CLASS_SELECTED_ATTR, classId)
		return true
	end
	grant.Parent = script.Parent
end

classRemote.OnServerInvoke = function(player, action, classId)
	if action == "get" then
		local levels = {}
		for _, c in ipairs(Config.Classes) do
			levels[c.id] = player:GetAttribute(Config.CLASS_LEVEL_PREFIX .. c.id) or 0
		end
		return {
			ok = true,
			pirate = player:GetAttribute(Config.BALANCE_ATTR) or 0,
			selected = player:GetAttribute(Config.CLASS_SELECTED_ATTR) or "",
			levels = levels,
		}
	end
	local class = Config.ClassById[classId]
	if not class then
		return { ok = false, err = "Неизвестный класс" }
	end
	if busy[player] then
		return { ok = false, err = "Подожди…" }
	end
	busy[player] = true

	local result
	local level = cache[player] and cache[player].class.levels[class.id] or 0
	if action == "buy" then
		if level >= 1 then result = { ok = false, err = "Уже куплен" }
		else result = doClassLevelUp(player, class) end
	elseif action == "upgrade" then
		if level < 1 then result = { ok = false, err = "Сначала купите класс" }
		else result = doClassLevelUp(player, class) end
	elseif action == "select" then
		result = doClassSelect(player, class)
	else
		result = { ok = false, err = "Неизвестное действие" }
	end

	busy[player] = nil
	return result
end

print(LOG_TAG .. " service started")
