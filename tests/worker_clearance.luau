local fs, rb, luau = require("@lune/fs"), require("@lune/roblox"), require("@lune/luau")
local env = table.clone(rb)
local V,C = rb.Vector3,rb.CFrame
local root = "E:/Roblox-output/Astra-night-20261227/"
local server = "src/ServerScriptService/"
local function run(src)
	return luau.load(src,{environment=env,injectGlobals=true})()
end
env.Civilian = {}
env.require = function(key) return assert(env[key],key) end
env.script = {Parent={WaitForChild=function(_,key) return key end}}
for _, key in {"WorkerClips","WorkerMotion","WorkerDeck","CombatBoat","PatrolLogic"} do env[key] = run(fs.readFile(server..key..".lua")) end
local deck,motion = env.WorkerDeck,env.WorkerMotion
do
	local tilt = C.Angles(.2,.7,-.15)
	local wedge = deck.box(tilt,V.new(3,2,2),true)
	assert(deck.gap(deck.box(tilt*C.new(0,.7,-.6),V.one*.25),wedge)>0)
	assert(deck.gap(deck.box(tilt*C.new(0,.3,.6),V.one*.25),wedge)<0)
	local swept = deck.box(tilt*C.new(0,0,-2),V.one*.5)
	assert(deck.gap(swept,wedge)>0)
	swept.sweep = tilt.LookVector*1.9
	assert(deck.gap(swept,wedge)<0)
end
env.Logic,env.SEAT_DROP_M = env.PatrolLogic,env.PatrolLogic.seatDrop
local boat = fs.readFile(server.."PiratePatrolBoat.server.lua")
local function section(first,last)
	local i = assert(boat:find(first,1,true))
	return boat:sub(i,assert(boat:find(last,i,true))-1)
end
local specs,Rig,hosts,markers = run(section("local CARGO_POSTS","local MARINES")..section("local BODY =","local warned")
	..section("local Rig =","local Pirate =")..section("local function readMarkers","function Boat.new").."return TYPES,Rig,weldHosts,readMarkers")
local folder = "E:/Roblox-output/PirateCivilians_v1/upload/CrewModels.rbxm"
local file = root.."place/AstraNight.rbxl"
local live = root.."live/CombatBoats.rbxm"
local world = fs.isFile(file) and rb.deserializePlace(fs.readFile(file))
local models = fs.isFile(folder) and rb.deserializeModel(fs.readFile(folder))[1] or world and world.ReplicatedStorage.MarineModels
local combat = fs.isFile(live) and rb.deserializeModel(fs.readFile(live))[1] or world and world.ServerStorage.PirateCombatBoats
local errors = {}
local function check(id,src)
	for _, p in src:GetDescendants() do if p:IsA("BasePart") then p.Position = p.CFrame.Position end end
	local spec,post,origin,scale,parts,posts = specs[id],nil,nil,3,{},{}
	local hull = src:FindFirstChild("Hull") or src.PrimaryPart
	if id == "CombatL3" then
		local t
		origin,posts,t = env.CombatBoat.prepare(src,env.CombatBoat.spec(3,specs.Patrol),env.Logic)
		spec = {civilian={model="Crew_mechanic",combat=true}}
		posts = {}
	else
		scale = math.max(hull.Size.X,hull.Size.Y,hull.Size.Z)/spec.lenM
		origin = hull.CFrame*C.new(spec.hullToOrigin*scale)
		local front = src:FindFirstChild("Front",true)
		local a,b = src:FindFirstChild(spec.posts[1].mPort,true),src:FindFirstChild(spec.posts[1].mStbd,true)
		local v = front and origin:PointToObjectSpace(front.CFrame.Position) or nil
		if not v and a and b then
			local sb = origin:VectorToObjectSpace(b.CFrame.Position-a.CFrame.Position)
			v = V.new(sb.Z,0,-sb.X)
		end
		if v then origin *= C.Angles(0,math.atan2(-v.X,-v.Z),0) end
		for _, x in spec.posts do
			local p = env.Logic.post(x,scale)
			markers(src,p,origin,scale)
			table.insert(posts,p)
		end
	end
	for _, p in src:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "Front" and not tostring(p:GetAttribute("Group")):find("Mechanic") then
			table.insert(parts,{part=p,rel=origin:ToObjectSpace(p.CFrame)})
		end
	end
	local m = models[spec.civilian.model]
	for _, p in m:GetDescendants() do if p:IsA("BasePart") then p.Position = p.CFrame.Position end end
	local rig = Rig.new(m,hosts(m))
	local plan = deck.plan(spec.civilian,scale,posts,parts,hull,rig)
	if not plan then table.insert(errors,id) print(id,"нет места") return end
	local gap = math.huge
	for _, point in plan.points do
		local base = C.new(point)*plan.frame.Rotation
		for j, other in plan.points do
			if other == point then continue end
			assert(deck.fits(base,plan.bounds,plan.obstacles,other-point))
			local delta = other-point
			for _, name in {"Run","Walk","Hurry"} do
				local steps = math.max(2,math.ceil(delta.Magnitude/.48))
				for i=0,steps*12 do
					local u = i/(steps*12)
					local p = motion.pose(name,motion.clips[name].length*u*steps*.5,plan.narrow)
					motion.stride(p,base:VectorToObjectSpace(delta),u,steps)
					gap = deck.clearance(rig,base+delta*u,p,plan.nearby,gap)
					assert(gap>0,id.." "..name.." путь "..j)
				end
			end
		end
		local nearby = deck.near(base,plan.obstacles)
		for name, clip in motion.clips do
			if id ~= "Cargo" and (name=="Lift" or name=="Lower" or name=="Carry") then continue end
			for i = 0,math.ceil(clip.length*15) do
				local p = motion.pose(name,i/15,plan.narrow)
				local d,hit = deck.clearance(rig,base,p,nearby,gap)
				assert(d>0,id.." "..name.." "..tostring(hit))
				gap = d
			end
		end
	end
	print(id,plan.frame.Position,plan.frame.LookVector,#plan.points,plan.narrow,"зазор",gap)
end
if models then
	if world then
		check("Cargo",world.ReplicatedStorage.CargoBoat_SCENE)
		check("Patrol",world.ReplicatedStorage.PirateBoat_SCENE)
	end
	check("RaiderL0",rb.deserializeModel(fs.readFile("src/ServerStorage/PirateRaiderAssets.rbxmx"))[1]:FindFirstChild("PirateRaiderL0",true))
	if combat then check("CombatL3",combat.PirateCombatBoat_Level3) end
else print("Нет внешних моделей рабочих") end
assert(#errors == 0,table.concat(errors,", "))
print("OK")
