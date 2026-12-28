-- Настоящий WaveDirector. Вручную двигаем закат, выход по одному и рассвет.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local function loadFile(name, env)
	return luau.load(fs.readFile("src/"..name..".lua"), {environment=env, debugName=name})()
end
local brain = loadFile("ServerScriptService/BoarderBrain", {Vector3=r.Vector3})
-- Весь прежний набор проверяет возвращаемый режим с высадкой.
local rules = table.clone(require("../src/ServerScriptService/RaidRules"))
rules.BOARDING = true
local flight = loadFile("ReplicatedStorage/HarpoonFlight", {Vector3=r.Vector3})
local function simulate(night, n, interrupt, secret, raid, cleared, deploy)
	local lighting, day, attrs = {ClockTime=10}, {Value=night}, {}
	local team, swimmers, boats, ships, recalled = {}, {}, 0, 0, 0
	local function join(health, rescue)
		local char = {
			FindFirstChildOfClass=function() return {Health=health} end,
			GetAttribute=function(_, key) if key=="RescueState" then return rescue end end,
		}
		table.insert(team, {Character=char})
	end
	for _=1,n do join(100) end
	join(0)
	join(1,"land")
	join(1,"carried")
	local services = {
		Players={GetPlayers=function() return team end}, Lighting=lighting,
		Workspace={
			SetAttribute=function(_,k,v) attrs[k]=v end,
			GetAttribute=function(_,k) return attrs[k] end,
		},
		ReplicatedStorage={WaitForChild=function() return day end},
	}
	local globals = {
		SpawnSwimmingPirate=function(_,hp,tutorial,carrier,launch)
			if deploy then assert(launch and launch.near and boats > 0) end
			table.insert(swimmers,{hp=hp,tutorial=tutorial,carrier=carrier})
			assert(hp*100 <= flight.KILL_UNDER)
			if raid and not (raid:GetAttribute("FailFirst") and #swimmers == 1) then
				return r.Instance.new("Model")
			end
		end,
		SpawnRaidBoat=function(_,hp,_,_,level,profile,carrier)
			boats+=1
			local levels = ({{1},{1},{2},{2,3},{2,3,3}})[night-4]
			assert(level == levels[boats] and carrier == (not deploy or boats == 1) and profile.crewHP > 0)
			if deploy then
				local model = r.Instance.new("Model")
				model.Parent = r.Instance.new("Folder")
				local calls = 0
				return model, nil, function()
					calls += 1
					if deploy == "sunk" then return nil end
					if calls < 3 then return false end
					return {near=true}
				end
			end
			return nil,"mock"
		end,
		SpawnEnemyShip=function() ships+=1 end,
		DismissSwimmingPirates=function() recalled+=1 end,
	}
	local boarder, onBoarder
	if raid then
		boarder = r.Instance.new("Model")
		boarder.Parent = r.Instance.new("Folder")
		local hum = r.Instance.new("Humanoid")
		hum.Health, hum.Parent = 25, boarder
		globals.SpawnRaidBoat = function(_, _, _, transfer)
			onBoarder = transfer
			return raid
		end
		globals.SpawnAmmoCase = function() end
	end
	local threads = {}
	local function step(thread)
		local ok, err = coroutine.resume(thread)
		assert(ok, tostring(err))
	end
	local function spawn(fn)
		local thread = coroutine.create(fn)
		table.insert(threads,thread)
		step(thread)
	end
	if cleared == "late" then lighting.ClockTime, attrs.WaveClearedNight = 19, night end
	local rng = {i=0}
	function rng:NextInteger(lo, hi)
		if lo == hi or hi == 3 then return lo end
		self.i+=1 return self.i
	end
	function rng:NextNumber() return 0.25 end
	loadFile("ServerScriptService/WaveDirector.server", {
		Vector3=r.Vector3, Instance=r.Instance, Color3=r.Color3, Enum=r.Enum,
		task={spawn=spawn,wait=coroutine.yield}, Random={new=function() return rng end},
		game={GetService=function(_,k) return services[k] end}, _G=globals,
		script={Parent={WaitForChild=function(_,key) return key == "RaidRules" and rules or brain end}}, require=function(m) return m end,
		print=function() end, warn=function(msg) assert(msg:find("mock"),msg) end,
	})
	if secret then assert(globals.SetSecretWave("frost")) end
	if cleared == true then attrs.WaveClearedNight = night end
	lighting.ClockTime=19
	step(threads[2])
	if deploy then assert(boats == 1 and #swimmers == 0 and attrs.WaveClearedNight == 0) end
	table.clear(team) -- состав после первого спавна на эту волну уже не влияет
	join(100)
	local function finish()
		if threads[3] then
			while coroutine.status(threads[3])~="dead" do step(threads[3]) end
		end
	end
	if not interrupt then finish() end
	if raid then
		assert(swimmers[1].carrier and not swimmers[3].carrier)
		assert(swimmers[2].carrier == (raid:GetAttribute("FailFirst") == true))
		onBoarder(boarder)
		raid:SetAttribute("RaidOver", true)
		step(threads[1])
		assert(attrs.WaveClearedNight ~= night, "охранник всё ещё жив")
		boarder:FindFirstChildWhichIsA("Humanoid").Health = 0
		step(threads[1])
		assert(attrs.WaveClearedNight == night)
	elseif not threads[3] then
		assert(attrs.WaveClearedNight == night, "ночь без волны")
	end
	lighting.ClockTime=6
	step(threads[2])
	finish()
	assert(recalled==1 and attrs.WaveClearedNight==night)
	return swimmers,boats,ships
end

local expected = {
	[5]={{2,2,3,3},1,1}, [6]={{1,1,1,2},1.1,1}, [7]={{3,4,4,5},1.2,1},
	[8]={{4,5,5,5},1.35,2}, [9]={{5,5,5,5},1.5,3},
}
for n=1,4 do
	for night=1,10 do
		local swimmers, boats, ships = simulate(night,n)
		local row=expected[night]
		assert(ships==0 and boats==(row and row[3] or 0))
		if night==3 then
			assert(#swimmers==1 and swimmers[1].tutorial and swimmers[1].hp==1)
		elseif row then
			assert(#swimmers==row[1][n] and #swimmers<=brain.MAX_WAVE)
			for _,p in swimmers do assert(math.abs(p.hp-row[2]*(1+.05*(n-1)))<1e-6) end
			local landed, fleet = simulate(night,n,false,false,nil,nil,true)
			assert(#landed == (night==5 and 2 or #swimmers) and fleet == boats)
			for _,p in landed do
				assert(math.abs(p.hp*#landed-swimmers[1].hp*#swimmers+(night==5 and 1.6 or 0)) < 1e-6)
			end
		else
			assert(#swimmers==0)
		end
	end
end
local cleared, raids = simulate(6,2,false,false,nil,true)
assert(#cleared == 0 and raids == 0, "повтор зачищенной ночи")
local late, lateBoats = simulate(6,2,false,false,nil,"late")
assert(#late == 0 and lateBoats == 0)
assert(#simulate(5,4,true)==1)
assert(#simulate(5,4,true,false,nil,nil,true)==0)
assert(#simulate(5,1,false,false,nil,nil,"sunk")==0)
local swimmers,boats,ships = simulate(3,4,false,true)
assert(#swimmers==0 and boats==0 and ships==1)
print("OK — 40 ночей, секретная волна, рассвет во время спавна, порог остроги")
local raid = r.Instance.new("Model")
raid.Parent = r.Instance.new("Folder")
simulate(7, 1, false, false, raid)
raid:SetAttribute("RaidOver", nil)
raid:SetAttribute("FailFirst", true)
simulate(7, 1, false, false, raid)
print("OK охранник в волне брошенного катера и выбор носителя до спавна")
