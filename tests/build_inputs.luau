local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, CF, Enum = R.Vector3, R.CFrame, R.Enum
local function section(name, first, last)
	local src = fs.readFile("src/StarterPlayerScripts/" .. name .. ".client.lua")
	local i = assert(src:find(first, 1, true))
	return src:sub(i, assert(src:find(last, i, true)) - 1)
end
local globals = {}
local env = { _G = globals, Enum = Enum, Vector3 = V, CFrame = CF }
local function run(code) return luau.load(code, { environment = env })() end

-- Видимый зелёный призрак ещё не гарантирует попадания в момент нажатия.
local hit, sent, valid = nil, 0, true
local world = { Raycast = function() return hit end }
local kind = { sink = 3.9, event = { FireServer = function(_, x, z, rot)
	assert(x == 12 and z == 30 and rot == 2)
	sent += 1
end } }
env.Workspace, env.player, env.rayParams, env.REACH = world, {}, {}, 90
env.mouse = { UnitRay = { Origin = V.zero, Direction = V.zAxis } }
env.Defs = run(fs.readFile("src/ReplicatedStorage/OilRigDefs.lua"))
env.ghost, env.ghostKind, env.bottomDrop, env.rot = { PivotTo = function() end }, "oilrig", 9, 2
env.chosen = function() return "oilrig", kind end
env.spotLooksOK, env.tint = function() return valid end, function() end
local update = run(section("OilRigPlace", "local function updateGhost", "RunService.RenderStepped:Connect")
	.. section("OilRigPlace", "_G.PlaceIslandBuilding = function()", "UserInputService.InputBegan:Connect")
	.. "return updateGhost")
local land = { Position = V.new(12, 8, 30), Instance = { Name = "Island_terrain_r0c1" } }
hit = land
update(kind)
hit = nil
assert(globals.PlaceIslandBuilding() and sent == 0)
hit = land
assert(globals.PlaceIslandBuilding() and sent == 0)
update(kind)
valid = false
assert(globals.PlaceIslandBuilding() and sent == 0)
valid = true
update(kind)
assert(globals.PlaceIslandBuilding() and sent == 1)

local input, reads, result = nil, 0, nil
env.game = { GetService = function() return { BindActionAtPriority = function(_, _, fn, _, priority)
	assert(priority > 3200)
	input = fn
end } end }
env.gui, env.column, env.plate = { Enabled = true }, { Visible = true }, {}
env.claimPill, env.choices, env.choice = { btn = {}, Claim = function() result = "claim" end }, {}, 1
env.readLine = function() reads += 1 end
local setClaim = run(section("DialogueUI", "_G.DialoguePadFocus = function()", "-- ── запуск")
	.. "return function(opt) claimPending = opt end")
local function press(code, p)
	local state = p and Enum.UserInputState.Change or Enum.UserInputState.Begin
	return input(nil, state, { KeyCode = Enum.KeyCode[code], Position = p })
end
local sink = Enum.ContextActionResult.Sink
assert(globals.DialoguePadFocus() == env.plate and press("ButtonA") == sink and reads == 1)
-- Реплика без выбора не останавливает ходьбу.
assert(press("Thumbstick1", V.xAxis) == Enum.ContextActionResult.Pass)
for i = 1, 3 do
	env.choices[i] = { button = {}, choose = function() result = i end }
end
assert(press("DPadLeft") == sink and globals.DialoguePadFocus() == env.choices[3].button)
assert(press("DPadDown") == sink and globals.DialoguePadFocus() == env.choices[1].button)
assert(press("Thumbstick1", V.xAxis) == sink and press("Thumbstick1", V.xAxis) == sink)
assert(press("ButtonA") == sink and result == 2)
press("Thumbstick1", V.zero)
press("Thumbstick1", V.yAxis)
assert(press("ButtonA") == sink and result == 1)
table.clear(env.choices)
setClaim({ claim = "resident" })
assert(globals.DialoguePadFocus() == env.claimPill.btn and press("ButtonA") == sink and result == "claim")
env.column.Visible = false
assert(not globals.DialoguePadFocus() and press("ButtonA") == Enum.ContextActionResult.Pass)
print("OK build_inputs")
