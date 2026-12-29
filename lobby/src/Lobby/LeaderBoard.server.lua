--------------------------------------------------------------------
-- LeaderBoard.server.lua (лобби)
-- Раз в минуту читает таблицы лучших и кладёт их на доску
-- (Workspace.LeaderBoard.Screen, атрибуты All и Week). Рисует клиент:
-- LeaderBoardUI. Тройка лучших за всё время стоит на пьедестале своими
-- персонажами в их настоящей одежде. Движения чередует LobbyNpcAnimator:
-- ему достаточно объектов Animation внутри модели.
-- Пока место в таблице свободно, на нём стоит игрок из этого лобби:
-- пустого пьедестала не бывает.
--------------------------------------------------------------------
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserService = game:GetService("UserService")
local HttpService = game:GetService("HttpService")

local Top = require(ReplicatedStorage:WaitForChild("DaysTop"))
local Config = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local board = workspace:WaitForChild("LeaderBoard", 60)
if not board then return warn("[Топ] в Workspace нет LeaderBoard") end
local screen = board:WaitForChild("Screen")

local PERIOD = 60
-- штатные движения Roblox: у каждого места свои
local MOVES = {
	[Enum.HumanoidRigType.R15] = {
		{ 507771019, 507770677, 507777268 },   -- танец, ликует, танец 3
		{ 507776043, 507770239, 507770677 },   -- танец 2, машет, ликует
		{ 507770818, 507777268, 507770239 },   -- смеётся, танец 3, машет
	},
	[Enum.HumanoidRigType.R6] = {
		{ 182435998, 129423030, 182436935 },
		{ 182436842, 128777973, 129423030 },
		{ 129423131, 182436935, 128777973 },
	},
}
local SCALE = 1.2
local MEDAL = { Color3.fromRGB(255, 205, 50), Color3.fromRGB(214, 226, 240), Color3.fromRGB(240, 156, 92) }

local names = {}
local function fillNames(rows)
	local ask = {}
	for i = 1, math.min(10, #rows) do
		if not names[rows[i].u] then table.insert(ask, rows[i].u) end
	end
	if #ask > 0 then
		local ok, infos = pcall(UserService.GetUserInfosByUserIdsAsync, UserService, ask)
		if ok then for _, info in infos do names[info.Id] = info.DisplayName end end
	end
end

local standing = {} -- [место] = { id, model }
local function daysText(n)
	local a, b = n % 10, n % 100
	local word = (a == 1 and b ~= 11) and "день" or (a >= 2 and a <= 4 and (b < 12 or b > 14)) and "дня" or "дней"
	return n .. " " .. word
end

-- имя и дни над головой
local function plate(model, place)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Plate"
	gui.Size = UDim2.fromScale(6.4, 2)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 4.6 * SCALE, 0)
	gui.Adornee = model.PrimaryPart
	gui.MaxDistance, gui.LightInfluence = 110, 0
	for i, name in { "Who", "Days" } do
		local l = Instance.new("TextLabel")
		l.Name = name
		l.BackgroundTransparency = 1
		l.FontFace = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.Heavy)
		l.TextScaled = true
		l.TextColor3 = i == 1 and Color3.new(1, 1, 1) or MEDAL[place]
		l.Position, l.Size = UDim2.fromScale(0, i == 1 and 0 or 0.52), UDim2.fromScale(1, 0.48)
		local s = Instance.new("UIStroke")
		s.Thickness, s.Color = 3, Color3.fromRGB(20, 24, 36)
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual   -- текст
		s.Parent = l
		l.Parent = gui
	end
	gui.Parent = model
end
local function caption(place, name, days)
	local s = standing[place]
	local gui = s and s.model and s.model:FindFirstChild("Plate")
	if not gui then return end
	gui.Who.Text = name
	gui.Days.Text = days and daysText(days) or "место свободно"
end

local function stand(place, userId)
	local old = standing[place]
	if old and old.id == userId then return end
	if old and old.model then old.model:Destroy() end
	standing[place] = nil
	local block = board:FindFirstChild("Place" .. place)
	if not userId or not block then return end
	local ok, model = pcall(Players.CreateHumanoidModelFromUserId, Players, userId)
	if not ok or not model then return end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not hum or not root then model:Destroy() return end
	model.Name = "Best" .. place
	model.PrimaryPart = root
	model:ScaleTo(SCALE)
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	for _, d in model:GetDescendants() do
		if d:IsA("BaseScript") then d:Destroy()
		elseif d:IsA("BasePart") then d.CanCollide, d.CanTouch, d.CanQuery = false, false, false end
	end
	root.Anchored = true
	for i, id in MOVES[hum.RigType][place] do
		local anim = Instance.new("Animation")
		anim.Name = "Move" .. i
		anim.AnimationId = "rbxassetid://" .. id
		anim.Parent = model
	end
	plate(model, place)
	local lift = hum.RigType == Enum.HumanoidRigType.R6 and 3 * SCALE or hum.HipHeight + root.Size.Y / 2
	model:PivotTo(block.CFrame * CFrame.new(0, block.Size.Y / 2 + lift, 0))
	model.Parent = board
	standing[place] = { id = userId, model = model }
end

-- На пьедестале лучшие, на свободных местах — игроки этого лобби по рекорду.
local filling = false
local function fillPodium(rows)
	if filling then return end   -- персонажи грузятся не сразу: двух заливок разом не надо
	filling = true
	local ok, err = pcall(function()
	local used, list = {}, {}
	for i = 1, 3 do
		if rows[i] then
			list[i] = { u = rows[i].u, n = names[rows[i].u] or "Игрок", d = rows[i].d }
			used[rows[i].u] = true
		end
	end
	local here = {}
	for _, p in Players:GetPlayers() do
		if not used[p.UserId] and p.UserId > 0 then table.insert(here, p) end
	end
	table.sort(here, function(a, b)
		local da, db = tonumber(a:GetAttribute(Config.DAYS_RECORD_ATTR)) or 0, tonumber(b:GetAttribute(Config.DAYS_RECORD_ATTR)) or 0
		if da ~= db then return da > db end
		return a.UserId < b.UserId
	end)
	for i = 1, 3 do
		if not list[i] and #here > 0 then
			local p = table.remove(here, 1)
			local record = tonumber(p:GetAttribute(Config.DAYS_RECORD_ATTR)) or 0
			list[i] = { u = p.UserId, n = p.DisplayName, d = record > 0 and record or nil }
		end
		stand(i, list[i] and list[i].u)
		if list[i] then caption(i, list[i].n, list[i].d) end
	end
	end)
	filling = false
	if not ok then warn("[Топ] пьедестал: " .. tostring(err)) end
end

local lastBest = {}
local function refresh()
	for _, kind in { "All", "Week" } do
		local rows = Top.read(kind)
		if rows then
			fillNames(rows)
			local out = {}
			for i = 1, math.min(10, #rows) do
				out[i] = { u = rows[i].u, d = rows[i].d, n = names[rows[i].u] or "Игрок" }
			end
			screen:SetAttribute(kind, HttpService:JSONEncode(out))
			local place = {}
			for i, row in rows do place[row.u] = i end
			for _, p in Players:GetPlayers() do p:SetAttribute("TopPlace" .. kind, place[p.UserId]) end
			if kind == "All" then lastBest = rows end
		end
		if kind == "All" then fillPodium(lastBest) end
	end
end

-- Рекорды, поставленные до появления таблицы: вносим, когда игрок зашёл
local function watch(player)
	local function push() Top.submit("All", player.UserId, player:GetAttribute(Config.DAYS_RECORD_ATTR)) end
	player:GetAttributeChangedSignal(Config.DAYS_RECORD_ATTR):Connect(push)
	push()
end
Players.PlayerAdded:Connect(watch)
Players.PlayerAdded:Connect(function()
	task.wait(2)
	fillPodium(lastBest)   -- пустое место занимаем сразу, не ждём минуту
end)
for _, p in Players:GetPlayers() do watch(p) end

while true do
	local ok, err = pcall(refresh)
	if not ok then warn("[Топ] " .. tostring(err)) end
	task.wait(PERIOD)
end
