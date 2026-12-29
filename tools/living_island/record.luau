local fs,luau,rb,json=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox"),require("@lune/serde")
local shift=require("../../src/ServerScriptService/LivingShift")
local paths=require("../../src/ServerScriptService/LivingPaths")
local brain=require("../../src/ServerScriptService/PirateIslandBrain")
local tactics=require("../../src/ServerScriptService/PirateTactics")
local defs=require("../../src/ReplicatedStorage/PirateIslandDefs")
local env=table.clone(rb)
env.script={Parent={WaitForChild=function(_,key) return key end}}
env.require=function(key) return env[key] end
for _,k in {"WorkerClips","WorkerMotion","LivingPose"} do
	local dir=k=="LivingPose" and "ReplicatedStorage" or "ServerScriptService"
	env[k]=luau.load(fs.readFile("src/"..dir.."/"..k..".lua"),{environment=env,injectGlobals=true})()
end
local tmp="assets_out/tmp/"
local map=json.decode("json",fs.readFile(tmp.."nav.json"))
local walls=json.decode("json",fs.readFile(tmp.."walls.json"))
local nav=paths.new(map)
local function sight(s,p)
	for _,box in walls do
		local x,y,z,w,h,d,r=table.unpack(box)
		local c,b=math.cos(r),math.sin(r)
		local dx,dz=s.x-x,s.z-z
		local u,v=p.x-s.x,p.z-s.z
		local lo,hi=0,1
		local function slab(a,t,radius)
			if math.abs(t)<.00001 then return math.abs(a)<radius end
			local f,g=(-radius-a)/t,(radius-a)/t
			lo,hi=math.max(lo,math.min(f,g)),math.min(hi,math.max(f,g))
			return hi>=lo
		end
		if slab(dx*c-dz*b,u*c-v*b,w/2) and slab(dx*b+dz*c,u*b+v*c,d/2)
			and slab(s.y+4-y,p.y-s.y-1,h/2) then return false end
	end
	return true
end
math.randomseed(95)
local state=shift.new(map,nav,brain,tactics,defs.COMBAT,false)
local check=require("@lune/process").args[1]=="check"
local frames={}
local stopped,blocked={},{}
local kills={5,3,4,2,6,1}
local prev=state:snapshot()
local function encode(p)
	local out={}
	for k,v in p do
		local data={v:GetComponents()}
		for j,n in data do data[j]=math.round(n*10000)/10000 end
		out[k]=data
	end
	return out
end
local player={x=5,y=17,z=-78,hp=1,id=123,lx=0,lz=-1}
for tick=1,check and 3000 or 500 do
	local t=tick/5
	local combat=t>=46 and t<58
	local shot=math.floor((t-46)/2)+1
	local dead=table.find({239,249,259,269,279,289},tick)
	if dead then state.people[kills[dead]].dead=true end
	local target=state.people[kills[shot] or 1]
	if combat then
		local posts={{13,13},{-24,24},{34,6},{5,-83},{4,-86},{-17,-84}}
		player.x,player.z=table.unpack(posts[shot])
		player.y=nav.height(player.x,player.z)
	end
	local night=check and (t%140>=100)
	state:step(.2,combat and {player} or {},night,sight,combat and {x=player.x,y=player.y,z=player.z,range=55} or nil)
	local frame=state:snapshot()
	for i,s in state.people do
		if s.dead then continue end
		if not nav.open(s.x,s.z) and not s.climb then blocked[i]=(blocked[i] or 0)+1 end
		if s.path and #s.path==0 and s.tx and ((s.tx-s.x)^2+(s.tz-s.z)^2)>.1 then
			stopped[s.name.." -> "..s.tx..","..s.tz]=true
		end
	end
	if tick%25==0 and (t<=100 or tick%500==0) then
		local r={}
		for i,s in state.people do if not s.dead then table.insert(r,("%d %d,%d %s"):format(i,s.x,s.z,s.clip)) end end
		print(t,state.stage,state.shipped,table.concat(r," | "))
	end
	if not check then
		for j=0,5 do
			local u=j/6
			local record={people={},goods=encode(env.LivingPose.goods(prev,frame,u)),free=prev.free,player={player.x,player.y,player.z},target=kills[shot]}
			for i=1,10 do
				local a,b=prev[i],frame[i]
				if a[9] then continue end
				local pose,face=env.LivingPose.draw(env.WorkerMotion,i,a,b,u,prev.free)
				record.people[tostring(i)]={pose=encode(pose),face=face,skin=a[8] and 11 or i,shot=a[12]<.21,say=a[11]}
			end
			if combat then
				local a={player.x,player.y,player.z,math.atan2(player.x-target.x,player.z-target.z),0,"Aim",t,false,false,false,false,t%0.42}
				local p
				-- Оружие и поза из той же экипировки, что у защитника.
				a[8]=true
				p=env.LivingPose.draw(env.WorkerMotion,12,a,a,u,false)
				record.people["12"]={pose=encode(p),skin=11,face="Idle_0",shot=t%0.42<.2}
			end
			table.insert(frames,record)
		end
	end
	prev=frame
end
print("blocked",blocked,"no path",stopped)
if check then
	assert(not next(blocked) and not next(stopped))
	assert(state.shipped>=10 and state.people[8].uniform)
else
	fs.writeFile(tmp.."props.json",json.encode("json",env.LivingPose.props))
	fs.writeFile(tmp.."frames.json",json.encode("json",frames))
end
