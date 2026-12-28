-- Кнопки оружия на телефоне и белые значки: свойства ставим настоящим объектам
-- @lune/roblox, касания подаём сами. Вид проверяется только в игре.
local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local function signal()
	local s = { list = {} }
	function s:Connect(fn)
		table.insert(self.list, fn)
		return { Disconnect = function() table.remove(self.list, table.find(self.list, fn)) end }
	end
	function s:Fire(...) for _, fn in table.clone(self.list) do fn(...) end end
	return s
end
local made = {}
local function new(class, parent)
	local real, sig = R.Instance.new(class), {}
	local n = setmetatable({}, {
		__index = function(_, k)
			if k == "InputBegan" or k == "InputEnded" or k == "Activated" then sig[k] = sig[k] or signal() return sig[k] end
			if k == "GetPropertyChangedSignal" then return function() return signal() end end
			if k == "Destroy" then return function() real:Destroy() end end
			local v = real[k]
			if type(v) == "function" then return function(_, ...) return v(real, ...) end end
			return if typeof(v) == "Instance" and made[v] then made[v] else v
		end,
		__newindex = function(_, k, v) real[k] = if type(v) == "table" and v.real then v.real else v end,
	})
	local proxy = setmetatable({ real = real }, { __index = n, __newindex = n })
	if parent then proxy.Parent = parent end
	made[real] = proxy
	table.insert(made, proxy)
	return proxy
end
local env = table.clone(R)
env.Instance = { new = new }
local beat = signal()
env.game = { GetService = function(_, k)
	return k == "RunService" and { Heartbeat = beat } or { Create = function() return { Play = function() end } end }
end }
local function load(path)
	return luau.load(fs.readFile("src/" .. path .. ".lua"), { environment = env, injectGlobals = true })()
end
local glyph = load("ReplicatedStorage/HudGlyph")
for name in glyph.shapes do
	glyph.draw(new("Frame"), name, 24)
	glyph.disc(new("Frame"), name, 44)
end
for _, spec in glyph.menu do assert(glyph.shapes[spec[1]]) end

-- «Загляни сюда»: сигнал до рисования не теряется, знак желтеет, прыгает и гаснет.
do
	local root = new("ImageButton")
	root.Size, root.Image, root.ImageTransparency = R.UDim2.fromOffset(44, 44), "", 0
	glyph.setAlert("QuestEntryGui", true)
	glyph.dress("QuestEntryGui", root, true)
	local badge, mark = root:FindFirstChild("Alert"), root:FindFirstChild("Mark")
	assert(badge.Visible and glyph.alerting("QuestEntryGui"))
	assert(mark:FindFirstChild("P2").BackgroundColor3 == glyph.ALERT, "значок не пожелтел")
	assert(#beat.list == 1)
	local moved = 0
	for i = 0, 47 do
		local turn, size = glyph.wave(i / 20)
		assert(math.abs(turn) <= 14 and size >= 1 and size <= 1.21)
		if turn ~= 0 then moved += 1 end
	end
	assert(moved > 5 and moved < 16, "прыжок не короткий")
	beat:Fire()
	glyph.setAlert("QuestEntryGui", false)
	assert(not badge.Visible and mark.Rotation == 0 and mark:FindFirstChild("P2").BackgroundColor3 == glyph.LINE)
	beat:Fire()
	assert(#beat.list == 0, "пустой цикл не остановлен")
end

local phone, slots, ended = true, {}, signal()
local gui = new("Folder")
local mods = {
	HudScale = { isPhone = function() return phone end, actionSlot = function(o, opts) slots[o.Name] = opts end },
	HudTopLayout = load("ReplicatedStorage/HudTopLayout"), HudGlyph = glyph,
}
local services = {
	ReplicatedStorage = { WaitForChild = function(_, k) return k end },
	Players = { LocalPlayer = { WaitForChild = function() return gui end } },
	UserInputService = { InputEnded = ended },
}
env.game = { GetService = function(_, k) return services[k] end }
env.require = function(k) return assert(mods[k], k) end
local Pad = load("StarterPlayerScripts/ArmPad")
local log = {}
local on = {
	press = function() table.insert(log, "press") end, release = function() table.insert(log, "release") end,
	aim = function(v) table.insert(log, "aim " .. tostring(v)) end, reload = function() table.insert(log, "reload") end,
}
phone = false
assert(Pad.new(on) == nil, "на компьютере кнопок нет")
phone = true
local pad = Pad.new(on)
local by = {}
for _, p in ipairs(made) do if p.real.ClassName == "TextButton" then by[p.real.Name] = p end end
local T = R.Enum.UserInputType.Touch
local one, two = { UserInputType = T }, { UserInputType = T }
by.fire.InputBegan:Fire(one)
by.fire.InputBegan:Fire(two)   -- второй палец не стреляет заново
ended:Fire(two)                -- и не прекращает огонь первого
assert(table.concat(log, ",") == "press", table.concat(log, ","))
ended:Fire(one)                -- отпустили уже вне кнопки
by.aim.Activated:Fire()
by.aim.Activated:Fire()
by.reload.Activated:Fire()
assert(table.concat(log, ",") == "press,release,aim true,aim false,reload", table.concat(log, ","))
by.aim.Activated:Fire()
pad:reset()
assert(not pad.aiming)
local pos, side = slots.aim.rect(R.Vector2.new(664, 154), 77)
assert(side >= 44 and pos.X + side / 2 < 664 - 77 / 2)
pad:destroy()
assert(#ended.list == 0)
print("OK кнопки оружия и белые значки")
