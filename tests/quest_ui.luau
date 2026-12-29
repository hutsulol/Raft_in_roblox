--[[ Трекер и журнал заданий без Roblox. Каждое свойство ставим ещё и настоящему
     объекту из @lune/roblox: опечатка в имени или неверный тип роняет тест.
     Это НЕ проверка вида: положение, шрифты и 3D видны только в игре. ]]
local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local Mock = require("./save_mock")
local CATALOG = fs.readFile("src/ServerScriptService/Quests/QuestCatalog.server.lua")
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
modules.QuestGraph = luau.load(fs.readFile("src/ReplicatedStorage/QuestGraph.lua"), { environment = env })()
modules.HudScale = {}
modules.QuestPresentation = luau.load(fs.readFile("src/ReplicatedStorage/QuestPresentation.lua"), { environment = env })()

local function quest(id, progress, goal, extra)
	local q = { id = id, title = "Дело " .. id, icon = "rbxassetid://1", objectives = { { label = "Цель " .. id, progress = progress, goal = goal } },
		reward = { why = "на молоток", parts = { { name = "Log", label = "Бревно", count = 4, icon = "rbxassetid://2" },
			{ name = "Coins", label = "Монеты", count = 140, icon = "rbxassetid://3" } } } }
	q.reward.finds = require("../src/ServerScriptService/Quests/QuestRewards").findTable(10, true)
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
local Graph = modules.QuestGraph
local function click(name)
	local b = assert(gui:FindFirstChild(name, true), name)
	for _, fn in ipairs(b.Activated) do fn() end
end
local names = {}
for id in pairs(Graph.byId) do names[id] = { title = "Узел " .. id, body = "Описание " .. id, icon = "rbxassetid://9" } end
for _, fn in ipairs(remote) do fn("book", names) end
local snap = { done = { "onboarding_logs" }, quests = { quest("early_first_building", 1, 3, { tracked = true }), quest("onboarding_raft", 0, 1),
	quest("order_deck", 0, 3), quest("onboarding_logs", 1, 1, { completed = true }) },
	goal = { model = "Raft_fishing_spot", why = "на улучшение рыбацкого места", level = 1, have = 230, need = 400 } }
for _, size in ipairs({ { 844, 390, true }, { 667, 375, true }, { 1280, 720 }, { 1920, 1080 } }) do
	camera.ViewportSize = R.Vector2.new(size[1], size[2])
	state(snap)
	press("J")
	assert(gui.Enabled and sent[#sent][1] == "getState")
	local shown = texts()
	for _, word in ipairs({ "Глава 1", "Дело early_first_building", "Цель early_first_building", "1/3", "Незнакомец", "на молоток", "Узел onboarding_beet", "житель", "Награда точно", "И одна находка", "60%", "20 монет", "Ещё дела" }) do
		assert(shown:find(word, 1, true), size[1] .. " " .. word)
	end
	if not size[3] then assert(shown:find("230/400", 1, true) and shown:find("1 из 10", 1, true)) end
	-- окно на экране, узлы внутри карты и не налезают друг на друга
	local window, map = gui:FindFirstChild("Window"), gui:FindFirstChild("Map", true)
	local k = window:FindFirstChildOfClass("UIScale").Scale
	assert(window.Size.X.Offset * k <= size[1] and window.Size.Y.Offset * k <= size[2], "окно не влезло " .. size[1])
	for number, chapter in ipairs(Graph.CHAPTERS) do
		click("Chapter" .. number)
		map = gui:FindFirstChild("Map", true)
		local rects = {}
		for _, node in ipairs(chapter.nodes) do
			local b = assert(map:FindFirstChild(node.id))
			local x, y, s = b.Position.X.Offset, b.Position.Y.Offset, b.Size.X.Offset
			assert(x - s / 2 >= 8 and x + s / 2 <= map.Size.X.Offset - 4 and y - s / 2 >= 42 and y + s / 2 + 26 <= map.Size.Y.Offset, size[1] .. " край " .. node.id)
			assert(s * k >= 36, "мелкий узел")
			for id, r in pairs(rects) do
				assert(math.abs(r[1] - x) >= (r[3] + s) / 2 + 8 or math.abs(r[2] - y) >= (r[3] + s) / 2 + 14, size[1] .. " налезли " .. id .. " " .. node.id)
			end
			rects[node.id] = { x, y, s }
		end
		-- настоящие названия: подпись не заходит на соседний узел, его значок и соседнюю подпись
		local low = size[3]
		local font, wide = low and 11 or 13, low and 116 or 138
		local caps = {}
		for id, r in pairs(rects) do
			local at = assert(CATALOG:find('"' .. id .. '"', 1, true) , id)
			local title = assert(CATALOG:match('title%s*=%s*"([^"]+)"', at), id)
			local long = utf8.len(title) * font * 0.64
			local lines = long > wide and 2 or 1
			caps[id] = { math.min(long, wide) / 2, r[2] + r[3] / 2 + 5, r[2] + r[3] / 2 + 5 + lines * font * 1.1 + (id == "onboarding_logs" and 0 or low and 15 or 18) } -- у первого узла строка «что получишь» узкая
		end
		for id, c in pairs(caps) do
			for other, r in pairs(rects) do
				local x = math.abs(rects[id][1] - r[1])
				assert(id == other or x >= c[1] + r[3] / 2 or c[2] > r[2] + r[3] / 2 or c[3] <= r[2] - r[3] / 2 + 2, size[1] .. " подпись " .. id .. " на узле " .. other)
				local o = caps[other]
				assert(id == other or x >= c[1] + o[1] or c[2] >= o[3] or o[2] >= c[3], size[1] .. " подписи " .. id .. " " .. other)
			end
		end
	end
	-- чужая глава: закрытый узел объясняет, когда откроется
	click("plan_harpoon")
	assert(texts():find("Откроется с третьего дня", 1, true) and not gui:FindFirstChild("Track", true))
	click("Chapter1")
	click("onboarding_raft")
	click("Track")
	assert(sent[#sent][1] == "track" and sent[#sent][2] == "onboarding_raft")
	click("order_deck")
	assert(gui:FindFirstChild("Track", true) and texts():find(Graph.DEFAULT_SAY, 1, true))
	click("onboarding_logs")
	assert(texts():find("Сделано", 1, true))
	press("J")
	assert(not gui.Enabled)
end
-- «Показать путь»
local shownWay
env._G.QuestHintAvailable = function(id) return id == "early_first_building" end
env._G.QuestHintShow = function(id) shownWay = id end
press("DPadLeft")
assert(gui.Enabled)
click("Way")
assert(shownWay == "early_first_building" and not gui.Enabled)
press("J")
selected.SelectedObject = gui:FindFirstChild("onboarding_raft", true)
state(snap)
assert(selected.SelectedObject.Name == "onboarding_raft" and selected.SelectedObject:IsDescendantOf(gui), "выделение геймпада не теряется")
press("ButtonB")
assert(not gui.Enabled)
selected.SelectedObject = nil
state({ quests = {}, done = {} })
press("J")
press("J")

-- ── Сеть и каталог: каждый узел существует, связи без кругов, реплики короткие ──
local catalog = fs.readFile("src/ServerScriptService/Quests/QuestCatalog.server.lua")
for id, node in pairs(Graph.byId) do
	assert(catalog:find('"' .. id .. '"', 1, true), "нет в каталоге " .. id)
	assert(node.say and #string.split(node.say, " ") <= 14, "длинная реплика " .. id)
	assert(not node.art or Graph.ART[node.art] ~= nil, "нет картинки " .. id)
	local seen, queue = {}, { id }
	while #queue > 0 do
		local at = table.remove(queue)
		for _, from in ipairs(Graph.byId[at].from or {}) do
			assert(from ~= id and Graph.byId[from], "круг " .. id)
			assert(Graph.byId[from].chapter == node.chapter)
			if not seen[from] then seen[from] = true table.insert(queue, from) end
		end
	end
end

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
