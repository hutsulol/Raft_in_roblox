-- Ближайший игрок не обязан быть тем, кто попал острогой в уклоняющегося пирата.
local fs, luau, V = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox").Vector3
local folder = "src/ServerScriptService/"
local function get(self, k) return self[k] end
local function player(id, x)
	return {UserId=id, Character={FindFirstChild=get, HumanoidRootPart={Position=V.new(x, 0, 0)}}}
end
local near, owner = player(1, 2), player(2, 35)
local players = {GetPlayers=function() return {near, owner} end}
function players:GetPlayerByUserId(id) return self:GetPlayers()[id] end
local watch, count, credited = nil, 0, {}
local service = {GetTagged=function() return {} end,
	GetInstanceAddedSignal=function() return {Connect=function(_, f) watch=f end} end}
local env = {
	game={GetService=function(_, k) return k == "Players" and players or service end},
	task={defer=function(f, ...) f(...) end},
	_G={OnQuestEvent=function(p, k, n) count += n credited[k] = p end},
	Flight={KILL_UNDER=500}, Players=players,
}
luau.load(fs.readFile(folder .. "Quests/QuestPirateKill.server.lua"), {environment=env})()
local src = fs.readFile(folder .. "HarpoonSystem.server.lua")
local hurt = luau.load(assert(src:match("(local function hurt%(.+)%s+local function finite%(")) .. "\nreturn hurt",
	{environment=env})()
local died
local hum = {Health=100, MaxHealth=100, FindFirstChild=get, Died={Connect=function(_, f) died=f end}}
local npc = {Name="Pirate_Bosun_Gate", Humanoid=hum, HumanoidRootPart={Position=V.zero}, ClipOnce="DodgeL",
	FindFirstChildWhichIsA=get, FindFirstChild=get, GetAttribute=get, SetAttribute=function(self,k,v) self[k]=v end}
watch(npc)
hurt(owner, hum, npc)
assert(hum.Health == 0 and npc.LastHitBy == owner.UserId)
died()
assert(credited["kill:ThrownHarpoonPirate"] == owner and count == 2)
assert(credited["pirate:kill"] == owner, "личное убийство острогой ушло соседу")
npc.LastHitBy = 99
died()
assert(count == 2, "убийство ушедшего игрока отдано соседу")
npc.LastHitBy = nil
died()
assert(credited["pirate:kill"] == near and count == 3)
print("Острога и личный зачёт убийства: OK")

-- После удара соседа добил стрелок. Проверяем и прямой урон, и взрыв, и догорание.
local combat = fs.readFile(folder .. "ShipCombat.server.lua")
local section = combat:sub(assert(combat:find("local function igniteHumanoid", 1, true)),
	assert(combat:find("workspace.DescendantAdded:Connect(watchBall)", 1, true)) - 1)
function owner:IsA(k) return k == "Player" end
function players:GetPlayerFromCharacter() return nil end
local touch, burn
local ball = {Name="Bullet_Cannon", Position=V.zero, FindFirstChild=get, GetAttribute=get,
	creator={Value=owner, IsA=function(_, k) return k == "ObjectValue" end},
	IsA=function(_, k) return k == "BasePart" end, Touched={Connect=function(_, f) touch=f end}}
local part = {GetAttribute=get}
env.workspace = {FindFirstChild=get, GetPartBoundsInRadius=function() return {part} end}
env.Instance, env.BALL_NAMES, env.HUMANOID_DAMAGE = {new=function() return {} end}, {Bullet_Cannon=true}, 10
env.MAGMA_CANNON_BURN_TIME, env.MAGMA_CANNON_HUM_DPS = 1, 10
env.attachBurnVfx = function() return {} end
env.task.spawn = function(f) burn=f end
env.task.wait = function() end
env.humanoidOf = function() return hum, npc end
env.shipOf = function() return ball.SplashRadius and {} end
env.applyHit = function() end
npc.HumanoidRootPart.FindFirstChild = get
function hum:TakeDamage(amount) self.Health -= amount if self.Health <= 0 then died() end end
local watchBall = luau.load(section .. "\nreturn watchBall", {environment=env})()
local errors = {}
for _, mode in {"прямой", "взрыв", "огонь"} do
	npc.LastHitBy, hum.Health, hum.Parent = near.UserId, mode == "огонь" and 20 or 10, npc
	ball.Magma, ball.SplashRadius = mode == "огонь", if mode == "взрыв" then 5 else nil
	credited["pirate:kill"] = nil
	watchBall(ball)
	touch(part)
	if ball.Magma then npc.LastHitBy = near.UserId burn() end
	assert(hum.Health == 0)
	if credited["pirate:kill"] ~= owner then table.insert(errors, mode) end
end
assert(#errors == 0, table.concat(errors, ", "))
print("Автор последнего попадания снарядом: OK")
