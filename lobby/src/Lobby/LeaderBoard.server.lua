--------------------------------------------------------------------
-- LeaderBoard.server.lua (лобби)
-- Раз в минуту читает таблицы лучших и кладёт их на доску
-- (Workspace.LeaderBoard.Screen, атрибуты All и Week). Рисует клиент:
-- LeaderBoardUI. Тройка лучших за всё время стоит на пьедестале своими
-- персонажами; танцевать их включает LobbyNpcAnimator, ему достаточно
-- объекта Animation внутри модели.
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
local DANCE = {
	[Enum.HumanoidRigType.R15] = "rbxassetid://507771019",
	[Enum.HumanoidRigType.R6] = "rbxassetid://182435998",
}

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
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	for _, d in model:GetDescendants() do
		if d:IsA("BaseScript") then d:Destroy()
		elseif d:IsA("BasePart") then d.CanCollide, d.CanTouch, d.CanQuery = false, false, false end
	end
	root.Anchored = true
	local anim = Instance.new("Animation")
	anim.Name = "Dance"
	anim.AnimationId = DANCE[hum.RigType]
	anim.Parent = model
	local lift = hum.RigType == Enum.HumanoidRigType.R6 and 3 or hum.HipHeight + root.Size.Y / 2
	model:PivotTo(block.CFrame * CFrame.new(0, block.Size.Y / 2 + lift, 0))
	model.Parent = board
	standing[place] = { id = userId, model = model }
end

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
			if kind == "All" then
				for i = 1, 3 do stand(i, rows[i] and rows[i].u) end
			end
		end
	end
end

-- Рекорды, поставленные до появления таблицы: вносим, когда игрок зашёл
local function watch(player)
	local function push() Top.submit("All", player.UserId, player:GetAttribute(Config.DAYS_RECORD_ATTR)) end
	player:GetAttributeChangedSignal(Config.DAYS_RECORD_ATTR):Connect(push)
	push()
end
Players.PlayerAdded:Connect(watch)
for _, p in Players:GetPlayers() do watch(p) end

while true do
	local ok, err = pcall(refresh)
	if not ok then warn("[Топ] " .. tostring(err)) end
	task.wait(PERIOD)
end
