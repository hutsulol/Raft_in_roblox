local fs,luau,rb = require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local env = table.clone(rb)
env.script = {Parent=setmetatable({WaitForChild=function(_,key) return key end},{__index=function(_,k) return k end})}
env.require = function(key) return assert(env[key],key) end
for _,k in {"WorkerClips","WorkerMotion","WorkerDeck","BusinessClips","BusinessChain","BusinessMotion","BusinessKit","BusinessSite"} do
	env[k] = luau.load(fs.readFile("src/ServerScriptService/"..k..".lua"),{environment=env,injectGlobals=true})()
end
env.BusinessClips(env.WorkerClips)
local chain,kit,site = env.BusinessChain,env.BusinessKit,env.BusinessSite
local V,C = rb.Vector3.new,rb.CFrame.new
local parts,colliders,checks = 0,0,0
local deck,motion = env.WorkerDeck,env.WorkerMotion
local rig = {joints={},extras={}}
for _,k in motion.order do
	local size = k=="Head" and V(1.82,1.83,1.94) or k=="Torso" and V(2.12,2.25,1.32) or V(1.1,2.01,1.1)
	rig.joints[k]={part={Size=size}}
end
local function routes(plot,id)
	plot.state = {id=id,stock={}}
	local obstacles = {}
	for _,box in plot.obstacles do
		if box.cf.Y-box.radius<plot.origin.Y+6 then table.insert(obstacles,box) end
	end
	table.insert(obstacles,deck.box(C(plot.points.Board+V(0,3,0))*plot.origin.Rotation,V(9,6,.45)))
	for _,staff in {{Work={}},{Work={},Intake={}},{Work={},Dispatch={}},{Work={},Intake={},Dispatch={}}} do
		for i=0,319 do
			local p = (i%160)/160
			plot.state.progress=p
			local phase = chain.phase(plot.state,staff,i>=160)
			local view = {staff=staff,phase=phase,ship=p}
			local occupied = {}
			for role in staff do
				local a = env.BusinessMotion.task(plot,role,view,i*.25)
				for _,point in occupied do assert((a.pos-point).Magnitude>4.2,id.." "..role.." "..i) end
				table.insert(occupied,a.pos)
				local frame = rb.CFrame.lookAt(a.pos,a.pos+a.face*V(1,0,1))
				local pose = motion.pose(a.clip,i*.25,true)
				if a.delta then
					motion.stride(pose,frame:VectorToObjectSpace(a.delta),a.u,math.ceil(a.delta.Magnitude/.72))
				end
				local near = deck.near(frame,obstacles)
				local gap,hit = deck.clearance(rig,frame,pose,near,.02)
				assert(gap>=.01,id.." "..role.." "..i.." "..tostring(hit))
				checks+=1
			end
		end
	end
end
for _,id in chain.order do
	local plot = {origin=C(71,6,-3)*rb.CFrame.Angles(0,1.3,0)}
	local model = site.model(plot,id)
	local n = 0
	for _,p in model:GetDescendants() do
		if not p:IsA("BasePart") then continue end
		n+=1
		assert(p.Anchored)
		if p.CanCollide then colliders+=1 end
		local rel = plot.origin:ToObjectSpace(p.CFrame)
		local extent = (rel.RightVector:Abs()*p.Size.X+rel.UpVector:Abs()*p.Size.Y+rel.LookVector:Abs()*p.Size.Z)*.5
		assert(math.abs(rel.X)+extent.X<=23.01 and math.abs(rel.Z)+extent.Z<=16.01,p.Name)
	end
	print(id,n)
	assert(n>=150 and n+chain.capacity<=350)
	parts+=n
	assert(site.clear(plot.points,plot.obstacles))
	for _,name in chain.defs[id].clips do
		local clip=env.WorkerClips.clips[name]
		assert(clip.business)
		if clip.implement then
			local frame = C(plot.points.Work)*rb.CFrame.Angles(0,math.pi,0)*plot.origin.Rotation
			local arm = motion.pose(name,clip.length*.5,true)["Right Arm"]
			local grip,length=env.BusinessMotion.grip(arm,frame:PointToObjectSpace(plot.points.Contact))
			local tip = frame*arm*grip*V(0,0,-length*.5)
			assert((tip-plot.points.Contact).Magnitude<.001 and length<5,name)
		end
	end
	routes(plot,id)
	model:Destroy()
end
print("Проверено поз на маршрутах",checks)
local yacht = rb.deserializeModel((fs.readFile("src/ServerStorage/MerchantYacht.rbxmx"):gsub("^.-<roblox","<roblox")))[1]
local hull,boatParts = yacht:FindFirstChild("HullRoot",true),0
assert(hull)
for _,p in yacht:GetDescendants() do if p:IsA("BasePart") then boatParts+=1 end end
print("Яхта",boatParts,"максимум 8 судов, корпусов, досок и полных складов",parts+8*(boatParts+1+chain.capacity))
print("Корпуса",parts,"коллизии",colliders,"с полными складами",parts+chain.capacity*#chain.order)

-- Прогоняем и сборку сцены. Из движка подменены звук, эффекты и скелет.
local rs,store=rb.Instance.new("Folder"),rb.Instance.new("Folder")
yacht.Parent=store
rs.Name="ReplicatedStorage"
local folder=rb.Instance.new("Folder")
folder.Name,folder.Parent="MarineModels",rs
local template=rb.Instance.new("Model")
template.Name,template.Parent="Crew_loader",folder
local services={ServerStorage=store,ReplicatedStorage=rs,
	TweenService={Create=function() return {Play=function() end} end},Debris={AddItem=function() end}}
local sceneEnv=table.clone(env)
sceneEnv.game={GetService=function(_,key) return services[key] end}
sceneEnv.workspace=rb.Instance.new("Folder")
sceneEnv.TweenInfo={new=function() end}
sceneEnv.task={delay=function(_,fn) fn() end}
local sound,hulls=0,0
rb.implementMethod("Sound","Play",function() sound+=1 end)
rb.implementMethod("ParticleEmitter","Emit",function() end)
rb.implementMethod("Model","GetPivot",function() return C() end)
rb.implementMethod("Model","PivotTo",function(_,cf) assert(cf.Y==cf.Y) hulls+=1 end)
sceneEnv.require=function(key) return assert(sceneEnv[key],tostring(key)) end
for _,name in {"MerchantRoute","MarineCrew"} do
	local m=rb.Instance.new("ModuleScript")
	m.Name,m.Parent=name,rs
	sceneEnv[m]=name=="MarineCrew" and {mood=function() end} or luau.load(fs.readFile("src/ReplicatedStorage/MerchantRoute.lua"),{environment=sceneEnv,injectGlobals=true})()
end
sceneEnv.WorkerBrain=require("../src/ServerScriptService/WorkerBrain")
sceneEnv.BoatCivilian={islandRig=function()
	local body={model=template:Clone(),extras={},joints={},apply=function() end}
	for k,j in rig.joints do body.joints[k]={part=j.part,c0=C(),c1i=C()} end
	return body
end}
local scene=luau.load(fs.readFile("src/ServerScriptService/BusinessScene.lua"),{environment=sceneEnv,injectGlobals=true})()
for _,id in chain.order do
	local plot={origin=C(0,5,0),island=rb.Instance.new("Model"),berth=C(14,0,-58),shallow=V(-40,0,0)}
	plot.model=site.model(plot,id)
	plot.state=chain.restore({id=id,key="test",stock={1000,2000,3000}})
	local jobs={}
	for _,role in chain.posts do jobs[role]={name=role,worker={uid=role,trade="loader"}} end
	local function step(now,progress,ship)
		plot.state.progress=progress
		plot.loading,plot.reserved=ship~=nil,2
		scene.sync(plot,jobs,chain.phase(plot.state,jobs,plot.loading),now,ship or 0,24)
		scene.frame(plot,now+.19)
		assert(#plot.view.stock==#plot.state.stock)
		for role in jobs do assert(plot.view.actors[role].frame,role) end
	end
	for i=0,99 do step(i*.46,i/100) end
	for i=0,20 do step(46+i*2,0,i/20) end
	assert(plot.view.boat and plot.view.pallet)
	plot.saleAt,plot.state.stock=86,{3000}
	step(86,0)
	assert(not plot.view.pallet and plot.view.folder:FindFirstChild("Монета"))
	scene.clear(plot)
	assert(not plot.view)
	plot.model:Destroy()
end
assert(sound>0 and hulls>0)
print("OK выгрузка, погрузка, удары",sound,"кадров яхты",hulls)
