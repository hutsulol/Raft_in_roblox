-- The save format is seconds since sunrise. The server owns time for all gameplay.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
if require(ReplicatedStorage:WaitForChild("BuildInfo")).isLobby() then return end
local clock = require(ReplicatedStorage:WaitForChild("OceanClock"))
local SkipDays = require(script.Parent:WaitForChild("SkipDays"))
local NightSummary = require(script.Parent:WaitForChild("NightSummary"))
local recordAttr = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig")).DAYS_RECORD_ATTR
local palette = require(ReplicatedStorage:WaitForChild("OceanSkyPalette"))

local DISABLE_NIGHT = false
local SLEEP_SPEED_MULT = 20
local SUN_STEP = 0.25

palette.installDefaultFog(Lighting)

local dayCount = Instance.new("IntValue")
dayCount.Name = "DayCount"
dayCount.Value = 1
dayCount.Parent = ReplicatedStorage

local sleepingCount = Instance.new("IntValue")
sleepingCount.Name = "SleepingPlayers"
sleepingCount.Parent = ReplicatedStorage

local request = Instance.new("RemoteEvent")
request.Name = "OceanTimeControl"
request.Parent = ReplicatedStorage

local cycleTime, elapsed = 0, 0
local summaryEvent = Instance.new("RemoteEvent")
summaryEvent.Name = "NightSummary"
summaryEvent.Parent = ReplicatedStorage

local function syncNight()
    if cycleTime < clock.day then
        _G.NightSummary = nil
    elseif not _G.NightSummary then
        _G.NightSummary = NightSummary.new()
    end
end

local function sendSummary(night, players)
    if _G.NightSummary then return end
    for _, player in ipairs(players) do
        if player.Parent == Players then
            local data = night:forPlayer(player, player:GetAttribute(recordAttr))
            if data then summaryEvent:FireClient(player, data) end
        end
    end
end

local holder, gesture, previewMinute
local lastContact, lastPreview = 0, 0
local lastBegin = {}

local function speed()
    if holder then return 0 end
    return if cycleTime >= clock.day and sleepingCount.Value > 0 then SLEEP_SPEED_MULT else 1
end

local function publish()
    syncNight()
    local hour = clock.hourAt(cycleTime)
    local now, rate = workspace:GetServerTimeNow(), speed()
    Lighting.ClockTime = hour
    Lighting:SetAttribute("CycleTime", cycleTime)
    Lighting:SetAttribute("CycleRate", rate)
    Lighting:SetAttribute("CycleAt", now)
    -- Clients receive the timestamp, time and sleep rate as one sample.
    Lighting:SetAttribute("OceanClockSample", HttpService:JSONEncode({now, cycleTime, rate}))
end

local function finish(commit)
    if not holder then return end
    local author, id = holder, gesture
    if commit then
        workspace:SetAttribute("RebirthEdited", true)
        cycleTime = clock.secondsAt(previewMinute / 60)
        dayCount:SetAttribute("Skipped", true)
    end
    holder, gesture, previewMinute = nil, nil, nil
    publish()
    Lighting:SetAttribute("ScrubMinute", nil)
    Lighting:SetAttribute("ScrubHolder", nil)
    if author.Parent == Players then
        request:FireClient(author, "finished", id, Lighting:GetAttribute("CycleAt"))
    end
end

request.OnServerEvent:Connect(function(player, action, id, minute)
    if player:GetAttribute("CanSetDayTime") ~= true then return end
    if typeof(id) ~= "number" or id % 1 ~= 0 or id < 1 or id > 2147483647 then return end
    if typeof(minute) ~= "number" or minute % 1 ~= 0 or minute < 0 or minute > 1439 then return end
    if DISABLE_NIGHT and (minute < 360 or minute >= 1080) then
        request:FireClient(player, "denied", id)
        return
    end
    local now = workspace:GetServerTimeNow()
    if action == "begin" then
        if holder or now - (lastBegin[player] or 0) < .07 then
            request:FireClient(player, "denied", id)
            return
        end
        lastBegin[player], lastContact, lastPreview = now, now, now
        holder, gesture, previewMinute = player, id, minute
        Lighting:SetAttribute("ScrubHolder", player.UserId)
        Lighting:SetAttribute("ScrubMinute", minute)
        publish()
    elseif player == holder and id == gesture then
        if action == "update" then
            lastContact, previewMinute = now, minute
            if now - lastPreview >= .055 then
                Lighting:SetAttribute("ScrubMinute", minute)
                lastPreview = now
            end
        elseif action == "end" then
            previewMinute = minute
            finish(true)
        end
    end
end)

Players.PlayerRemoving:Connect(function(player)
    lastBegin[player] = nil
    if holder == player then finish(true) end
end)

_G.StartNightNow = function(day)
    if DISABLE_NIGHT then return false, "ночи выключены (DISABLE_NIGHT)" end
    if cycleTime >= clock.day then return false, "уже ночь" end
    if day ~= nil and (type(day) ~= "number" or day % 1 ~= 0 or day < 1 or day > 999) then
        return false, "Введите целое число от 1 до 999"
    end
    -- Код 67 запускает ледяной корабль в ночь пятого дня.
    local frost = day == 67
    local target = frost and 5 or day or dayCount.Value
    local delta = target - dayCount.Value
    if delta ~= 0 and not _G.ExcludeSkippedDays then return false, "Дождитесь загрузки рекордов" end
    if frost and not (_G.SetSecretWave and _G.SetSecretWave("frost")) then
        return false, "Секретная волна недоступна"
    end

    finish(false)
    -- При повторе той же ночи старая отметка не должна открыть кровать до опроса директора.
    workspace:SetAttribute("RebirthEdited", true)
    workspace:SetAttribute("WaveClearedNight", 0)
    dayCount:SetAttribute("Skipped", true)
    if delta ~= 0 then
        _G.ExcludeSkippedDays(delta)
        dayCount.Value = target
    end
    cycleTime = clock.day
    publish()
    return true
end

_G.GetDayClock = function() return cycleTime end

-- Вызывает только SettingsMenuActions после проверки прав. Без ожиданий:
-- сохранение видит либо прежнее состояние, либо итог всех суток.
local nextSkip = 0
_G.SkipDays = function(count)
    local target, why = SkipDays.target(dayCount.Value, count)
    if not target then return false, why end
    if holder then return false, "Сначала отпустите ползунок времени" end
    if os.clock() < nextSkip then return false, "Подождите пару секунд" end
    if not (_G.RaftEconomyReady and _G.RaftEconomyReady() and _G.ExcludeSkippedDays
        and _G.SkipHungerTime and _G.PrepareRaftFarmSkip and _G.SkipIslandFarmHour
        and _G.SkipIncomeHour and _G.PassiveIncomeAdd and _G.AddPirate and _G.SpendPirate
        and _G.HouseFarmers) then
        return false, "Дождитесь загрузки плота и экономики"
    end
    nextSkip = os.clock() + 2
    local raftHour = _G.PrepareRaftFarmSkip()
    -- На рассвете Lighting может отставать от счётчика на SUN_STEP.
    SkipDays.hours(dayCount.Value, clock.hourAt(cycleTime), count, function(day, hour)
        _G.SkipIslandFarmHour(day, hour)
        _G.SkipIncomeHour()
        raftHour()
    end)
    _G.SkipHungerTime(clock.duration * count)
    -- Сутки перемотаны: выплаты за пропущенные часы к новой ночи не относятся.
    if _G.NightSummary then _G.NightSummary = NightSummary.new() end
    dayCount:SetAttribute("Skipped", true)
    _G.ExcludeSkippedDays(count)
    dayCount.Value = target
    return true, ("Пропущено суток: %d. Сейчас день %d"):format(count, target)
end

_G.GetDayCount = function() return dayCount.Value end
_G.SetDayCount = function(n)
    n = math.floor(tonumber(n) or 0)
    if n >= 1 then dayCount.Value = n end
end
_G.SetDayClock = function(t, restoring)
    t = tonumber(t)
    if not t or t ~= t then return end
    finish(false)
    if not restoring then workspace:SetAttribute("RebirthEdited", true) end
    cycleTime = math.clamp(t, 0, clock.duration - .01)
    _G.NightSummary = nil
    publish()
end

publish()
RunService.Heartbeat:Connect(function(dt)
    if workspace:GetAttribute("RebirthEnding") then return end
    if holder then
        if workspace:GetServerTimeNow() - lastContact > 5 then finish(true) end
        return
    end
    local wasDay = cycleTime < clock.day
    cycleTime = clock.advance(cycleTime, dt, speed())
    local length = if DISABLE_NIGHT then clock.day else clock.duration
    if cycleTime >= length then
        local night = _G.NightSummary
        _G.NightSummary = nil
        local finished = dayCount.Value
        dayCount.Value += math.floor(cycleTime / length)
        if not workspace:GetAttribute("RebirthEdited") and _G.RebirthDawn then _G.RebirthDawn(finished) end
        workspace:SetAttribute("RebirthEdited", nil)
        cycleTime %= length
        -- Только настоящий рассвет. Даём DaysRecord обработать DayCount.Changed.
        if night then task.delay(0.5, sendSummary, night, Players:GetPlayers()) end
    end
    if wasDay and cycleTime >= clock.day then
        syncNight()
    end
    elapsed += dt
    if elapsed >= SUN_STEP then
        elapsed %= SUN_STEP
        publish()
    end
end)
