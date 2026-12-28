-- Стандартный R15 для Animation Editor. В игре пересчёт под кости конкретного игрока.
local fs,serde,rb = require("@lune/fs"),require("@lune/serde"),require("@lune/roblox")
local motion = require("./Rig15").pose
local defs = require("../../src/ReplicatedStorage/ArmDefs")
local cues = require("../../src/ReplicatedStorage/ArmCues")
local models = serde.decode("json",fs.readFile("out/arms_r15-input.json"))
local fps,total = 24,0
local function pack(cf)
	local a={cf:GetComponents()}
	for i,x in a do a[i]=math.round(x*1000000)/1000000 end
	return a
end
local function pose(parent,name,cf)
	local p=rb.Instance.new("Pose")
	p.Name,p.CFrame,p.Parent=name,cf,parent
	return p
end
local function write(folder,id,action,duration,loop,events,sample)
	local seq=rb.Instance.new("KeyframeSequence")
	seq.Name,seq.Priority,seq.Loop=id.."_"..action,rb.Enum.AnimationPriority.Action,loop
	local frames={}
	local times={}
	for i=0,math.ceil(duration*fps) do table.insert(times,math.min(i/fps,duration)) end
	for _,cue in events do table.insert(times,cue[1]) end
	table.sort(times)
	local prev=-1
	for _,t in times do
		if t-prev<.00001 or t>duration then continue end
		prev=t
		local f=sample(t)
		local k=rb.Instance.new("Keyframe")
		k.Time,k.Name,k.Parent=t,"Keyframe",seq
		for _,cue in events do
			if math.abs(cue[1]-t)<.00001 then
				local marker=rb.Instance.new("KeyframeMarker")
				marker.Name,marker.Parent=cue[2],k
			end
		end
		local root=pose(k,"HumanoidRootPart",rb.CFrame.identity)
		local lower=pose(root,"LowerTorso",f.turn.Root)
		local upper=pose(lower,"UpperTorso",f.turn.Waist)
		pose(upper,"Head",f.turn.Neck)
		for _,s in {"Left","Right"} do
			local arm=pose(upper,s.."UpperArm",f.turn[s.."Shoulder"])
			local fore=pose(arm,s.."LowerArm",f.turn[s.."Elbow"])
			pose(fore,s.."Hand",f.turn[s.."Wrist"])
		end
		local frame={t=t,turn={},gun=pack(f.gun),groups={},hide=f.hide}
		for name,cf in f.turn do frame.turn[name]=pack(cf) end
		for name,cf in f.groups do frame.groups[name]=pack(cf) end
		for _,n in {"drop","cases","loader"} do if f[n] then frame[n]=pack(f[n]) end end
		table.insert(frames,frame)
	end
	local xml=rb.serializeModel({seq},true)
	assert(xml:find("<roblox") and #rb.deserializeModel(xml)[1]:GetChildren()==#frames)
	fs.writeFile(folder..action..".rbxmx",xml)
	seq:Destroy()
	total+=1
	return {length=duration,loop=loop,events=events,frames=frames}
end
local ids=table.clone(defs.order)
table.insert(ids,"Ostroga")
for _,id in ids do
	local d=defs.byId[id]
	local folder="out/r15/"..id.."/"
	if not fs.isDir(folder) then fs.writeDir(folder) end
	local m,clips={},{}
	for n,p in models[id].points do m[n]=rb.Vector3.new(table.unpack(p)) end
	m.Grip2=m.Grip2 or m.Palm
	local function clip(name,length,fn,events,loop)
		clips[name]=write(folder,id,name,length,loop or false,events or {},function(t)
			local a={clock=loop and (t/length)*math.pi*2/1.7 or t,speed=0,phase=t/length,ammo=d and d.size or 1}
			fn(a,t)
			return motion(d,m,a)
		end)
	end
	clip(d and "idle" or "hold",3.7,function() end,nil,true)
	clip("walk",.84,function(a) a.speed=6 end,nil,true)
	clip("run",.59,function(a) a.speed=16 end,nil,true)
	clip("aim",3.7,function(a) a.aim=1 end,nil,true)
	clip("equip",.31,function(a,t) a.equip=t end)
	clip("putAway",.24,function(a,t) a.away=t end)
	if d then
		clip("shot",d.id=="Rem" and .73 or .41,function(a,t) a.fire,a.aim=t,1 end,
			id=="Rem" and {{0,"fire1"},{cues.pumpAt,"pump"}} or {{0,"fire1"}})
		clip("click",.22,function(a,t) a.ammo,a.click=0,t end,{{0,"click"}})
		clip("inspect",1.65,function(a,t) a.inspect=t end)
		clip("reload",d.reload,function(a,t) a.ammo,a.reload,a.count=0,t,d.size end,cues.reload(d,d.size))
	else
		for name,length in require("./Rig15").motion.lengths do
			local events=name=="SpearThrow" and {{0,"throw"},{.12,"release"}} or name=="SpearCatch" and {{0,"catch"}} or {}
			clip(name,length,function(a,t) a.clip,a.time=name,t end,events,name=="SpearHaul")
		end
	end
	fs.writeFile(folder.."clips.json",serde.encode("json",{id=id,fps=fps,clips=clips}))
	print(id,total)
end
assert(total==121)
print("OK",total,"KeyframeSequence")
