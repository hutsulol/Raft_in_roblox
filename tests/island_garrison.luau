-- Реальный опрос гарнизона без Players, в том числе при выходе последнего игрока.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local globals, now, loop = {}, 0
local warnings = {}
local env = {
	Enum = { HumanoidStateType = { Dead = "dead", Swimming = "swim", Freefall = "fall" }, Material = { Water = "water" } },
	task = { spawn = function(f) loop = coroutine.create(f) end, wait = coroutine.yield },
	os = {clock = function() return now end}, _G = globals, warn = function(message) table.insert(warnings, message) end,
}
local G = luau.load(fs.readFile("src/ServerScriptService/IslandGarrison.lua"), {environment = env})()
local function signal()
	return { Connect = function(self, f) self.emit = f end }
end
local function pirate()
	local hum = { Health = 100, HealthChanged = signal(), RootPart = {}, state = "run" }
	function hum:GetState() return self.state end
	local npc = { changed = signal(), alert = false }
	function npc:GetAttributeChangedSignal(k) assert(k == "Detected") return self.changed end
	function npc:GetAttribute(k) return k == "Detected" and self.alert end
	function npc:IsA(k) return k == "Model" end
	function npc:FindFirstChildWhichIsA(k, deep) assert(k == "Humanoid" and deep) return hum end
	function npc:FindFirstChild() return nil end
	G.arm(npc)
	return npc, hum
end
local a, h = pirate()
h.Health = 99
-- Полоска HP успела переключиться при ранении.
a.alert = true
a.changed.emit()
h.HealthChanged.emit(99)
assert(h.Health == 0)
local b, j = pirate()
b.alert = true
b.changed.emit()
j.Health = 98
j.HealthChanged.emit(98)
assert(j.Health == 98)
local enemies = {list = {a, b}}
function enemies:GetChildren() return self.list end
local since = {}
assert(not G.empty(enemies, since, 1))
j.state = "swim"
assert(not G.empty(enemies, since, 2))
j.state = "run"
assert(not G.empty(enemies, since, 5))
j.state = "swim"
assert(not G.empty(enemies, since, 6))
assert(not G.empty(enemies, since, 10))
assert(G.empty(enemies, since, 11) and j.Health == 0)
j.Health, j.state = 1, "dead"
assert(G.empty(enemies, since, 12))
local c, k = pirate()
k.RootPart = nil
enemies.list = {c}
assert(not G.empty(enemies, since, 13) and G.empty(enemies, since, 19))
assert(k.Health == 0)
local island = {Parent = {}, freed = false}
local bar = {Name = "Part", Parent = {Name = "Cage_small", Parent = island}, CanCollide = true, Transparency = 0}
function bar:IsA(name) return name == "BasePart" end
function island:GetDescendants() return {bar} end
function island:GetAttribute(key) return key == "PrisonersFreed" and self.freed end
function island:FindFirstChild(name) assert(name == "Enemies") return enemies end
local live, last = pirate()
enemies.list = {live}
G.watch(island, "Enemies", true)
local function tick()
	now += 1
	local ok, err = coroutine.resume(loop)
	assert(ok, err)
end
tick()
tick()
assert(not island.freed)
last.Health = 0
tick() -- функция ещё не загружена
local tries = 0
globals.FreePrisoners = function(i)
	tries += 1
	if tries == 1 then error("временная ошибка открытия") end
	assert(G.open(i) == 1)
	i.freed = true
end
tick()
tick()
assert(#warnings == 1 and warnings[1]:find("временная ошибка открытия"))
assert(tries == 2 and island.freed and not bar.CanCollide and coroutine.status(loop) == "dead")
print("стелс, ранение в бою, море, возврат на сушу, потеря корня, смерть, клетка без игроков и повтор открытия: OK")
