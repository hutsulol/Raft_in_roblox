-- Lune: повторные подписки, уборка полосы и отбор объектов без запуска Studio.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local watch = require("../src/StarterPlayerScripts/InventoryWatch")

local function signal()
	local listeners = {}
	return {
		Connect = function(_, fn)
			local conn = {}
			listeners[conn] = fn
			function conn:Disconnect() listeners[self] = nil end
			return conn
		end,
		fire = function()
			for _, fn in pairs(table.clone(listeners)) do fn() end
		end,
		empty = function() return next(listeners) == nil end,
	}
end

local changes = 0
local bind = watch(function() changes += 1 end)
local old = { ChildAdded = signal(), ChildRemoved = signal() }
for _ = 1, 20 do
	bind(old)
	bind(old)
	old.ChildAdded.fire()
	old.ChildRemoved.fire()
	local new = { ChildAdded = signal(), ChildRemoved = signal() }
	bind(new)
	assert(old.ChildAdded.empty() and old.ChildRemoved.empty())
	old = new
end
assert(changes == 40)

local function fragment(file, first, after, tail, env)
	local source = fs.readFile("src/StarterPlayerScripts/" .. file .. ".client.lua"):gsub("\r\n", "\n")
	local a = assert(source:find(first, 1, true))
	local b = assert(source:find(after, a, true))
	return luau.load(source:sub(a, b - 1) .. tail, { environment = env })()
end

-- Удаление мира до ответа, удаление интерфейса при респавне и финальная надпись.
local bars = {}
local function widget()
	local obj = { Destroying = signal() }
	function obj:Destroy()
		assert(not self.destroyed)
		self.destroyed = true
		self.Destroying.fire()
	end
	return obj
end
local fake = { new = widget, fromRGB = widget, fromOffset = widget }
local attach = fragment("ResourcePull.client", "local function getOrCreateProgressUI",
	"local barShakeK", "return getOrCreateProgressUI", {
		progressBillboards = bars, playerGui = {}, getAdornee = function(r) return r end,
		Instance = fake, UDim = fake, UDim2 = fake, Color3 = fake, Vector3 = fake,
	})
local res = widget()
local bar = attach(res)
assert(attach(res) == bar)
bar:Destroy()
assert(not bars[res] and res.Destroying.empty())
bar = attach(res)
res:Destroy()
assert(bar.destroyed and not bars[res])
res = widget()
bar = attach(res)
bars[res] = nil -- defeatProgress передаёт надпись Debris
res:Destroy()
assert(not bar.destroyed)
bar:Destroy()

-- Когда мангалов нет, массив потомков не нужен. Среди тёзок важен исходный порядок.
local world, scans = {}, 0
local function item(class, name)
	return { Name = name, IsA = function(_, k) return k == class end }
end
local grill, barrel = "Raft_grill", "Raft_grill_barrel"
local find = fragment("Quests/StartIsleGrillHint", "local function findGrill()",
	"local function toolNamed", "return findGrill", {
		GRILL = grill, GRILL_NAMES = { [grill] = true, [barrel] = true },
		Workspace = {
			FindFirstChild = function(_, name, recursive)
				assert(recursive)
				for _, obj in world do if obj.Name == name then return obj end end
			end,
			GetDescendants = function() scans += 1 return world end,
		},
	})
assert(not find() and scans == 0)
world[1] = item("Tool", grill)
assert(not find())
world[2], world[3] = item("Model", barrel), item("Model", grill)
assert(find() == world[2])
world[2].Name = "Other"
assert(find() == world[3])
world[3].Name = barrel
table.remove(world, 1)
assert(find() == world[2])

-- У модели без Tool не запрашиваем детей. Два подходящих инструмента видны оба.
local empty, armed = item("Model"), item("Model")
local tools = { item("Tool"), item("Part"), item("Tool") }
function empty:FindFirstChildWhichIsA() return nil end
function armed:FindFirstChildWhichIsA(k) assert(k == "Tool") return tools[1] end
function armed:GetChildren() return tools end
local each = fragment("FlamethrowerClient", "local function eachFlamethrower",
	"\nend\n", "\nend\nreturn eachFlamethrower", {
		Workspace = { GetChildren = function() return { empty, armed } end },
		variantOf = function(t) return t:IsA("Tool") end,
	})
local seen = {}
each(function(t) table.insert(seen, t) end)
assert(#seen == 2 and seen[1] == tools[1] and seen[2] == tools[3])

local jets, tool = {}, {}
local jet = { parts = { widget(), widget() }, nozzle = widget(), light = widget(), sound = widget() }
local destroying = signal()
jet.destroying = destroying:Connect(function() error("Осталась старая подписка") end)
jets[tool] = jet
local clear = fragment("FlamethrowerClient", "local function clearJet", "\nend\n",
	"\nend\nreturn clearJet", { jets = jets })
clear(tool)
clear(tool)
assert(not jets[tool] and destroying.empty())
assert(jet.parts[1].destroyed and jet.parts[2].destroyed)
assert(jet.nozzle.destroyed and jet.sound.destroyed and jet.light.destroyed)

-- Многократное взятие одного весла не умножает обработчики клика.
local strokes = 0
local equip, release = fragment("PaddleController", "local activated", "local function onCharacter",
	"return setupTool, releasePaddle", { onActivated = function() strokes += 1 end })
local paddle = { Name = "Paddle", Activated = signal() }
for _ = 1, 20 do equip(paddle) end
paddle.Activated.fire()
release()
assert(strokes == 1 and paddle.Activated.empty())

-- Проверяем оба выхода из attach, в том числе уничтожение без Unequipped.
local render = signal()
local attachGun = fragment("WeaponFeel", "local function attach(tool)", "local function hookChar",
	"return attach", { RunService = { RenderStepped = render }, RECOIL = {} })
local gun = item("Tool", "Test")
gun.Handle = {}
gun.Configs = { Ammo = { Value = 10, Changed = signal() } }
gun.Unequipped, gun.Destroying = signal(), signal()
function gun:FindFirstChild(name) return self[name] end
gun.Configs.FindFirstChild = gun.FindFirstChild
for _, event in { gun.Unequipped, gun.Destroying } do
	attachGun(gun)
	assert(not render.empty())
	event.fire()
	assert(render.empty() and gun.Configs.Ammo.Changed.empty())
	assert(gun.Unequipped.empty() and gun.Destroying.empty())
end
print("Performance audit OK")
