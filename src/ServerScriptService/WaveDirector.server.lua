-- WaveDirector.server.lua
-- Runs a fresh STORM every day, on a rotating world side (E / W / N / S). Independent of whether
-- last night's mobs were all killed:
--   • DAWN          → the old cloud clears; a FRESH side is rolled (always different from before)
--   • FOG_AT of day → the storm cloud rises on that side (WaveTelegraph.client shows the fog)
--   • DUSK          → this night's wave spawns from the cloud
--   • through night → the cloud stays up; it clears again at the next dawn
-- Published for everyone via workspace attributes:
--   • WaveDir       (Vector3) — the world direction the storm/wave comes from
--   • WaveTelegraph (bool)    — true once the cloud has risen (FOG_AT → next dawn), false otherwise
-- Spawning reuses each enemy spawner's OWN logic via globals (their continuous loops stay OFF):
--   _G.SpawnRaidBoat(dir, hpMult, dmgMult) / _G.SpawnSwimmingPirate(dir, hpMult) / _G.SpawnEnemyShip (только секретная волна)
-- Первый катер волны везёт ящик: выбитый экипаж или подбитый корпус этого
-- катера выбрасывает ящик (PiratePatrolBoat → _G.EjectRewardCrate → RewardCrate.server).

local Lighting          = game:GetService("Lighting")
local Players           = game:GetService("Players")
local Brain             = require(script.Parent:WaitForChild("BoarderBrain"))
local RaidRules         = require(script.Parent:WaitForChild("RaidRules"))
local Workspace         = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local dayCount = ReplicatedStorage:WaitForChild("DayCount")

-- the four world directions a wave can come from (DayNightCircle: day = ClockTime 6→18)
local DIRECTIONS = {
	Vector3.new(1, 0, 0),   -- East
	Vector3.new(-1, 0, 0),  -- West
	Vector3.new(0, 0, 1),   -- South
	Vector3.new(0, 0, -1),  -- North
}

-- hpMult относится к пловцам и резервному патрулю, crewHP — к каждому морпеху.
-- ⚠️ ЗОМБИ-ПОЖИРАТЕЛЕЙ В НОЧАХ БОЛЬШЕ НЕТ (решение владельца, 2026-12-25): нападают
-- только катера. Парусные корабли из обычных ночей тоже ушли.
-- Уровни катеров общие. Параметры боя ниже — для режима с абордажем.
local WAVES = {
	[1] = { boats = 1, levels = {1}, pirates = 2, hpMult = 1, crewHP = 20, reserveHP = 160, rounds = 3, pause = 12, damage = 1,
		squad = { crewHP = 20, rounds = 4, pause = 2, damage = 5 } },
	[2] = { boats = 1, levels = {1}, pirates = 1, hpMult = 1.1, crewHP = 72, rounds = 5, pause = 1.1, damage = 5.5 },
	[3] = { boats = 1, levels = {2}, pirates = 3, hpMult = 1.2, crewHP = 40, rounds = 4, pause = 2, damage = 3 },
	[4] = { boats = 2, levels = {2,3}, pirates = 4, hpMult = 1.35, crewHP = 40, rounds = 4, pause = 2, damage = 3 },
	[5] = { boats = 3, levels = {2,3,3}, pirates = 5, hpMult = 1.5, crewHP = 40, rounds = 4, pause = 2, damage = 3 },
}
local RAID_DMG_PER_NIGHT = 0.04 -- урон катеров по плоту растёт на 4% за каждую ночь осады

-- До осады только учебная ночь без тумана. Ночь 5 играет первую строку таблицы.
local SIEGE_FROM_DAY = 5

-- ⚠️ СЕКРЕТНАЯ ВОЛНА (тест): код 67 в поле дня кнопки «Начать ночь» — ночь пятого
-- дня, но вместо штатной волны выходит ОДИН ледяной корабль и больше ничего.
-- Действует один раз, на ближайший закат.
local secretWave = nil
local SECRET_WAVES = {
	frost = { ships = 1, pirates = 0, hpMult = 1.0, frostOnly = true },
}
_G.SetSecretWave = function(kind)
	secretWave = SECRET_WAVES[kind]
	print("[WaveDirector] секретная волна на ближайшую ночь: " .. tostring(kind))
	return secretWave ~= nil
end

local function waveFor(nightNumber)
	if secretWave then
		local w = secretWave
		secretWave = nil
		return w
	end
	if nightNumber == 3 then
		if not RaidRules.BOARDING then return RaidRules.warning end
		return { tutorial = true, pirates = 1, hpMult = 1 }
	end
	if nightNumber < SIEGE_FROM_DAY then return nil end
	return WAVES[nightNumber - SIEGE_FROM_DAY + 1]
end

local function raidPlan(wave, count, mult, night, living)
	if not RaidRules.BOARDING then
		if wave.tutorial or not wave.boats then return 0, 1, wave end
		return 0, 1, RaidRules.profile(night - SIEGE_FROM_DAY + 1, living)
	end
	if not wave.reserveHP then return count, mult, wave end
	-- В первый раз прыгают ровно двое. За третьего в кооперативе стреляет турель.
	local profile = count > wave.pirates and wave.squad or wave
	return wave.pirates, (count * mult - wave.reserveHP / 100) / wave.pirates, profile
end

local SPAWN_GAP = 1.3 -- пауза между спавнами: враги появляются ПО ОДНОМУ, а не всей пачкой (было 0.4)

local function isDay()
	local t = Lighting.ClockTime
	return t >= 6 and t < 18
end

-- a dedicated seeded RNG: the shared math.random rolled the SAME first side every session
local rng = Random.new(os.clock() * 1e6)
-- the side the LAST wave came from — so a fresh roll always lands on a DIFFERENT side (the fog
-- never rises twice in a row from the same direction)
local lastSideIndex = nil
local function rollSide()
	local idx = lastSideIndex
	if #DIRECTIONS <= 1 then
		idx = 1
	else
		repeat idx = rng:NextInteger(1, #DIRECTIONS) until idx ~= lastSideIndex
	end
	lastSideIndex = idx
	Workspace:SetAttribute("WaveDir", DIRECTIONS[idx])
end

-- night 1 is pitch-dark on the raft — glow every enemy so the player can actually see the threat.
-- The Highlight renders independent of scene lighting, so it reads even with no light on the raft.
local function highlightEnemy(inst)
	if typeof(inst) ~= "Instance" then return end
	local hl = Instance.new("Highlight")
	hl.Adornee = inst
	hl.FillTransparency = 1 -- ТОЛЬКО обводка — никакой заливки поверх модели
	hl.OutlineColor = Color3.fromRGB(255, 255, 255) -- белый контур: максимально читается в темноте
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop -- visible even in the dark / behind cover
	hl.Parent = inst
end

-- ══════════════ УЧЁТ ЖИВЫХ ВРАГОВ ВОЛНЫ (для кровати) ══════════════
-- Сигнал ПОЛОЖИТЕЛЬНЫЙ: Workspace.WaveClearedNight = номер ночи, волна которой
-- уже зачищена. Кровать пускает спать, только если это ТЕКУЩАЯ ночь.
--
-- Почему не «флаг WaveActive»: он давал две дыры. Во-первых, гонку на закате —
-- ночь наступает мгновенно, а цикл фазировки опрашивает время раз в 0.5с, и в
-- это окно игрок успевал лечь до выставления флага. Во-вторых, состояние жило в
-- замыкании каждой волны, и смерть недобитого моба ПРОШЛОЙ ночи снимала флаг
-- посреди новой. Теперь состояние одно на модуль и относится строго к текущей ночи.
local waveEnemies  = {}    -- [instance] = true, только враги ТЕКУЩЕЙ ночи
local waveSpawning = false -- волна ещё выходит (враги идут по одному)
local waveNight    = 0

if Workspace:GetAttribute("WaveClearedNight") == nil then
	Workspace:SetAttribute("WaveClearedNight", 0)
end

-- Считаем живых ПО ФАКТУ, а не счётчиком: счётчик рассинхронизируется, если враг
-- исчез без события (выгрузка, уход за границу мира, удаление извне).
local function aliveWaveEnemies()
	local alive = 0
	for inst in pairs(waveEnemies) do
		local alive_ = inst.Parent ~= nil
		if alive_ then
			local hum = inst:FindFirstChildWhichIsA("Humanoid")
			if hum and hum.Health <= 0 then alive_ = false end
			-- катер без экипажа или подбитый ещё плавает, но уже не враг
			if inst:GetAttribute("RaidOver") then alive_ = false end
		end
		if alive_ then alive += 1 else waveEnemies[inst] = nil end
	end
	return alive
end

local function markClearedIfDone()
	if waveSpawning or waveNight <= 0 then return end
	if aliveWaveEnemies() == 0 then
		Workspace:SetAttribute("WaveClearedNight", waveNight)
	end
end

-- Периодическая сверка: ловит и обычную зачистку, и врагов, пропавших молча.
task.spawn(function()
	while true do
		task.wait(1)
		markClearedIfDone()
	end
end)

-- Только носитель выходит без CrateGiven. Нет победы над ним — нет ящика.
-- Leftover mobs never block the next day's storm or wave.
local function spawnWave(nightNumber)
	-- Восстановление часов тоже выглядит как закат.
	if not secretWave and Workspace:GetAttribute("WaveClearedNight") == nightNumber then
		waveNight, waveSpawning, waveEnemies = nightNumber, false, {}
		return
	end
	local wave = waveFor(nightNumber)
	if not wave then
		-- В эту ночь никто не придёт.
		waveNight, waveSpawning, waveEnemies = nightNumber, false, {}
		Workspace:SetAttribute("WaveClearedNight", nightNumber)
		return
	end
	local dir = Workspace:GetAttribute("WaveDir")
	if typeof(dir) ~= "Vector3" then dir = nil end
	local hp = wave.hpMult or 1
	-- Снимок до первого ожидания. Уход и респавн посреди волны её уже не меняют.
	local living = 0
	for _, player in Players:GetPlayers() do
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum and Brain.living(hum.Health, char:GetAttribute("RescueState")) then living += 1 end
	end
	local count, pirateHp = 0, 1
	if RaidRules.BOARDING then count, pirateHp = Brain.wave(wave.pirates or 0, hp, living, wave.tutorial) end
	local passengers, passengerHp, profile = raidPlan(wave, count, pirateHp, nightNumber, living)
	print(("[WaveDebug] night %d wave, storm side dir=%s hpMult=%.2f"):format(nightNumber, tostring(dir), hp))

	-- эта ночь ещё не зачищена: сбрасываем список на СВОИХ врагов (остатки прошлых
	-- ночей больше не учитываются — иначе один зависший моб блокировал бы кровать)
	waveNight, waveSpawning, waveEnemies = nightNumber, true, {}
	Workspace:SetAttribute("WaveClearedNight", 0)
	local enemies = waveEnemies
	-- Поздний прыжок с уходящего катера относится только к его волне.
	local function trackWaveEnemy(inst)
		if enemies ~= waveEnemies then return end
		enemies[inst] = true
		if not waveSpawning then Workspace:SetAttribute("WaveClearedNight", 0) end
	end

	task.spawn(function()
		-- Спавн — в pcall: если _G.Spawn* бросит ошибку, корутина умрёт, не сняв
		-- waveSpawning, и ночь НИКОГДА не пометится зачищенной — кровать была бы
		-- мертва до перезапуска сервера.
		local ok, err = pcall(function()
		local glow = wave.tutorial or nightNumber == SIEGE_FROM_DAY
		local ships = {}
		local launches = {}
		local boats = 0
		Workspace:SetAttribute("RaidGoal", 0)
		for _ = 1, (wave.ships or 0) do
			if enemies ~= waveEnemies or isDay() then return end
			if _G.SpawnEnemyShip then
				local ship = _G.SpawnEnemyShip(dir, hp, wave.frostOnly)
				if typeof(ship) == "Instance" then
					ships[#ships + 1] = ship
					trackWaveEnemy(ship)
					if glow then highlightEnemy(ship) end
				end
			end
			task.wait(SPAWN_GAP)
		end
		-- a random ship carries tonight's reward crate
		if #ships > 0 then
			ships[rng:NextInteger(1, #ships)]:SetAttribute("CrateNight", nightNumber)
		end
		local dmg = 1 + RAID_DMG_PER_NIGHT * math.max(0, nightNumber - SIEGE_FROM_DAY)
		local ammo = not RaidRules.BOARDING and wave.boats and rng:NextNumber() < .5
		for i = 1, (wave.boats or 0) do
			if enemies ~= waveEnemies or isDay() then return end
			if _G.SpawnRaidBoat then
				-- Первый вышедший несёт ящик. Метка нужна до первого попадания.
				local boat, why, launch = _G.SpawnRaidBoat(dir, hp, dmg, RaidRules.BOARDING and trackWaveEnemy or nil,
					wave.levels[i], profile, boats == 0, ammo and boats == 0)
				if typeof(boat) == "Instance" then
					boats += 1
					Workspace:SetAttribute("RaidGoal", Workspace:GetAttribute("RaidGoal") + (boat:GetAttribute("RaidGoal") or 0))
					if launch then table.insert(launches, launch) end
					trackWaveEnemy(boat)
					if glow then highlightEnemy(boat) end
				else
					warn("[WaveDirector] боевой катер не вышел: " .. tostring(why))
				end
			end
			if i < wave.boats then task.wait(SPAWN_GAP) end
		end
		if not RaidRules.BOARDING then return end
		if #launches > 0 then count, pirateHp = passengers, passengerHp end
		-- Носитель известен до появления в мире: первого пловца могут убить сразу.
		local carrier = count > 0 and _G.SpawnAmmoCase and rng:NextNumber() < 0.5 and rng:NextInteger(1, count)
		for i = 1, count do
			if enemies ~= waveEnemies or isDay() then return end
			local launch
			if #launches > 0 then
				repeat
					local pending = false
					for j = 1, #launches do
						local result = launches[(i+j-2) % #launches + 1]()
						if result then launch = result break end
						if result == false then pending = true end
					end
					-- Успели потопить весь десант до высадки.
					if not pending and not launch then return end
					if not launch then task.wait(.2) end
					if enemies ~= waveEnemies or isDay() then return end
				until launch
			end
			if _G.SpawnSwimmingPirate then
				local p = _G.SpawnSwimmingPirate(dir, pirateHp, wave.tutorial, i == carrier, launch)
				if typeof(p) == "Instance" then
					trackWaveEnemy(p)
					if glow then highlightEnemy(p) end
				elseif i == carrier then
					carrier += 1 -- при неудачном спавне ящик достанется следующему
				end
			end
			task.wait(SPAWN_GAP)
		end
		end) -- конец pcall спавна

		-- ВСЕГДА снимаем «волна ещё выходит», даже если спавн упал: иначе ночь
		-- никогда не пометится зачищенной и кровать будет заблокирована навсегда
		if enemies ~= waveEnemies then return end
		waveSpawning = false
		if not ok then
			warn("[WaveDirector] спавн волны упал: " .. tostring(err) .. " — волна считается выпущенной")
		end
		markClearedIfDone() -- волна могла быть добита прямо во время спавна
	end)
end

-- the fog telegraph rises at this fraction of the day — доля дня, поэтому окно
-- подготовки масштабируется вместе с длиной суток (при дне 500с туман встаёт на
-- 300-й секунде и на подготовку остаётся ~200с)
local FOG_AT = 0.6

-- 0→1 through the day (ClockTime 6→18), nil at night
local function dayProgress()
	local t = Lighting.ClockTime
	if t >= 6 and t < 18 then return (t - 6) / 12 end
	return nil
end

-- the storm cloud is up from FOG_AT of the day, through the whole night, until the next dawn
-- ⚠️ ДО ПЯТОГО ДНЯ ТУМАНА НЕТ ВООБЩЕ.
-- Он предупреждает об осаде. Для учебного прохода поднятая стена без
-- атаки только пугала бы впустую. Ночь 5 наступает в конце пятого дня, и туман
-- поднимается в тот же день, за 40% до заката: игрок видит, что идёт первая.
local function stormUp()
	if dayCount.Value < SIEGE_FROM_DAY then return false end
	local p = dayProgress()
	return (p == nil) or (p >= FOG_AT) -- night → up; day → up only past FOG_AT (so it's OFF at dawn)
end

-- initial state
rollSide()
local wasDay = true -- при загрузке ночью первый опрос тоже должен запустить волну
Workspace:SetAttribute("WaveTelegraph", stormUp())

-- Day/night phasing — a fresh storm EVERY day, regardless of last night's leftovers:
--   dawn → stormUp() is already false early in the day, so the old cloud clears; roll a NEW side
--   FOG_AT of the day → stormUp() flips true and the cloud rises on that new side
--   dusk → tonight's wave spawns from the cloud (its OWN mobs, tracked separately for the crate)
task.spawn(function()
	while true do
		task.wait(0.5)
		local day = isDay()
		if day ~= wasDay then
			wasDay = day
			if day then
				rollSide()                -- DAWN: pick a fresh side for tonight's storm
				-- Ночь кончилась — снимаем блокировку кровати независимо от остатков.
				-- Иначе враг, который не умер и не удалился (застрял в геометрии,
				-- уплыл за границу мира), держал бы её бессрочно.
				waveSpawning, waveEnemies = false, {}
				if _G.DismissSwimmingPirates then _G.DismissSwimmingPirates() end
				if _G.DismissRaidBoats then _G.DismissRaidBoats() end -- с рассветом катера уходят
				if waveNight > 0 then
					Workspace:SetAttribute("WaveClearedNight", waveNight)
					waveNight = 0
				end
			else
				spawnWave(dayCount.Value) -- DUSK: send this night's wave from the cloud
			end
		end
		Workspace:SetAttribute("WaveTelegraph", stormUp())
	end
end)
