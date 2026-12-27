-- ./bin/lune.exe run tests/crafted_tool_hint.luau
local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local Hint = require("../src/ReplicatedStorage/CraftedToolHint")
local function part(class, name, parent)
	local obj = R.Instance.new(class)
	obj.Name, obj.Parent = name, parent
	return obj
end

-- Настоящий путь выдачи с подменой сервисов и переполнения.
local player = part("Folder", "Player")
local bag = part("Backpack", "Backpack", player)
local nextId, destination = 0, bag
local globals = { GiveToolOrDrop = function(_, tool)
	tool.Parent = destination
	return destination == bag
end }
local services = {
	HttpService = { GenerateGUID = function() nextId += 1 return tostring(nextId) end },
	Debris = { AddItem = function(_, marker, ttl) assert(marker.Name == "CraftHintId" and ttl > 5) end },
}
local give = luau.load(fs.readFile("src/ServerScriptService/GiveCraftedTool.lua"), { environment = {
	game = { GetService = function(_, name) return services[name] end }, Instance = R.Instance, _G = globals,
} })()
local old = part("Tool", "Hammer")
local new = part("Tool", "Hammer")
local oldId, id = give(player, old), give(player, new)
assert(oldId and id and oldId ~= id)
destination = part("Folder", "AttachedTools")
assert(give(player, part("Tool", "Hammer")) == nil)
globals.GiveToolOrDrop = nil
assert(give(player, part("Tool", "Stone_Axe")))

local slots = { [1] = { type = "tool", toolInst = old }, [4] = { type = "resource", name = "Hammer" } }
assert(not Hint.findSlot(slots, 13, bag, id)) -- success раньше слота
slots[9] = { type = "tool", toolInst = new }
assert(Hint.findSlot(slots, 13, bag, id) == 9)
assert(not Hint.findSlot(slots, 8, bag, id))
assert(Hint.findSlot(slots, 13, bag, oldId) == 1)
slots[8], slots[9] = slots[9], nil
assert(Hint.findSlot(slots, 13, bag, id) == 8)
new.Parent = destination
assert(not Hint.findSlot(slots, 13, bag, id))

local hints = Hint.new()
assert(not hints:start("Rope", nil))
local first = hints:start("Hammer", oldId)
local second = hints:start("Hammer", id)
assert(first and second and hints.current == second and first ~= second)
hints:equip("Stone_Axe")
assert(hints.current == second and not hints:start("Stone_Axe", "axe"))
hints:equip("Hammer")
assert(not hints.current and not hints:start("Hammer", "again"))
hints:equip("Cup (Fresh Water)")
assert(not hints:start("Cup", "cup"))
assert(hints:start("FishingRod", "rod"))
assert(Hint.new():start("Hammer", "other"))

local function has(slot, device, word)
	return Hint.text(slot, slots, 8, device):find(word, 1, true) ~= nil
end
assert(has(8, "pc", "клавишу 8") and has(9, "pc", "рюкзаке (E)") and has(9, "pc", "мышью"))
assert(has(1, "touch", "Коснись") and has(9, "touch", "пальцем") and not has(9, "touch", "(E)"))
assert(has(8, "pad", "L1") and has(8, "pad", "R1"))
assert(has(9, "pad", "(X)") and has(9, "pad", "нажми A") and has(9, "pad", "быстрый слот 2"))
for i = 1, 8 do slots[i] = slots[i] or { type = "resource" } end
local index, swap = Hint.padTarget(slots, 8)
assert(index == 8 and swap and has(9, "pad", "обмен с быстрым слотом 8"))

-- A меняет предметы местами и синхронизирует раскладку. Тап и клик
-- не должны дублировать штатное перетаскивание.
do
	local source = fs.readFile("src/StarterPlayerScripts/InventoryUI.client.lua")
	local firstLine = assert(source:find("slot.Activated:Connect(function(input)", 1, true))
	local after = assert(source:find("slot.MouseEnter:Connect", firstLine, true))
	local activate, syncs = nil, 0
	local function noop() end
	local pad = R.Enum.UserInputType.Gamepad1
	luau.load(source:sub(firstLine, after-1), { environment = {
		slot = { Activated = { Connect = function(_, fn) activate = fn end } },
		GamepadInput = { isGamepadType = function(t) return t == pad end }, Enum = R.Enum,
		isOpen = true, isSlotLocked = noop, isHoverBlockingOverlayOpen = noop, dragState = {},
		CraftedToolHint = Hint, globalIdx = 9, slotData = slots, HOTBAR_SLOTS = 8,
		unequipShadowedTool = noop, renderAllSlots = noop, syncSlotLayoutToServer = function() syncs += 1 end,
	} })()
	new.Parent = bag
	local tool, resource = slots[8], { type = "resource" }
	slots[9], slots[8] = tool, resource
	activate({ UserInputType = R.Enum.UserInputType.Touch })
	activate({ UserInputType = R.Enum.UserInputType.MouseButton1 })
	assert(syncs == 0 and slots[9] == tool)
	activate({ UserInputType = pad, KeyCode = R.Enum.KeyCode.ButtonA })
	assert(syncs == 1 and slots[8] == tool and slots[9] == resource)
	slots[2], slots[9] = nil, tool
	slots[8] = resource
	activate({ UserInputType = pad, KeyCode = R.Enum.KeyCode.ButtonA })
	assert(syncs == 2 and slots[2] == tool and not slots[9] and slots[8] == resource)
end

-- Баннер на узком экране, ещё одна подсказка ниже и обычное уведомление.
local src = fs.readFile("src/StarterPlayerScripts/NotificationCenter.client.lua")
local start = assert(src:find("local function hintOffset()", 1, true))
local stop = assert(src:find("local activeHint", start, true))
local vec = R.Vector2.new
local screen = { Enabled = true, AbsolutePosition = vec(0, 0), AbsoluteSize = vec(640, 360) }
local busy = false
local stack = { AbsolutePosition = vec(352, 70), AbsoluteSize = vec(272, 270),
	FindFirstChild = function() return busy end }
local banner = { Visible = true, AbsolutePosition = vec(200, 80), AbsoluteSize = vec(200, 36),
	IsA = function() return true end }
local gui = { Name = "RaftHintGui", Enabled = true, IsA = function() return true end,
	FindFirstChild = function() end, GetChildren = function() return { banner } end }
local offset = luau.load(src:sub(start, stop-1) .. "return hintOffset", { environment = {
	screenGui = screen, container = stack, CARD_WIDTH = 340, CARD_HEIGHT = 70,
	playerGui = { GetChildren = function() return { gui } end },
	QuestHudPlacement = { hintRects = function() return { { x = 20, y = 110, w = 100, h = 30 } } end },
} })()
assert(offset() * 0.8 == 150)
gui.Enabled = false
assert(offset() == 0)
busy = true
assert(offset() == nil)
busy, gui.Enabled = false, true
screen.AbsoluteSize = vec(640, 260)
assert(offset() == nil)
print("Crafted tool hint OK")
