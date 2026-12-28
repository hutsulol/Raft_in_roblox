local fs,rb,luau=require("@lune/fs"),require("@lune/roblox"),require("@lune/luau")
local env=table.clone(rb)
env.script={Parent=env}
env.WaitForChild=function(_,name) return env[name] end
env.require=function(x) return assert(x) end
for _,k in {"SiteLayout","DenDefs","HomeDefs","BusinessDefs","SitePlacer","BusinessChain","BusinessLayout","BusinessKit","WorkerClips","WorkerMotion","WorkerDeck","BusinessSite","BusinessMotion","BusinessClips"} do
	env[k]=luau.load(fs.readFile("src/ServerScriptService/"..k..".lua"),{environment=env,injectGlobals=true,debugName=k})()
end
env.BusinessClips(env.WorkerClips)
local V,C=rb.Vector3.new,rb.CFrame.new
local origin=C(15,9,-14)*rb.CFrame.Angles(0,.71,0)
local storage=rb.Instance.new("Folder")
local total=0
assert(not env.SiteLayout.DENS_ENABLED)
for _,group in {env.DenDefs,env.HomeDefs,env.BusinessDefs} do
	for name,d in group do
		total+=1
		local plain=env.SitePlacer.build(d,origin,storage)
		assert(not plain:GetAttribute("Imported"))
		local source=rb.Instance.new("Model")
		source.Name,source.Parent=name,storage
		local count=0
		for k in d.meshTexture do
			local mesh=rb.Instance.new("MeshPart")
			mesh.Name,mesh.Size,mesh.Parent=k,V(1,1,1),source
			count+=1
		end
		local imported=env.SitePlacer.build(d,origin,storage)
		assert(imported:GetAttribute("Imported"))
		for _,p in imported:GetDescendants() do
			if p:IsA("BasePart") then
				assert(p.Anchored)
				if p:IsA("MeshPart") then
					assert(not p.CanCollide and (p.CFrame.Position-origin*V(table.unpack(d.centers[p.Name]))).Magnitude<.001)
				else assert(p.CanCollide and p.Transparency==1) end
			end
		end
		local extra=d.loot and 2*#d.loot+6 or 0
		print(name,count,#plain:GetDescendants()+1,#imported:GetDescendants()+1+extra)
		if d.loot then assert(#imported:GetDescendants()+1+extra<220) end
		plain:Destroy()
		imported:Destroy()
	end
end
assert(total==31)
local deck=env.WorkerDeck
local failures={}
local rig={joints={},extras={}}
for _,k in env.WorkerMotion.order do
	local size=k=="Head" and V(1.82,1.83,1.94) or k=="Torso" and V(2.12,2.25,1.32) or V(1.1,2.01,1.1)
	rig.joints[k]={part={Size=size}}
end
for id in env.SiteLayout.business do
	for level=0,3 do
		local plot={origin=origin,state={id=id,stock={}}}
		local model=env.BusinessLayout.build(plot,id,level,storage)
		local obstacles=env.BusinessSite.obstacles(model,true)
		table.insert(obstacles,deck.box(C(plot.points.Board+V(0,3,0))*origin.Rotation,V(9,6,.45)))
		for _,staff in {{Work={}},{Work={},Intake={}},{Work={},Dispatch={}},{Work={},Intake={},Dispatch={}}} do
			local prev={}
			for i=0,239 do
				local t=i%120/120
				plot.state.progress=t
				local view={staff=staff,phase=env.BusinessChain.phase(plot.state,staff,i>=120),ship=t}
				local at={}
				for role in staff do
					local a=env.BusinessMotion.task(plot,role,view,i)
					assert(env.WorkerClips.clips[a.clip],tostring(a.clip))
					for _,p in at do
						if (a.pos-p).Magnitude<4.2 then failures[id..role.." вдвоём"]=i end
					end
					table.insert(at,a.pos)
					local from=prev[role] or a.pos
					local frame=C((from+a.pos)/2+V(0,2.85,0))*origin.Rotation
					local body=deck.box(frame,V(4.2,5.6,4.2))
					body.sweep=(a.pos-from)/2
					for _,box in deck.near(frame,obstacles,{a.pos}) do
						if deck.gap(body,box)<=0 then failures[id..role.." "..tostring(box.name)]=i break end
					end
					-- Дополнительно к непрерывному объёму проверяем позы на маршруте.
					if i%6==0 then
						local pose=env.WorkerMotion.pose(a.clip,i*.25,true)
						local base=rb.CFrame.lookAt(a.pos,a.pos+a.face*V(1,0,1))
						if a.delta then
							env.WorkerMotion.stride(pose,base:VectorToObjectSpace(a.delta),a.u,math.ceil(a.delta.Magnitude/.72))
						end
						local gap,hit=deck.clearance(rig,base,pose,deck.near(base,obstacles),.02)
						if gap<.01 then failures[id..role.." "..a.clip.." "..tostring(hit)]=i end
					end
					prev[role]=a.pos
				end
			end
		end
		local moving={}
		for _,p in model:GetChildren() do
			if p.Name:match("^Move_") then table.insert(moving,{part=p,cf=p.CFrame,size=p.Size}) end
		end
		for _,step in plot.blueprint.steps.Work do
			env.BusinessLayout.animate(plot,{moving=moving,actors={{action={step=step,u=.4}}}})
			for _,m in moving do
				local key=m.part.Name:match("^(Move_%w-)__")
				if key==step.move or table.find(step.alsoMove or {},key) then
					assert(m.part.CFrame~=m.cf or m.part.Size~=m.size,key)
				end
			end
		end
	end
end
for k,v in failures do print(k,v) end
assert(next(failures)==nil)
print("OK 31 модель, 20 маршрутов промыслов")
