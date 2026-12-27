--[[
	ПЕРВЫЙ ОСТРОВ: ЯДОВИТАЯ СТАНЦИЯ, ПИРАТ И ПЛЕННЫЙ.

	Заменяет старый сценарий стартового острова (корова и пролёт камеры выключены).
	Сервер только поднимает остров и задаёт общий отсчёт. Анимации и катсцену ведёт
	клиент (PoisonCoveCutscene). Зелёное пятно на воде даёт сама станция.

	Обратный порядок здесь не годится: катсцена у каждого игрока начинается в свой
	момент — когда он сам увидел остров, — но показывает одно и то же.
]]

local Lighting          = game:GetService("Lighting")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local OceanClock        = require(ReplicatedStorage:WaitForChild("OceanClock"))
local AxeTools          = require(ReplicatedStorage:WaitForChild("AxeTools"))
local ToolDurability    = require(ReplicatedStorage:WaitForChild("ToolDurability"))
local hasIslandWeapon   = require(script.Parent:WaitForChild("IslandWeapon"))
local RunService        = game:GetService("RunService")
local Workspace         = game:GetService("Workspace")

local ISLAND_NAME = "StartIsle_SCENE"
local SCENE_FLAG = "PoisonCoveScene"

local STORY_DAY, STORY_FRACTION = 2, 0.30
local DIST_MIN, DIST_MAX = 520, 620 -- по курсу плота: виден с палубы и подходит сам
local HOLD_HALF_DAY, HOLD_RUNUP = 190, 30
local KEEP_SECONDS = 15 * 60
local SKIP_LEAD = 6 -- кнопка теста ставит часы за столько секунд до появления острова

local LAND_PREFIX = "island_terrain"

local function landCenter(island)
	local lo, hi
	for _, d in ipairs(island:GetDescendants()) do
		if d:IsA("BasePart") and d.Name:lower():sub(1, #LAND_PREFIX) == LAND_PREFIX then
			local half = d.Size * 0.5
			local a, b = d.Position - half, d.Position + half
			lo = lo and Vector3.new(math.min(lo.X, a.X), math.min(lo.Y, a.Y), math.min(lo.Z, a.Z)) or a
			hi = hi and Vector3.new(math.max(hi.X, b.X), math.max(hi.Y, b.Y), math.max(hi.Z, b.Z)) or b
		end
	end
	return lo and (lo + hi) * 0.5 or island:GetPivot().Position
end
-- Этой функцией пользуются аванпост и население других островов.
_G.StartIsleLandCenter = landCenter

local islandModel, sceneStarted, raisedAt = nil, false, 0

local function dayProgress()
	local t = Lighting.ClockTime
	if t >= 6 and t < 18 then return (t - 6) / 12 end
	return nil
end

local function prepare(island)
	islandModel, raisedAt = island, os.clock()
	Workspace:SetAttribute("PlanStationMissing", nil)
	island:SetAttribute("KeepAlive", true)
	island:SetAttribute("CaptiveSceneStartedAt", Workspace:GetServerTimeNow())
	Workspace:SetAttribute(SCENE_FLAG, true)
end

local function raiseIsland()
	if sceneStarted then return false, "остров уже поднимали" end
	sceneStarted = true
	if typeof(_G.SpawnIsland) ~= "function" then
		sceneStarted = false
		warn("[Ядовитый остров] _G.SpawnIsland не найден")
		return false, "нет спавнера"
	end
	local ok, why = _G.SpawnIsland({
		name = ISLAND_NAME, straight = true, distMin = DIST_MIN, distMax = DIST_MAX,
		attrs = { BulkScene = true }, -- на этом острове своя сцена с пленным, сцена Булька не нужна
	})
	local island = ok and Workspace:FindFirstChild(ISLAND_NAME)
	if not island then
		Workspace:SetAttribute("PlanStationMissing", true)
		Workspace:SetAttribute("PlanStationReady", false)
		warn("[Ядовитый остров] не поднялся: " .. tostring(why))
		return false, why
	end
	prepare(island)
	if typeof(_G.HoldIslandSpawns) == "function" then _G.HoldIslandSpawns(HOLD_HALF_DAY) end
	local c = landCenter(island)
	print(("[Ядовитый остров] поднят по курсу, центр суши %.0f %.0f %.0f"):format(c.X, c.Y, c.Z))
	return true
end
_G.StartIsleNow = raiseIsland -- кнопка теста в настройках

-- Тест: перевести мир к моменту появления острова. Дальше срабатывает обычное расписание.
_G.PoisonCoveSkipToSpawn = function()
	if sceneStarted then return false, "остров уже поднимали" end
	if typeof(_G.SetDayCount) ~= "function" or typeof(_G.SetDayClock) ~= "function" then
		return false, "часы мира не загружены"
	end
	local day = ReplicatedStorage:FindFirstChild("DayCount")
	if not day then return false, "нет DayCount" end
	_G.SetDayCount(math.max(day.Value, STORY_DAY))
	day:SetAttribute("Skipped", true) -- как и другие перемотки времени, гасит рекорды сервера
	_G.SetDayClock(STORY_FRACTION * OceanClock.day - SKIP_LEAD)
	return true
end

-- Остров из сохранения: сцену заново не поднимаем, принимаем готовый.
local function adoptSaved()
	if sceneStarted or Workspace:GetAttribute(SCENE_FLAG) ~= true then return false end
	sceneStarted = true
	task.spawn(function()
		for _ = 1, 80 do
			local island = Workspace:FindFirstChild(ISLAND_NAME)
			if island then
				prepare(island)
				return
			end
			task.wait(0.5)
		end
		warn("[Ядовитый остров] флаг из сохранения есть, острова нет — поднимаем заново")
		sceneStarted = false
		raiseIsland()
	end)
	return true
end

task.spawn(function()
	local day = ReplicatedStorage:WaitForChild("DayCount", 30)
	if not day then
		warn("[Ядовитый остров] нет DayCount — расписание не работает")
		return
	end
	while not sceneStarted do
		task.wait(2)
		if not adoptSaved() and not sceneStarted then
			local p = dayProgress()
			if p and day.Value >= STORY_DAY then
				if typeof(_G.HoldIslandSpawns) == "function" then _G.HoldIslandSpawns(HOLD_RUNUP) end
				if p >= STORY_FRACTION then raiseIsland() end
			end
		end
	end
end)

-- Держим остров четверть часа: за это время его увидят все, а океан уже заражён.
task.spawn(function()
	while true do
		task.wait(5)
		if islandModel and islandModel.Parent and islandModel:GetAttribute("KeepAlive")
			and os.clock() - raisedAt > KEEP_SECONDS
			and (not Workspace:GetAttribute("PlanStationReady") or Workspace:GetAttribute("PlanStationDone")) then
			local occupied = false
			local land = islandModel:GetAttribute("LandCenter")
			local radius = islandModel:GetAttribute("LandRadius") or 80
			for _, plr in ipairs(Players:GetPlayers()) do
				local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
				if hrp and typeof(land) == "Vector3" and (hrp.Position - land).Magnitude < radius + 20 then occupied = true end
			end
			if not occupied then islandModel:SetAttribute("KeepAlive", false) end
		end
	end
end)

-- Клиент сообщает, что сцена с рацией закончилась: игроку открывается миссия.
local missionStart = Instance.new("RemoteEvent")
missionStart.Name = "PoisonCoveMissionStart"
missionStart.Parent = ReplicatedStorage
local missionGiven = {}
missionStart.OnServerEvent:Connect(function(player)
	if missionGiven[player] or Workspace:GetAttribute(SCENE_FLAG) ~= true then return end
	missionGiven[player] = true
	local state = _G.GetQuestState(player)
	if not state or not player.Parent then return end
	if state.permanentlyCompleted.poisoncove_pirate then
		player:SetAttribute("PoisonCoveMissionActive", false)
		return
	end
	if not _G.TrackQuest(player, "poisoncove_pirate") then
		missionGiven[player] = nil
		return
	end
	if state.permanentlyCompleted.poisoncove_pirate or state.active.poisoncove_pirate.progress[1] == 1 then return end
	-- После рации HUD уже открыт. Повторный запуск отсекает missionGiven.
	if _G.NotifyPlayer and not hasIslandWeapon(player, AxeTools, ToolDurability.FIREARM_PREFIXES) then
		_G.NotifyPlayer(player, {
			type = "warn", title = "На острове пират!",
			body = "Сделай острогу до высадки — 4 бревна, 2 пластика и 1 верёвка.",
			duration = 8,
		})
	end
end)
Players.PlayerRemoving:Connect(function(player) missionGiven[player] = nil end)

if RunService:IsStudio() then
	Workspace:GetAttributeChangedSignal("PoisonCoveForceSpawn"):Connect(function()
		if Workspace:GetAttribute("PoisonCoveForceSpawn") then raiseIsland() end
	end)
end
