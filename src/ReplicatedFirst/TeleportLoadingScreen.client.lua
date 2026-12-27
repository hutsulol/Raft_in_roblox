local print, warn = (function() local RS = game:GetService("RunService") if RS:IsServer() then return print, warn end local P, W, Pl = print, warn, game:GetService("Players") local function ok() local p = Pl.LocalPlayer return p ~= nil and p:GetAttribute("DevLogs") == true end return function(...) if ok() then P(...) end end, function(...) if ok() then W(...) end end end)() -- DevLogs: клиентские логи видят только админы (флаг ставит DevLogFlag.server)
-- TeleportLoadingScreen.client.lua (destination side)
-- Lives in ReplicatedFirst of the Ocean place so Roblox runs it
-- before any other client script and we can dismiss the default
-- loading screen + draw our own.
--
-- Wait for a usable spawn view. Optional assets continue under their own
-- budget, without holding the server's boarding lock.

local Players          = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ReplicatedFirst  = game:GetService("ReplicatedFirst")
local RunService       = game:GetService("RunService")
local TweenService     = game:GetService("TweenService")

local startClock = os.clock()
local LOADING_BG_ASSET = "rbxassetid://111898515497348"
--[[ ⚠️ ФОН СНАЧАЛА ЦВЕТОМ, ПОТОМ КАРТИНКОЙ.
     Картинку шторки прогреть нельзя — она первая, до неё в кэше нет ничего.
     Пока она качается, ImageLabel показывает свой BackgroundColor3, и раньше
     это был чистый чёрный: игрок «заходил и ничего не видел». Тот же цвет, что
     у шторки лобби, читается как её продолжение и готов в первом же кадре. ]]
local LOADING_BG_COLOR = Color3.fromHex("0f0a28")

-- ⚠️ ШТАТНЫЙ ЭКРАН СНИМАЕМ НЕ ЗДЕСЬ, А ПОСЛЕ ТОГО, КАК ПОСТРОИЛИ СВОЙ.
-- Раньше он убирался до цикла ожидания LocalPlayer, и если тот не разрешался
-- за пять секунд, скрипт выходил по return — игрок оставался в мире вообще без
-- шторки, глядя на недогруженный плот.

-- ReplicatedFirst LocalScripts can start before LocalPlayer is
-- populated. Spin briefly until it is.
local player = Players.LocalPlayer
local waited = 0
while not player and waited < 5 do
	task.wait(0.05)
	waited += 0.05
	player = Players.LocalPlayer
end
if not player then
	warn("[DestLoadingScreen] LocalPlayer never resolved — aborting custom loader")
	return
end
local playerGui = player:WaitForChild("PlayerGui", 10)
if not playerGui then
	warn("[DestLoadingScreen] PlayerGui не появился за 10с — оставляю штатный экран")
	return
end

-- ── Build the ScreenGui ────────────────────────────────────────
local screenGui = Instance.new("ScreenGui")
screenGui.Name           = "DestinationLoadingScreen"
screenGui.ResetOnSpawn   = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder   = 10000   -- выше всех игровых гуёв, включая предупреждения
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent         = playerGui

local bg = Instance.new("ImageLabel")
bg.Name                  = "Background"
bg.Size                  = UDim2.fromScale(1, 1)
bg.Position              = UDim2.fromScale(0, 0)
bg.BackgroundColor3      = LOADING_BG_COLOR
bg.BackgroundTransparency = 0
bg.Image                 = LOADING_BG_ASSET
bg.ScaleType             = Enum.ScaleType.Crop
--[[ ⚠️ ШТОРКА ЗАБИРАЕТ КАСАНИЯ СЕБЕ.
     Пока она висела полсекунды, клики сквозь неё были неважны. Теперь она ждёт
     контент и может провисеть десяток секунд — а тап сквозь неё попадает в
     штатный джойстик, персонаж «идёт», сервер считает игрока готовым и плот
     трогается, пока человек смотрит в шторку. Active перехватывает ввод. ]]
bg.Active                = true
bg.Parent                = screenGui
screenGui.ScreenInsets = Enum.ScreenInsets.None
screenGui.ClipToDeviceSafeArea = false
pcall(function() ReplicatedFirst:RemoveDefaultLoadingScreen() end)

local loadingLabel = Instance.new("TextLabel")
loadingLabel.Name                = "LoadingLabel"
loadingLabel.AnchorPoint         = Vector2.new(0.5, 0.5)
loadingLabel.Position            = UDim2.new(0.5, 0, 0.85, 0)
loadingLabel.Size                = UDim2.new(0.5, 0, 0.08, 0)
loadingLabel.BackgroundTransparency = 1
loadingLabel.Text                = "Загрузка"
loadingLabel.TextColor3          = Color3.new(1, 1, 1)
loadingLabel.TextStrokeColor3    = Color3.new(0, 0, 0)
loadingLabel.TextStrokeTransparency = 0.4
loadingLabel.Font                = Enum.Font.GothamBold
loadingLabel.TextScaled          = true
loadingLabel.Parent              = screenGui
do
	local sc = Instance.new("UITextSizeConstraint")
	sc.MaxTextSize = 56
	sc.MinTextSize = 24
	sc.Parent      = loadingLabel
end

local barBg = Instance.new("Frame")
barBg.Name             = "BarBg"
barBg.AnchorPoint      = Vector2.new(0.5, 0.5)
barBg.Position         = UDim2.new(0.5, 0, 0.93, 0)
barBg.Size             = UDim2.new(0.5, 0, 0.04, 0)
barBg.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
barBg.BorderSizePixel  = 0
barBg.Parent           = screenGui
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent       = barBg
	local sc = Instance.new("UISizeConstraint")
	sc.MinSize = Vector2.new(400, 20)
	sc.MaxSize = Vector2.new(900, 40)
	sc.Parent  = barBg
end

local barFill = Instance.new("Frame")
barFill.Name             = "BarFill"
barFill.AnchorPoint      = Vector2.new(0, 0.5)
barFill.Position         = UDim2.new(0, 0, 0.5, 0)
barFill.Size             = UDim2.new(0, 0, 1, 0)
barFill.BackgroundColor3 = Color3.fromRGB(127, 200, 50)
barFill.BorderSizePixel  = 0
barFill.Parent           = barBg
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent       = barFill
end

-- Report progress from the entry checklist and the first-view asset jobs.
local progress = 0
local stepsDone, stepsTotal = 0, 1

local function setProgress(v)
	if v <= progress then return end
	progress = math.clamp(v, 0, 1)
	TweenService:Create(barFill, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = UDim2.new(progress, 0, 1, 0) }):Play()
end

task.spawn(function()
	while progress < 1 do
		local total = tonumber(ReplicatedFirst:GetAttribute("WarmupTotal")) or 0
		local done  = tonumber(ReplicatedFirst:GetAttribute("WarmupDone")) or 0
		-- половину полосы отдаём ассетам, половину — шагам ожидания
		local assets = (total > 0) and math.min(done / total, 1) or 0
		local steps  = stepsDone / math.max(stepsTotal, 1)
		setProgress(math.min(0.97, assets * 0.5 + steps * 0.5))
		task.wait(0.1)
	end
end)

local function fadeAndDestroy()
	progress = 1
	local finishTween = TweenService:Create(
		barFill,
		TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = UDim2.new(1, 0, 1, 0) }
	)
	finishTween:Play()
	finishTween.Completed:Wait()

	local fadeChildren = {}
	for _, desc in screenGui:GetDescendants() do
		if desc:IsA("ImageLabel") or desc:IsA("Frame") then
			table.insert(fadeChildren, { obj = desc, prop = "BackgroundTransparency" })
			if desc:IsA("ImageLabel") then
				table.insert(fadeChildren, { obj = desc, prop = "ImageTransparency" })
			end
		elseif desc:IsA("TextLabel") then
			table.insert(fadeChildren, { obj = desc, prop = "TextTransparency" })
			table.insert(fadeChildren, { obj = desc, prop = "TextStrokeTransparency" })
		end
	end
	local fadeDuration = 0.2
	local fadeStart = os.clock()
	while os.clock() - fadeStart < fadeDuration do
		local t = (os.clock() - fadeStart) / fadeDuration
		for _, e in fadeChildren do
			pcall(function()
				if not e.initial then e.initial = e.obj[e.prop] end
				e.obj[e.prop] = e.initial + (1 - e.initial) * math.min(1, t)
			end)
		end
		RunService.RenderStepped:Wait()
	end
	screenGui:Destroy()
end

--[[ ⚠️ СНАЧАЛА ДОКЛАД СЕРВЕРУ, ПОТОМ ЗАНАВЕС.
     Плот стоит на месте, пока все вошедшие не доложат о готовности
     (ServerScriptService/SpawnOnRaft): раньше игрок со слабым каналом
     просыпался в открытой воде — пока он грузился, плот уходил за горизонт.
     Эта точка — самый честный момент доклада: игра загружена, персонаж есть и
     мир вокруг него догружен, то есть человек действительно в игре.
     Ремоут ждём с таймаутом и в отдельном потоке: не нашёлся — просто гасим
     экран, сервер всё равно отпустит плот по своему таймауту. ]]
local function reportReady()
	task.spawn(function()
		-- The world is already visible. A saved game can start right in
		-- the station cutscene, which owns movement through the radio call.
		-- Hold only boarding, never the loading UI. Walking/jumping or
		-- the server's own deadline also releases SpawnOnRaft.
		if workspace:GetAttribute("PoisonCoveScene") or workspace:FindFirstChild("StartIsle_SCENE") then
			local untilReady = os.clock() + 5
			while screenGui.Parent and os.clock() < untilReady do task.wait(.05) end
			while not workspace:GetAttribute("PoisonCoveCutscenePlaying") and os.clock() < untilReady do
				local raft = workspace:FindFirstChild("Raft")
				local island = workspace:FindFirstChild("StartIsle_SCENE")
				local at = island and island:GetAttribute("LandCenter")
				if typeof(at) == "Vector3" and raft and raft.PrimaryPart and (at-raft.PrimaryPart.Position).Magnitude > 240 then break end
				task.wait(.1)
			end
			if workspace:GetAttribute("PoisonCoveCutscenePlaying") then
				local untilEnd = os.clock() + 30
				print("[DestLoadingScreen] boarding held for station scene")
				repeat task.wait(.1) until not workspace:GetAttribute("PoisonCoveCutscenePlaying") or os.clock() >= untilEnd
				local raft = workspace:FindFirstChild("Raft")
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if raft and raft.PrimaryPart and root then
					local gap = root.Position - raft.PrimaryPart.Position
					print(("[DestLoadingScreen] station handoff horizontal=%.1f vertical=%.1f"):format(Vector2.new(gap.X,gap.Z).Magnitude, gap.Y))
				end
			end
		end
		local ev = ReplicatedStorage:WaitForChild("RaftBoardingReady", 20)
		if ev and ev:IsA("RemoteEvent") then
			pcall(function() ev:FireServer() end)
		end
	end)
end

-- Keep a watchdog independent of the readiness loop. A failed decorative
-- download cannot turn an otherwise playable session into a permanent wait.
local dismissed = false
local function dismiss(reason)
	if dismissed then return end
	dismissed = true
	ReplicatedFirst:SetAttribute("CurtainLifting", true)
	print(("[DestLoadingScreen] lifting %s +%.2fs"):format(reason, os.clock()-startClock))
	reportReady()
	fadeAndDestroy()
	print(("[DestLoadingScreen] playable +%.2fs"):format(os.clock()-startClock))
end
task.delay(22, function() dismiss("watchdog") end)

local milestones = {}
local loggedPlacement = false
stepsTotal = 8
local function reached(key, value)
	if not value or milestones[key] then return end
	milestones[key] = os.clock() - startClock
	stepsDone += 1
end

-- The server places the character on the deck. Check both character and
-- raft again each frame: streaming and save restore can replace either.
local requestedAt, lastDeck, lastPosition
local stillSince, sceneSince = os.clock(), nil
-- Rebuilt rafts have many children named Raft_part. The first streamed
-- model may be empty, hidden or far away, even with a floor underfoot.
local function nearFloor(board, root)
	if not (board and board:IsA("BasePart") and board.CanCollide and board.Transparency < 1) then return false end
	local delta = root.Position - board.Position
	return delta.Y >= 0 and delta.Y <= 12 and delta.X^2 + delta.Z^2 <= 64
end
local floor
local function onDeck(raft, root)
	if not (raft and raft.PrimaryPart and root) then return false end
	local offset = raft.PrimaryPart.Position - root.Position
	if offset.Magnitude > 24 or math.abs(offset.Y) > 12 then return false end
	if floor and floor:IsDescendantOf(raft) and nearFloor(floor, root) then return true end
	for _, tile in raft:GetChildren() do
		if tile.Name ~= "Raft_part" then continue end
		local board = tile:FindFirstChild("raft_floor", true)
		if nearFloor(board, root) then
			floor = board
			return true
		end
	end
	return false
end

while not dismissed do
	RunService.RenderStepped:Wait()
	local now = os.clock()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (hum and hum.Health > 0 and root and root:IsDescendantOf(workspace)) then root = nil end
	local raft = workspace:FindFirstChild("Raft")
	local primary = raft and raft.PrimaryPart
	local at = (primary and primary.Position) or workspace:GetAttribute("RaftEntryPosition")
	if workspace.StreamingEnabled and typeof(at) == "Vector3" and (not requestedAt or (at-requestedAt).Magnitude > 64) then
		requestedAt = at
		task.spawn(function() pcall(function() player:RequestStreamAroundAsync(at, 4) end) end)
	end
	local camera = workspace.CurrentCamera
	local view = root and camera and camera.CameraSubject and camera.ViewportSize.Y > 1
		and (camera.CFrame.Position - root.Position).Magnitude < 60
	local sea = workspace:FindFirstChild("Swell") or workspace:FindFirstChild("SwellFallback")
	local ready = workspace:GetAttribute("RaftReady")
	local deck = onDeck(raft, root)
	if root and primary and ready and not loggedPlacement then
		loggedPlacement = true
		local gap = root.Position - primary.Position
		print(("[DestLoadingScreen] spawn +%.2fs horizontal=%.1f vertical=%.1f floor=%s"):format(
			now-startClock, Vector2.new(gap.X,gap.Z).Magnitude, gap.Y, tostring(deck)))
	end
	local warm = ReplicatedFirst:GetAttribute("WarmupRaftDone")
	local sky = ReplicatedFirst:GetAttribute("WarmupSkyDone")
	local hud = ReplicatedFirst:GetAttribute("WarmupIconsDone")
	reached("game", game:IsLoaded())
	reached("character", root)
	reached("raft", ready)
	reached("deck", deck)
	reached("camera", view)
	reached("water", sea)
	reached("mesh", warm)
	reached("art", sky and hud)

	-- A stationary anchored raft is valid. Restart the short stability
	-- window on a large correction, instead of requiring 40 moving frames.
	local position = primary and primary.Position
	if not deck or primary ~= lastDeck or not lastPosition or (position-lastPosition).Magnitude > 1.5 then
		stillSince = now
	end
	lastDeck, lastPosition = primary, position
	if game:IsLoaded() and ready and deck and view and sea and now-stillSince >= .25 then
		sceneSince = sceneSince or now
		if warm and ((sky and hud) or now-sceneSince >= .65) then
			dismiss(sky and hud and "ready" or "background-art")
		elseif not warm and now-sceneSince >= 7 then
			dismiss("deck-download-budget")
		end
	else
		sceneSince = nil
	end
end

local timings = {}
for _, name in ipairs({"game","character","raft","deck","camera","water","mesh","art"}) do
	local elapsed = milestones[name]
	table.insert(timings, name .. "=" .. (elapsed and ("%.2f"):format(elapsed) or "pending"))
end
print("[DestLoadingScreen] " .. table.concat(timings, " "))
