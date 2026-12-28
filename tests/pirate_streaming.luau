-- На клиент сначала приехала часть рига, затем плечо и только потом весь остров.
local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local CF = R.CFrame
local frame, cleanup
local function obj(name, parent)
	local m = {Name=name, Parent=parent, children={}}
	function m:IsA(k) return k == (self.class or "Model") end
	function m:IsDescendantOf(p) return self.Parent == p or (self.Parent and self.Parent:IsDescendantOf(p)) end
	function m:GetAttribute(k) return self[k] end
	function m:FindFirstChild(k) return self[k] end
	function m:FindFirstChildWhichIsA(k) return self[k] end
	function m:GetChildren() return self.children end
	m.GetDescendants = m.GetChildren
	if parent then table.insert(parent.children, m) end
	return m
end
local world = obj("Workspace")
function world:GetServerTimeNow() return 100 end
local island = obj("PirateIsland_SCENE", world)
island.Enemies = obj("Enemies", island)
local npc = obj("Pirate_Bosun", island.Enemies)
local function motor(name)
	local joint = obj(name, npc)
	joint.class, joint.Transform = "Motor6D", CF.identity
	return joint
end
motor("RootJoint")
npc.Clip, npc.ClipOnce, npc.ClipOverlay = "Aim_Pistol", "ThrowBomb", "Reload_Pistol"
npc.ClipOnceT, npc.ClipOverlayT = 10, 10
local rs = {WaitForChild = function(_, k) return k end}
function rs:FindFirstChild(k) return {Name=k, IsA=function() return true end} end
local run = {IsServer=function() return true end, RenderStepped={Connect=function(_, f) frame = f end}}
local modules = {
	PirateIslandDefs = require("../src/ReplicatedStorage/PirateIslandDefs"),
	PirateCombatClips = require("../src/ReplicatedStorage/PirateCombatClips"),
	PirateCrewClips = luau.load(fs.readFile("src/ReplicatedStorage/PirateCrewClips.lua"),
		{environment={CFrame=CF, script={Parent=obj("RS")}}})(),
}
local env = {
	game={GetService=function(_, k) return ({Workspace=world, ReplicatedStorage=rs, RunService=run})[k] end},
	CFrame=CF, require=function(k) return modules[if type(k) == "table" then k.Name else k] end,
	task={spawn=function(f) cleanup=coroutine.create(f) end, wait=coroutine.yield},
	warn=function() end, print=function() end,
}
modules.CrewClips = luau.load(fs.readFile("src/ReplicatedStorage/CrewClips.lua"), {environment=env})()
local src = fs.readFile("src/StarterPlayerScripts/PirateIslandAnim.client.lua")
local players = luau.load(src .. "\nreturn players", {environment=env})()
local errors = {}
local function check(ok, msg) if not ok then table.insert(errors, msg) end end
local frozen = modules.CrewClips.attach(npc)
frozen:play("Melee_Jab")
local last = frozen.clip.keys[#frozen.clip.keys].p
local original = last["Right Arm"]
frozen:overlay("Reload_Pistol", {["Right Arm"]=true})
frozen:step(.7)
check(last["Right Arm"] == original, "наложение испортило общий ключ")
frame(.02)
local p = players[npc]
check(not p.onceClip and not p.ovClip, "старые события проиграны повторно")
local arm = motor("Right Shoulder")
frame(1.1)
check(p.motors["Right Arm"] == arm, "не привязано плечо")
arm.Parent = nil
table.remove(npc.children)
local replacement = motor("Right Shoulder")
frame(1.1)
check(p.motors["Right Arm"] == replacement, "плечо осталось от старого рига")
npc.ClipOnceT, npc.ClipOverlayT = 99.5, 99.7
frame(.02)
check(p.onceClip and p.ovClip and p.t >= .5 and p.ovT >= .3, "потеряно время с начала события")
npc.ClipOverlay = nil
frame(.02)
check(not p.ovClip, "наложение не снято по команде сервера")
frame(2)
npc.Clip, npc.ClipT = "SabreSwing", 98
frame(2)
npc.ClipT = 100
frame(.02)
check(p.t < .1, "второй удар пловца пропущен")
island.Rebels = obj("Rebels", island)
npc.Clip = "Aim_Pistol"
frame(.02)
check(p.loopName == npc.Clip, "папка Rebels остановила гарнизон")
npc.ClipT = 100.1
frame(.02)
check(p.t > .03, "повторная отметка сбросила цикл")
island.Parent = nil
assert(coroutine.resume(cleanup))
assert(coroutine.resume(cleanup))
check(not players[npc], "кэш после выгрузки острова")
assert(#errors == 0, table.concat(errors, ", "))
print("Клипы, частичный риг и выгрузка: OK")
