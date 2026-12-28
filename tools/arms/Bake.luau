-- Blender передаёт сюда метки, центры деталей и габариты из импорта GLB.
-- Никакой второй анимации на Python: руки, оружие и механизмы берём из игры.
local fs, serde, rb = require("@lune/fs"), require("@lune/serde"), require("@lune/roblox")
local pose = require("./Pose")
local defs = require("../../src/ReplicatedStorage/ArmDefs")
local cues = require("../../src/ReplicatedStorage/ArmCues")
local args = require("@lune/process").args
local demo,r15 = args[1]=="demo",args[2]=="r15"
local prefix = r15 and "out/arms_r15" or "out/arms"
if r15 then pose=require("./Rig15").pose end
local C, V = rb.CFrame.new, rb.Vector3.new
local models = serde.decode("json",fs.readFile(prefix.."-input.json"))
local fps = 24
local function pack(cf) return {cf:GetComponents()} end
local function keyframes(d)
	local q = d.timings
	if q.drop then return { .08,q.drop,q.belt+.05,q.seat-.065,q.feed or q.seat,q.charge } end
	if q.shell then return { .05,.17,.34,.62,.80,.92 } end
	if q.back then return { .06,q.back,q.clear,q.align,q.seat,.96 } end
	return { .06,q.open,q.eject+.04,q.belt+.06,q.seat,q.shut }
end
local function fall(cf,age,v)
	local y = math.max(-2.87-cf.Y,v.Y*age-16*age*age)
	local dt = math.min(age,(v.Y+math.sqrt(v.Y^2+64*(cf.Y+2.87)))/32)
	return (cf+V(v.X*dt,y,v.Z*dt))*rb.CFrame.Angles(dt*6,dt*3,dt*5)
end
local function ring(i)
	local angle = i*math.pi/3
	return C(.105*math.cos(angle),.105*math.sin(angle),0)*rb.CFrame.Angles(0,math.pi/2,0)
end
local clips = {}
for _, id in defs.order do
	local d, m = defs.byId[id], {boxes={}}
	local src = assert(models[id],id)
	for name,pos in src.points do m[name]=V(table.unpack(pos)) end
	for _, box in src.boxes do table.insert(m.boxes,{cf=C(table.unpack(box.cf)),half=V(table.unpack(box.half))}) end
	m.Grip2 = m.Grip2 or m.Palm
	local clip = {id=id,title=d.title,frames={},keys={},events={},fx=cues.effect(id,false)}
	local q, start = d.timings, demo and 3.93 or 1.67
	local length = d.reload + (demo and 4.65 or 2.37)
	local shots = demo and (d.auto and {14,14+math.ceil(fps/d.rate),40,64,64+math.ceil(fps/d.rate)}
		or id=="Rem" and {10,31,52,73} or {14,34,54,74}) or {16}
	if demo and r15 then shots = id=="Rem" and {14,40,66} or {14,39,65} end
	local starts = {start}
	if demo and id=="RPG" then
		length,shots,starts,start = 13.5,{12,120,228},{.92,5.42,9.92},.92
	end
	local function cue(t,name)
		table.insert(clip.events,{math.round(t*fps),name})
	end
	for i,n in shots do
		cue(n/fps,"fire"..(1+(i-1)%4))
		if q.shell then cue(n/fps+cues.pumpAt,"pump") end
		if id=="RPG" then cue(n/fps+.04,"flight") cue(n/fps+.37,"boom")
		elseif id~="Piton" then cue(n/fps+(q.shell and .76 or .43),"case") end
	end
	for _,s in starts do
		for _,c in cues.reload(d,d.size) do cue(s+c[1],c[2]) end
		if q.eject then cue(s+q.eject*d.reload+.4,"case") end
	end
	if id~="RPG" then cue(start-.26,"click") end
	for _, u in keyframes(d) do table.insert(clip.keys,math.round((start+u*d.reload)*fps)+1) end
	local old, cases, shells = nil,nil,{}
	for i=0,math.round(length*fps)-1 do
		local t = i/fps
		local shot, n = nil,0
		for k,frame in shots do if i>=frame then shot,n=frame/fps,k end end
		if #starts>1 then start = starts[math.min(3,math.floor(t/4.5)+1)] end
		local elapsed = t-start
		local reload = elapsed >= 0 and elapsed < d.reload and elapsed or nil
		local fire = shot and t-shot or nil
		local ammo = elapsed >= d.reload and d.size or #shots-n
		if id=="RPG" then ammo = (fire and fire<4.1 and elapsed<d.reload) and 0 or 1 end
		if q.shell and reload then ammo=math.max(0,math.floor((elapsed-q.enter)/q.shell)) end
		local f = pose(d,m,{clock=t,equip=t,away=math.max(0,t-length+.26),speed=0,phase=0,aim=math.clamp((t-.05)*3,0,1)*math.clamp((-elapsed-.04)*3,0,1),
			fire=fire,click=elapsed>=-.26 and elapsed+.26 or nil,reload=reload,count=d.size,ammo=ammo})
		local frame = {gun=pack(f.gun),parts={},groups={},hide=f.hide,brass={},flash=fire~=nil and fire<clip.fx.duration,
			third=demo and (id=="RPG" and i>=108 and i<216 or id~="RPG" and i>=32 and i<85),
			age=fire or 10,shot=n,reload=reload,elapsed=elapsed}
		for name,cf in f.parts do frame.parts[name]=pack(cf) end
		for name,cf in f.groups do frame.groups[name]=pack(cf) end
		if q.drop and elapsed >= q.drop*d.reload then
			old = old or f.drop
			frame.old = pack(fall(old,elapsed-q.drop*d.reload,V(-1,-2,-.8)))
		end
		if id == "Piton" then
			if elapsed>=q.eject*d.reload then cases=cases or f.cases end
			for n=1,6 do
				if cases then table.insert(frame.brass,pack(fall(cases*ring(n),elapsed-q.eject*d.reload,V(-2-n*.23,1,1+n*.36)))) end
				if f.loader then table.insert(frame.brass,pack(f.loader*ring(n))) end
			end
		elseif m.Eject and fire and id~="RPG" then
			for j=1,n do
				local age = t-shots[j]/fps-(q.shell and .38 or .018)
				if age>=0 and age<2 then
					shells[j] = shells[j] or f.gun*C(m.Eject)
					table.insert(frame.brass,pack(fall(shells[j],age,V(4,3,1+.2*j))))
				end
			end
		end
		if id=="PKM" and not m.Belt and not f.hide.Belt then
			for n=1,6 do
				local pos=m.Magazine:Lerp(m.Bolt,n/6)-V(.17*math.sin(n*.52),0,0)
				table.insert(frame.brass,pack((f.groups.Belt or f.gun)*C(pos)*rb.CFrame.Angles(0,math.pi/2,0)))
			end
		end
		table.insert(clip.frames,frame)
	end
	table.insert(clips,clip)
end
if r15 then
	local clip={id="Ostroga",title="ОСТРОГА",events={{24,"throw"},{27,"release"},{76,"catch"}},
		keys={10,24,28,38,77,88},frames={}}
	for i=0,107 do
		local t=i/fps
		local name,at
		if i>=76 then name,at="SpearCatch",(i-76)/fps
		elseif i>=39 then name,at="SpearHaul",(i-39)/fps
		elseif i>=24 then name,at="SpearThrow",t-1
		elseif i>=12 then name,at="SpearDraw",t-.5 end
		local f=pose(nil,nil,{clock=t,speed=0,phase=0,equip=t,clip=name,time=at,away=math.max(0,t-4.24)})
		local frame={gun=pack(f.weapon),parts={},groups={},hide={},brass={},flash=false,age=10,
			third=i>=36 and i<70,elapsed=t-1,shot=0}
		if i>=27 and i<76 then
			local u=(i-27)/49
			local dist=math.sin(math.pi*u)*6
			local fly=C(.94,1.25-.86*u+.8*math.sin(math.pi*u),-1.15-dist)*rb.CFrame.Angles(-.4*u,0,0)
			frame.gun=pack(f.weapon:Lerp(fly,math.min(1,(76-i)/6,(i-27)/3)))
			frame.rope=pack(C(f.right))
		end
		for n,cf in f.parts do frame.parts[n]=pack(cf) end
		table.insert(clip.frames,frame)
	end
	table.insert(clips,clip)
end
fs.writeFile(prefix.."-poses.json",serde.encode("json",{fps=fps,clips=clips}))
