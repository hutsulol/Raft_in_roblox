--[[ Трекер и журнал заданий без Roblox. Каждое свойство ставим ещё и настоящему
     объекту из @lune/roblox: опечатка в имени или неверный тип роняет тест.
     Это НЕ проверка вида: положение, шрифты и 3D видны только в игре. ]]
local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local Mock = require("./save_mock")
local task = Mock.clock()
local sounds, sent, selected = {}, {}, { SelectedObject = nil }

local function signal()
	local s = Mock.signal()
	function s:Once(fn) table.insert(self, fn) end
	return s
end
local signals = { "Activated", "Destroying", "Changed" }
local methods = {}
local function node(class)
	local n = { real = R.Instance.new(class), children = {}, signals = {}, attrs = {}, changed = {} }
	for _, name in ipairs(signals) do n.signals[name] = signal() end
	return setmetatable(n, {
		__index = function(t, k)
			if methods[k] then return methods[k] end
			if k == "Parent" then return rawget(t, "up") end
			if k == "AbsoluteSize" then
				local size = t.real.Size
				return R.Vector2.new(size.X.Offset, size.Y.Offset)
			elseif k == "AbsolutePosition" then return R.Vector2.new(10, 20) end
			return t.signals[k] or t.real[k]
		end,
		__newindex = function(t, k, v)
			if k == "Parent" then
				rawset(t, "up", v)
				if v then table.insert(v.children, t) end
				return
			end
			t.real[k] = v
			for _, fn in ipairs(t.changed) do fn(k) end
		end,
	})
end
function methods:GetChildren() return table.clone(self.children) end
function methods:GetDescendants()
	local list = {}
	for _, c in ipairs(self.children) do
		table.insert(list, c)
		for _, d in ipairs(c:GetDescendants()) do table.insert(list, d) end
	end
	return list
end
function methods:IsA(k) return self.real:IsA(k) end
function methods:FindFirstChild(name, deep)
	for _, c in ipairs(deep and self:GetDescendants() or self.children) do if c.Name == name then return c end end
end
methods.WaitForChild = methods.FindFirstChild
function methods:FindFirstChildOfClass(k) for _, c in ipairs(self.children) do if c.ClassName == k then return c end end end
function methods:IsDescendantOf(o)
	local up = self.Parent
	while up do if up == o then return true end up = up.Parent end
	return false
end
function methods:Destroy()
	local up = self.Parent
	if up then table.remove(up.children, assert(table.find(up.children, self))) end
	rawset(self, "up", nil)
end
function methods:ClearAllChildren() for _, c in ipairs(self:GetChildren()) do c:Destroy() end end
function methods:SetAttribute(k, v) self.attrs[k] = v end
function methods:GetAttribute(k) return self.attrs[k] end

local playerGui = node("Folder")
for _, pair in ipairs({ { "BackpackButton", "OpenInventory" }, { "ShopButtonGui", "ShopButton" } }) do
	local gui, button = node("ScreenGui"), node("TextButton")
	gui.Name, button.Name, button.Size = pair[1], pair[2], R.UDim2.fromOffset(60, 60)
	gui.Parent, button.Parent = playerGui, gui
end
local player = { WaitForChild = function() return playerGui end }
local input, frame, remote = signal(), signal(), signal()
local questState = { OnClientEvent = remote, FireServer = function(_, ...) table.insert(sent, { ... }) end }
local camera = { CameraType = R.Enum.CameraType.Custom, ViewportSize = R.Vector2.new(844, 390),
	GetPropertyChangedSignal = function() return signal() end }
local modules = {
	QuestHudPlacement = { bind = function() return function() end end },
	QuestSounds = { play = function(name) table.insert(sounds, name) end },
	AssetFind = { find = function() end }, BuildingLevels = { KINDS = {} }, ModelIcon = {},
}
local storage = setmetatable({ WaitForChild = function(_, k) return k == "QuestState" and questState or k end }, { __index = function(_, k) return k end })
local env = { task = task, script = { Parent = storage }, _G = {}, warn = error, print = print,
	os = { clock = function() return task.now end }, Instance = { new = node },
	workspace = { CurrentCamera = camera, GetAttribute = function() end },
	game = { GetService = function(_, k)
		return ({ TweenService = { Create = function(_, o, _, goal)
			return { Completed = { Once = function(_, fn) task.defer(fn, R.Enum.PlaybackState.Completed) end },
				Play = function() for key, v in pairs(goal) do o[key] = v end end }
		end }, RunService = { RenderStepped = { Connect = function(_, fn)
			local c = { on = true, Disconnect = function(self) self.on = false end }
			task.spawn(function() while true do task.wait(0.05) if not c.on then return end fn() end end)
			return c
		end }, IsServer = function() return true end }, Players = { LocalPlayer = player }, ReplicatedStorage = storage,
			UserInputService = { InputBegan = input }, GuiService = selected })[k]
	end },
}
for _, k in ipairs({ "UDim2", "UDim", "Color3", "Vector2", "ColorSequence", "TweenInfo" }) do env[k] = R[k] end
env.Enum = R.Enum
env.TweenInfo = env.TweenInfo or { new = function() return true end }
env.require = function(k) return assert(modules[k], k) end
modules.HudScale = {}
modules.QuestPresentation = luau.load(fs.readFile("src/ReplicatedStorage/QuestPresentation.lua"), { environment = env })()

local function quest(id, progress, goal, extra)
	local q = { id = id, title = "Дело " .. id, icon = "rbxassetid://1", objectives = { { label = "Цель " .. id, progress = progress, goal = goal } },
		reward = { why = "на молоток", parts = { { name = "Log", label = "Бревно", count = 4, icon = "rbxassetid://2" },
			{ name = "Coins", label = "Монеты", count = 140, icon = "rbxassetid://3" } } } }
	for k, v in pairs(extra or {}) do q[k] = v end
	return q
end

-- ── Трекер ──
local view = modules.QuestPresentation.new(player)
view.hasHelp = function(id) return id == "a" end
view.muted = true
view:Render(quest("a", 0, 3))
assert(not view.screen.Enabled)
view.muted = false
view:Render(quest("a", 0, 3))
assert(view.screen.Enabled and view.open and view.helpWrap.Visible and not view.flash.Visible, "первый показ — без вспышки")
assert(view.objective.Text == "Цель a" and view.counter.Text == "0/3" and view.why.Text == "на молоток")
task.step(7)
assert(not view.open and view.root.Size.Y.Offset == 50 and not view.foot.Visible, "сам сворачивается")
view:Render(quest("a", 1, 3))
assert(not view.open and view.counter.Text == "1/3", "прогресс карточку не раскрывает")
for _, fn in ipairs(view.card.Activated) do fn() end
assert(view.open)

-- Телефон: свёрнутое задание — одна строка с названием, касание шире строки.
modules.HudScale.phoneLayout = {}
local strip = modules.QuestPresentation.new(player)
strip:Render(quest("a", 0, 3))
assert(strip.open and not strip.tap.Visible)
task.step(7)
assert(not strip.open and strip.root.Size.Y.Offset == 34 and strip.objective.Visible and not strip.foot.Visible)
assert(strip.tap.Visible and strip.tap.Size.Y.Offset * .8 >= 44)
for _, fn in ipairs(strip.tap.Activated) do fn() end
assert(strip.open and strip.objective.Size.X.Offset == 186 and strip.foot.Visible)
strip:Render(nil)
modules.HudScale.phoneLayout = nil

-- Награда и сразу следующий снимок: новое задание ждёт конца праздника.
view:Complete({ quest = "a", title = "Дело a", parts = quest("a", 3, 3).reward.parts })
view:Complete({ quest = "z", title = "Дело z", parts = quest("z", 3, 3).reward.parts })
view:Render(quest("b", 0, 8))
task.step(0.5)
assert(view.flash.Visible and view.flashTitle.Text == "Дело a" and view.objective.Text == "Цель a")
assert(playerGui:GetAttribute("RewardRevealBusy") == true)
task.step(1)
assert(#view.flyArea.children == 2, "иконки летят")
task.step(6)
assert(#view.flyArea.children == 0 and not view.busy and playerGui:GetAttribute("RewardRevealBusy") == false)
assert(view.objective.Text == "Цель b" and not view.helpWrap.Visible and view.counter.Text == "0/8")
assert(table.find(sounds, "Quest_Complete") and table.find(sounds, "Quest_RewardPop") and table.find(sounds, "Quest_New"))
assert(not view.flash.Visible)

-- Награда уменьшена, потом заданий не осталось, потом награда при пустом трекере.
view:Failure("Вас заметили")
assert(view.flash.Visible and view.flashText.Text == "Награда уменьшена вдвое")
local halved = quest("b", 0, 8)
halved.reward.parts[1].originalCount = 8
view:Render(halved)
local half = false
for _, d in ipairs(view.chipBox:GetDescendants()) do half = half or d.ClassName == "TextLabel" and d.Text == "<s>8</s> 4" end
assert(half, "было и стало рядом")
task.step(4)
assert(not view.flash.Visible)
view:Render(nil)
assert(not view.screen.Enabled)
view:Complete({ quest = "y", title = "y", parts = {} })
task.step(4)
assert(not view.screen.Enabled and not view.busy)
-- Ошибка в анимации не запирает трекер.
env.warn = function() end
view:Complete({ quest = "x", title = "x", parts = { {} } })
task.step(4)
view:Render(quest("c", 0, 1))
assert(view.screen.Enabled and view.objective.Text == "Цель c")

-- ── Журнал ──
luau.load(fs.readFile("src/StarterPlayerScripts/Quests/QuestMenu.client.lua"), { environment = env })()
local gui = env._G.QuestMenuScreenGui
local function state(data) for _, fn in ipairs(remote) do fn("state", data) end end
local function press(key) input:fire({ KeyCode = R.Enum.KeyCode[key] }, false) end
local function texts()
	local all = {}
	for _, d in ipairs(gui:GetDescendants()) do if d.ClassName == "TextLabel" then table.insert(all, d.Text) end end
	return table.concat(all, "|")
end
state({ quests = { quest("a", 1, 3, { tracked = true }), quest("b", 0, 1), quest("done", 1, 1, { completed = true }) },
	nextUp = { title = "Таверна", icon = "", model = "IslandHall" },
	goal = { model = "Raft_fishing_spot", why = "на улучшение рыбацкого места", level = 1, have = 230, need = 400 } })
press("J")
assert(gui.Enabled and sent[#sent][1] == "getState")
local shown = texts()
for _, word in ipairs({ "Дело a", "Цель a", "1/3", "Таверна", "Улучшение рыбацкого места", "230/400", "на молоток" }) do
	assert(shown:find(word, 1, true), word)
end
assert(gui:FindFirstChild("b", true) and not gui:FindFirstChild("done", true) and not gui:FindFirstChild("a", true))
selected.SelectedObject = gui:FindFirstChild("b", true)
for _, fn in ipairs(selected.SelectedObject.Activated) do fn() end
assert(sent[#sent][1] == "track" and sent[#sent][2] == "b")
state({ quests = { quest("b", 0, 1, { tracked = true }), quest("a", 1, 3) }, nextUp = { title = "Новое дело на рассвете", icon = "" } })
assert(selected.SelectedObject and selected.SelectedObject.Name == "Close", "выделение геймпада не теряется")
press("ButtonB")
assert(not gui.Enabled)
selected.SelectedObject = nil
press("DPadLeft")
assert(gui.Enabled)
state({ quests = {}, nextUp = { title = "Новое дело на рассвете", icon = "" } })
assert(texts():find("Все дела сделаны", 1, true))
press("J")
assert(not gui.Enabled)

-- ── Макет и код держат одни размеры и цвета ──
local html = fs.readFile("docs/quests/quests.html")
local lua = fs.readFile("src/ReplicatedStorage/QuestPresentation.lua")
for _, name in ipairs({ "OPEN", "PILL" }) do
	local a = lua:match("local " .. name .. " = (%b{})"):gsub("WIDTH", "248")
	local b = html:match("const " .. name .. "=(%b{})")
	local x, y = {}, {}
	for n in a:gmatch("%d+") do table.insert(x, n) end
	for n in b:gmatch("%d+") do table.insert(y, n) end
	assert(table.concat(x, " ") == table.concat(y, " "), name)
end
for name, hex in lua:gmatch('(%w+) = rgb%("(%x+)"%)') do
	assert(html:find(name .. ":'#" .. hex .. "'", 1, true), "цвет " .. name)
end
print("OK quest_ui")
