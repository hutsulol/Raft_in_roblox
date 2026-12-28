--------------------------------------------------------------------
-- LeaderBoardUI.client.lua (лобби)
-- Рисует таблицу лучших на настоящей доске Workspace.LeaderBoard.Screen.
-- Данные кладёт сервер (LeaderBoard.server.lua). Вкладка у каждого своя,
-- поэтому рисунок клиентский.
--------------------------------------------------------------------
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage:WaitForChild("LobbyMenuTheme"))
local Config = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local player = Players.LocalPlayer
local board = workspace:WaitForChild("LeaderBoard", 60)
if not board then return end
local screen = board:WaitForChild("Screen")

local rgb = Color3.fromRGB
local INK = rgb(20, 24, 36)
local MEDAL = { rgb(255, 200, 40), rgb(196, 208, 222), rgb(226, 140, 74) }
local BLUE = { rgb(38, 130, 224), rgb(30, 112, 200) }

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = parent
	return o
end
local function round(o, r) new("UICorner", { CornerRadius = UDim.new(0, r) }, o) end
local function label(parent, text, size, pos, box, align)
	local l = new("TextLabel", {
		BackgroundTransparency = 1, Text = text, TextSize = size, FontFace = Theme.numberFont,
		TextColor3 = Color3.new(1, 1, 1), Position = pos, Size = box, TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = align or Enum.TextXAlignment.Left,
	}, parent)
	-- тексту нужен Contextual, иначе рамка ляжет вокруг прямоугольника
	new("UIStroke", { Thickness = 4, Color = INK, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round }, l)
	return l
end

local gui = new("SurfaceGui", {
	Name = "LeaderBoardUI", Adornee = screen, Face = Enum.NormalId.Front, ResetOnSpawn = false,
	SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud, PixelsPerStud = 60, LightInfluence = 0.25,
	ClipsDescendants = true, MaxDistance = 250,
}, player:WaitForChild("PlayerGui"))

local function daysText(n)
	local a, b = n % 10, n % 100
	local word = (a == 1 and b ~= 11) and "день" or (a >= 2 and a <= 4 and (b < 12 or b > 14)) and "дня" or "дней"
	return n .. " " .. word
end

local kind = "All"
local tabs = {}
for i, t in { { "All", "ВСЁ ВРЕМЯ" }, { "Week", "НЕДЕЛЯ" } } do
	local b = new("TextButton", {
		Text = "", AutoButtonColor = false, Position = UDim2.new((i - 1) * 0.5, i == 1 and 12 or 6, 0, 12),
		Size = UDim2.new(0.5, -18, 0, 80),
	}, gui)
	round(b, 16)
	new("UIStroke", { Thickness = 5, Color = INK, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	label(b, t[2], 42, UDim2.new(), UDim2.fromScale(1, 1), Enum.TextXAlignment.Center)
	tabs[t[1]] = b
end

local function row(y, h)
	local f = new("Frame", { Position = UDim2.fromOffset(12, y), Size = UDim2.new(1, -24, 0, h) }, gui)
	round(f, 12)
	local pic = new("ImageLabel", { BackgroundColor3 = rgb(225, 238, 250), Position = UDim2.fromOffset(84, 4),
		Size = UDim2.fromOffset(h - 8, h - 8) }, f)
	round(pic, 10)
	return {
		frame = f, pic = pic,
		place = label(f, "", 42, UDim2.fromOffset(4, 0), UDim2.new(0, 76, 1, 0), Enum.TextXAlignment.Center),
		name = label(f, "", 36, UDim2.fromOffset(h + 90, 0), UDim2.new(1, -h - 300, 1, 0)),
		days = label(f, "", 38, UDim2.new(1, -206, 0, 0), UDim2.new(0, 194, 1, 0), Enum.TextXAlignment.Right),
	}
end
local rows = {}
for i = 1, 10 do rows[i] = row(104 + (i - 1) * 63, 58) end
local me = row(744, 82)
me.frame.BackgroundColor3 = rgb(70, 190, 70)
new("UIStroke", { Thickness = 5, Color = INK, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, me.frame)

local function shot(id) return ("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"):format(id) end

local function draw()
	for k, b in tabs do b.BackgroundColor3 = k == kind and rgb(255, 170, 30) or rgb(90, 104, 128) end
	local ok, list = pcall(HttpService.JSONDecode, HttpService, screen:GetAttribute(kind) or "[]")
	list = ok and list or {}
	local mine
	for i, r in rows do
		local d = list[i]
		r.frame.BackgroundColor3 = MEDAL[i] or BLUE[i % 2 + 1]
		r.place.Text = tostring(i)
		r.pic.Visible = d ~= nil
		r.pic.Image = d and shot(d.u) or ""
		r.name.Text = d and d.n or "Место свободно"
		r.name.TextTransparency = d and 0 or 0.35
		r.days.Text = d and daysText(d.d) or ""
		if d and d.u == player.UserId then mine = d.d end
	end
	local place = player:GetAttribute("TopPlace" .. kind)
	me.place.Text = place and tostring(place) or "—"
	me.pic.Image = shot(player.UserId)
	me.name.Text = "ТЫ"
	local own = mine or kind == "All" and (tonumber(player:GetAttribute(Config.DAYS_RECORD_ATTR)) or 0) or 0
	me.days.Text = own > 0 and daysText(own) or "—"
end

for k, b in tabs do b.Activated:Connect(function() kind = k draw() end) end
screen.AttributeChanged:Connect(draw)
player.AttributeChanged:Connect(function(n)
	if n == Config.DAYS_RECORD_ATTR or string.sub(n, 1, 8) == "TopPlace" then draw() end
end)
draw()
