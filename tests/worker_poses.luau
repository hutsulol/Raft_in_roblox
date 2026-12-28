local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local env = table.clone(rb)
env.script = {Parent={WaitForChild=function(_,key) return key end}}
env.require = function(key) return env[key] end
for _, k in {"WorkerClips","WorkerMotion"} do
	env[k] = luau.load(fs.readFile("src/ServerScriptService/"..k..".lua"),{environment=env,injectGlobals=true})()
end
local motion,V = env.WorkerMotion,rb.Vector3
local names = {}
for k in motion.clips do table.insert(names,k) end
table.sort(names)
if require("@lune/process").args[1] == "sheet" then
	local data = {}
	for _, name in names do
		local frames = {}
		for _, t in {.18,.35,.5,.68,.82} do
			local pose = motion.pose(name,motion.clips[name].length*t,true)
			if name=="Walk" or name=="Hurry" or name=="Carry" or name=="Run" then motion.stride(pose,V.new(0,0,-1),t,2) end
			local boxes = {}
			for _, limb in {"Left Leg","Right Leg","Left Arm","Torso","Head","Right Arm","Crate","Wrench"} do
				if limb=="Crate" and pose.take == 0 then continue end
				if limb=="Wrench" and name~="Wrench" and name~="Hammer" then continue end
				local size = ({Torso=V.new(2,2,1.3),Head=V.new(1.7,1.6,1.6),Crate=V.new(1.25,1.27,1.28),Wrench=V.new(.18,.46,2.02)})[limb] or V.new(1,2,1)
				local points = {}
				for i=0,7 do
					local v = pose[limb]*(size*V.new(i%2-.5,math.floor(i/2)%2-.5,math.floor(i/4)-.5))
					table.insert(points,{-.81*v.X+.586*v.Z,-v.Y+.1*v.Z,-v.Z-.55*v.X})
				end
				table.insert(boxes,{name=limb,points=points})
			end
			table.insert(frames,boxes)
		end
		table.insert(data,{name=name,frames=frames})
	end
	print(require("@lune/serde").encode("json",data))
	return
end

local worst = {}
local function measure(tag,n,key)
	if not worst[tag] or n>worst[tag][1] then worst[tag] = {n,key} end
end
local function check(p,prev,label,air)
	for _,k in motion.order do
		local cf = p[k]
		if k:find("Leg") then
			local bottom = cf.Y - cf.UpVector.Y - .5*math.abs(cf.RightVector.Y)
			measure("sink",-bottom,label)
			if not air then
				measure("float",bottom,label)
				local ankle = cf*V.new(0,-1,0)
				measure("slide",math.abs(ankle.X-(k=="Left Leg" and -.5 or .5)),label)
			end
		end
		if prev then
			measure("jump",(prev[k].Position-cf.Position).Magnitude,label.." "..k)
			local _, angle = prev[k]:ToObjectSpace(cf):ToAxisAngle()
			measure("angle",math.deg(math.min(math.abs(angle),math.pi*2-math.abs(angle))),label.." "..k)
		end
	end
	if prev then
		for _, k in {"Crate","Wrench"} do measure("prop",(prev[k].Position-p[k].Position).Magnitude,label.." "..k) end
	end
end

for _, tight in {false,true} do
	for _, name in names do
		local clip,prev = motion.clips[name],nil
		assert(#clip.keys>=3)
		if name:find("JoyA") then assert(motion.pose(name,.59,tight).jump>.59) end
		for frame=0,math.ceil(clip.length*60) do
			local p = motion.pose(name,frame/60,tight)
			check(p,prev,name,name:find("JoyA"))
			prev = p
		end
		for _, other in names do
			local first = motion.pose(name,clip.length*.46,tight)
			prev = first
			for i=1,17 do
				local t = i/60
				local p = motion.pose(other,t,tight,first,t/.28)
				check(p,prev,name.." -> "..other,name:find("JoyA") or other:find("JoyA"))
				prev = p
			end
		end
	end
end
for _, name in {"Run","Walk","Carry","Hurry"} do
	local delta = V.new(.5,0,-1.7)
	local prev = {}
	for i=0,160 do
		local u = i/160
		local pose = motion.pose(name,u*motion.clips[name].length*2,true)
		motion.stride(pose,delta,u,4)
		if i%10==0 then
			for _, target in {"Startle","Duck","HandsUp","Flinch","Brace","Point","Grieve"} do
				local last = pose
				for f=1,17 do
					local nextPose = motion.pose(target,f/60,true,pose,f/16.8)
					check(nextPose,last,name.." -> "..target,true)
					last = nextPose
				end
			end
		end
		for j, k in {"Left Leg","Right Leg"} do
			local cf = pose[k]+delta*u
			local ankle = cf*V.new(0,-1,0)
			local lift = cf.Y-cf.UpVector.Y-.5*math.abs(cf.RightVector.Y)
			measure("sink",-lift,name)
			if j~=math.floor(u*4)%2+1 then
				measure("float",lift,name)
				if prev[k] then measure("travel",(prev[k]-ankle).Magnitude,name) else prev[k] = ankle end
			else prev[k] = nil end
		end
	end
end
for k,v in worst do print(k,v[1],v[2]) end
for k,v in {sink=.002,float=.01,slide=.012,jump=.52,angle=28,prop=.6,travel=.015} do assert(worst[k][1]<v,k) end
assert(#names>=24)
print("OK",#names,"клипов,",(#names)^2,"пар")
