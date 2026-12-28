-- Lune. Граница до коррекции ближней плоскости и реальный проход Breakers.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local dir = "src/StarterPlayerScripts/"
local cfg = luau.load(fs.readFile(dir.."UnderwaterConfig.lua"), { environment = { Color3 = r.Color3 } })()
local logic = require("../src/StarterPlayerScripts/UnderwaterLogic")
assert(cfg.UNDERWATER_ENABLED)
cfg.UNDERWATER_ENABLED = false -- дальше проверяем и выключенный путь
local s = {}
logic.reset(s)
local wet = false
for _, depth in { -2, -.01, .02, -.04, .06 } do
    wet = logic.side(wet, depth, cfg)
    assert(not wet and logic.step(s, cfg, .02, wet, true) == 0 and s.pulse == 0)
end
wet = logic.side(wet, cfg.hysteresis*2, cfg)
local first = logic.step(s, cfg, cfg.peak, wet, true)
assert(wet and first > 0 and first < 1 and s.pulse == 1)
for i = 1, 60 do
    wet = logic.side(wet, (-1)^i*cfg.hysteresis, cfg)
    assert(wet and logic.step(s, cfg, 1/60, wet, true) >= first)
end
assert(s.blend == 1 and s.pulse == 0)
wet = logic.side(wet, -1, cfg)
assert(not wet and logic.step(s, cfg, cfg.exit/2, wet, true) == .5 and s.pulse > 0)
assert(logic.step(s, cfg, cfg.wash, wet, true) == 0 and s.pulse == 0)
logic.step(s, cfg, .1, true, true)
assert(logic.step(s, cfg, .01, true, false) == 0 and not s.wet and s.pulse == 0)
local tint, fog, light = logic.palette(cfg, 0, 1, 0, 0)
local deep, far, dim = logic.palette(cfg, cfg.deep, 1, 0, 0)
local _, night, dark = logic.palette(cfg, cfg.deep, 0, 1, 0)
local green, toxic, storm = logic.palette(cfg, 0, 1, 1, 1)
assert(tint.G > deep.G and fog.G > far.G and far.B > far.G and night.B < far.B)
assert(light > dim and dim > dark and dark == 0 and storm < light)
assert(green.G > green.B and toxic.G > toxic.B)
assert(logic.restore(fog, fog, night) == night and logic.restore(toxic, fog, night) == toxic)
assert(logic.budget(cfg, true, 0, false) == cfg.phone)
assert(logic.budget(cfg, false, 1, false) == cfg.reduced)
assert(logic.budget(cfg, false, 10, true) == cfg.reduced)

local function signal()
    local event = {}
    function event:Connect(fn)
        self.fn = fn
        return { Disconnect = function() self.fn = nil end }
    end
    return event
end
local hum = { Health = 100, Died = signal() }
local player = { Character = { FindFirstChildOfClass = function() return hum end },
    CharacterAdded = signal(), CharacterRemoving = signal(), OnTeleport = signal() }
local camera = { CFrame = r.CFrame.identity, Focus = r.CFrame.identity }
local toggle, changed = signal(), signal()
local world = { CurrentCamera = camera, GetPropertyChangedSignal = function() return changed end,
    GetAttributeChangedSignal = function() return toggle end, GetServerTimeNow = function() return 0 end,
    GetAttribute = function(self) return self.flag end }
local lighting = { ClockTime = 12, GetSunDirection = function() return r.Vector3.new(0, .8, .6) end }
local services = { Lighting = lighting, Players = { LocalPlayer = player }, UserInputService = {},
    GuiService = {}, UserGameSettings = { SavedQualityLevel = { Value = 10 } } }
local api = { GetService = function(_, name) return services[name] end }
local modules = { UnderwaterConfig = cfg, UnderwaterLogic = logic, PoisonWaterTint = { strength = function() return 0 end } }
local folder = { WaitForChild = function(_, name) return modules[name] end }
services.ReplicatedStorage = folder
local script = { Parent = folder, Destroying = signal() }
local objects = {}
local function new(kind, parent)
    local obj = { ClassName = kind, Parent = parent, Destroy = function(self) self.Parent = nil end }
    table.insert(objects, obj)
    return obj
end
local function count(kind)
    local n = 0
    for _, o in objects do
        if o.ClassName == kind and o.Parent and (o.Parent == lighting or o.Parent.Parent) then n += 1 end
    end
    return n
end
local env = {
    game = api, UserSettings = function() return api end, workspace = world, script = script,
    require = function(m) return assert(m) end, Instance = { new = new },
    Enum = r.Enum, CFrame = r.CFrame, Vector3 = r.Vector3, Color3 = r.Color3, ColorSequence = r.ColorSequence,
    NumberSequence = r.NumberSequence, lighting = lighting, diveConfig = cfg, diveLogic = logic,
    Run = { IsStudio = function() return true end, UnbindFromRenderStep = function() end },
    blue = { TintColor = cfg.white }, level = .65, terrainY = 0, waterFog = fog,
    ramp = function(a,b,x) return math.clamp((x-a)/(b-a),0,1) end,
    submerge = function() end, restoreEye = function() camera.restored = true end,
    equipment = { hasMask = function() return false end },
    weather = function() return 0 end,
    marineColors = function(hour) return if hour == 12 then cfg.white else night, fog, hour/12 end,
}
modules.UnderwaterView = luau.load(fs.readFile(dir.."UnderwaterView.lua"), { environment = env })()
local src = fs.readFile(dir.."Breakers.client.lua")
local fragment = src:sub(assert(src:find("local diveTint=", 1, true)), assert(src:find("-- Conservative view", 1, true))-1)
local render = luau.load("local view,submerged\n"..fragment..[[
return function(wet, dt, x)
    submerged = wet
    workspace.CurrentCamera.CFrame = CFrame.new(x or 0, if wet then -3 else 3, 0)
    immersion(workspace.CurrentCamera.CFrame.Position, 0, 0, dt)
end]], { environment = env })()
render(true, 1)
assert(env.blue.Enabled and #objects == 0)
local other = new("BlurEffect", lighting)
other.Name, other.Size = "OceanDiveWash", 17
world.flag = true
toggle.fn()
render(false, 1)
assert(#objects == 1 and not env.blue.Enabled)
render(true, cfg.peak)
assert(count("BlurEffect") == 2 and count("ColorCorrectionEffect") == 1 and not env.blue.Enabled)
assert(count("Beam") == cfg.full.shafts+cfg.full.glints+1 and count("Part") == cfg.full.bubbles)
services.UserInputService.TouchEnabled = true
render(true, 1)
assert(count("Beam") == cfg.phone.shafts+cfg.phone.glints+1 and count("Part") == cfg.phone.bubbles)
assert(count("BlurEffect") == 1 and lighting.FogEnd == 89)
services.GuiService.ReducedMotionEnabled = true
render(true, 1)
assert(count("Beam") == 0 and count("Part") == 0)
lighting.ClockTime = 0
render(false, 1)
local function clean()
    assert(count("ColorCorrectionEffect") == 0 and count("BlurEffect") == 1 and count("Beam") == 0)
    assert(other.Parent == lighting and other.Size == 17)
    assert(lighting.FogColor == night and lighting.FogEnd == 475 and lighting.FogStart == 100)
end
clean()
services.GuiService.ReducedMotionEnabled = false
-- Перенос в пределах плейса не должен оставлять шлейф на новом месте.
render(true, 1)
render(false, cfg.peak, cfg.jump+1)
clean()
for _, event in { hum.Died, player.CharacterRemoving, player.CharacterAdded, changed } do
    render(true, cfg.peak)
    event.fn()
    clean()
end
render(true, cfg.peak)
player.OnTeleport.fn(r.Enum.TeleportState.Started)
render(true, 1)
clean()
player.OnTeleport.fn(r.Enum.TeleportState.Failed)
render(true, cfg.peak)
world.flag = false
toggle.fn()
clean()
world.flag = true
toggle.fn()
render(true, cfg.peak)
lighting.FogStart = 33
script.Destroying.fn()
assert(lighting.FogStart == 33 and lighting.FogEnd == 475 and lighting.FogColor == night)
assert(camera.restored and count("BlurEffect") == 1 and not toggle.fn and not hum.Died.fn)
print("OK underwater")
