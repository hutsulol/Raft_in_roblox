-- Настоящие задержки броска и запала на управляемых часах.
local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, CF = R.Vector3, R.CFrame
local C = require("../src/ReplicatedStorage/PirateIslandDefs").COMBAT
local errors = {}
local function trial(mode)
	local world, list, items = {}, {}, {}
	local now, release, fuse, warning = 0, nil, nil, nil
	local function actor(x, parent)
		local rig = { Parent = parent, GetAttribute = function(self, k) return self[k] end }
		function rig:IsDescendantOf(p)
			local at = self.Parent
			while at do if at == p then return true end at = at.Parent end
			return false
		end
		local root = { Parent = rig, Position = V.new(x, 3, 0), CFrame = CF.new(x, 3, 0) }
		local hum = { Health = 100, Parent = rig }
		function hum:TakeDamage(n) self.Health -= n end
		function rig:FindFirstChild(k) return k == "HumanoidRootPart" and root or hum end
		rig.FindFirstChildOfClass = rig.FindFirstChild
		return rig, hum, root
	end
	local island = { Parent = world }
	local enemies = { Parent = island }
	local model, hum, root = actor(-20, enemies)
	local victim, hp, target = actor(0, world)
	local behind, protected = actor(5, world)
	local carried, down = actor(-3, world)
	carried.RescueState = "carried"
	list = {{Character=victim}, {Character=behind}, {Character=carried}}
	function world:GetPlayers() return list end
	function world:WaitForChild(k) return k end
	function world:AddItem(item) table.insert(items, item) end
	function world:Raycast(a, d, params)
		if d.Y < -10 then
			local head = not table.find(params.FilterDescendantsInstances, victim)
			return {Position = V.new(0, head and 4 or 0, 0)}
		end
		if mode == "преграда" and a.X < -10 and a.X + d.X >= -10 then return {} end
		if a.X < 3 and a.X + d.X >= 3 then return {} end
	end
	local env = {
		game = {GetService = function() return world end}, Vector3 = V, CFrame = CF, Color3 = R.Color3,
		Instance = {new = function() return {Destroy = function(self) self.Parent = nil end} end},
		Enum = {RaycastFilterType = {Exclude = 1}, PartType = {}, Material = {}},
		RaycastParams = {new = function() return {} end}, os = {clock = function() return now end},
		require = function() return {play = function(name)
			if mode == "звук" and name == "cannon" then target.Position = V.new(40, 3, 0) end
		end} end,
		task = {
			defer = function(f, ...) f(...) end,
			delay = function(t, f) release = t now = t if mode == "до броска" then hum.Health = 0 end f() end,
			wait = function(t)
				now += t or .1
				if t then
					fuse = t
					for _, v in items do if v.Name == "PirateBombZone" and v.Parent then warning = v.CFrame.Position.Y end end
					if mode == "выгрузка" then island.Parent = nil end
					if mode == "после броска" then hum.Health = 0 model.Parent = nil end
				end
			end,
		},
	}
	local bomb = luau.load(fs.readFile("src/ServerScriptService/PirateBomb.lua"), {environment = env})()
	bomb.throw(model, hum, root, target.Position, C)
	assert(release == .89 and hum.Health == (if mode:find("броска") then 0 else 100))
	assert(protected.Health == 100, "за стеной")
	if mode == "звук" then
		if hp.Health == 100 then table.insert(errors, "урон отложен до загрузки звука") end
	elseif mode == "обычно" or mode == "после броска" then
		assert(fuse == C.bombFuse and hp.Health < 100 and warning)
		if math.abs(warning - .1) > .01 then table.insert(errors, "круг висит на голове") end
		if down.Health < 100 then table.insert(errors, "урон переносимому") end
	elseif hp.Health < 100 then table.insert(errors, mode) end
	for _, v in items do assert(not v.Parent, "осталась бомба или круг") end
end
for _, mode in {"обычно", "до броска", "после броска", "выгрузка", "преграда", "звук"} do trial(mode) end
assert(#errors == 0, table.concat(errors, ", "))
print("Бомба, запал, стена, смерть, выгрузка: OK")
