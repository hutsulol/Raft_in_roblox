-- Сигнал урона настоящего серверного скрипта. В сцене не ждём кадра
-- определения типа пули, в бою тот же слабый удар оставляет пирата в живых.
local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local source = fs.readFile("src/ServerScriptService/PoisonCovePirate.server.lua")
local function signal()
	return { Connect = function(self, f) self.emit = f return self end, Wait = function() end }
end
local function obj()
	local t = {attrs = {}, Destroying = signal()}
	function t:GetAttribute(k) return self.attrs[k] end
	function t:SetAttribute(k, v) self.attrs[k] = v end
	function t:WaitForChild(k) return self[k] end
	function t:FindFirstChild(k) return self[k] end
	function t:FindFirstChildOfClass(k) return self[k] end
	function t:GetDescendants() return {} end
	function t:IsA(k) return k == "Model" end
	return t
end
local function run(alarm, saved)
	local world, island, pirate, prisoner = obj(), obj(), obj(), obj()
	local players, plr, char = obj(), obj(), obj()
	local root = { Position = R.Vector3.new(0, 3, 0), CFrame = R.CFrame.new() }
	local hum = {HealthChanged = signal(), Died = signal(), MoveTo = function() end}
	plr.Name, plr.UserId, plr.Parent, plr.Character = "Игрок", 1, players, char
	plr.attrs.PoisonCoveMissionActive = true
	char.Humanoid, char.HumanoidRootPart = {Health = 100}, root
	function players:GetPlayers() return {plr} end
	pirate.Humanoid, pirate.HumanoidRootPart = hum, root
	island.Name, island.Parent, island.attrs.CaptiveSceneStartedAt = "StartIsle_SCENE", world, 0
	island.StartCoveActors = obj()
	island.StartCoveActors.Pirate_StationKeeper, island.StartCoveActors.Captive_Prisoner = pirate, prisoner
	world.ChildAdded, world.Heartbeat = signal(), signal()
	function world:GetChildren() return {island} end
	function world:GetServerTimeNow() return 1 end
	function world:IsStudio() return false end
	function world:CreatePath() return {} end
	local remote, prompts = signal(), 0
	local env = {
		game = {GetService = function(_, k) return k == "Players" and players or world end},
		require = function() return {new = obj} end,
		task = {spawn = function(f, ...) f(...) end},
		Instance = {new = function(k)
			if k == "ProximityPrompt" then prompts += 1 end
			return {OnServerEvent = remote}
		end},
		Enum = {HumanoidHealthDisplayType = {}, RaycastFilterType = {}, OrientationAlignmentMode = {}, KeyCode = {}},
		Vector3 = R.Vector3, RaycastParams = {new = obj}, _G = {},
	}
	if saved then
		world.attrs.CovePirateDead = true
		world.attrs.CoveCaptiveFreed = saved == "freed"
	end
	luau.load(source, {environment = env})()
	if saved then
		assert(pirate.attrs.PirateState == "Dead" and hum.Health == 0)
		assert((prisoner.attrs.Freed == true) == (saved == "freed"))
		assert(prompts == (saved == "freed" and 0 or 1))
		return
	end
	assert(pirate.attrs.PirateState == "Scene")
	if alarm then
		remote.emit(plr, "alarm")
		assert(pirate.attrs.PirateState == "Radio")
	end
	hum.Health -= 1
	hum.HealthChanged.emit(hum.Health)
	if alarm then
		assert(pirate.attrs.HP == 99 and hum.Health > 0 and prompts == 0)
	else
		hum.Died.emit()
		assert(hum.Health == 0 and pirate.attrs.HP == 0 and island.attrs.PirateKilledSilently)
		assert(prompts == 1 and not plr.attrs.PoisonCoveMissionFailed)
	end
end
run(false)
run(true)
run(false, "dead")
run(false, "freed")
print("Ядовитый остров: за 1 урон до тревоги 0 HP, после тревоги 99 HP")
