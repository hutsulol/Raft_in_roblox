-- Клиентский пул. Отрисовка не участвует в выборе цели или расчёте урона.
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local Guns=require(RS.GunDefs)
local Mount=require(RS.GunMount)
local Sounds=require(RS.GunSounds)
local Acts=require(RS.GunnerActs)
local FX={kick=0,mark=0}
local V,CF=Vector3.new,CFrame.new
local pool,particles,rounds,shells,poses={},{},{},{},{}
local red=Color3.fromRGB(255,60,8)
local white=Color3.fromRGB(255,244,206)
local water=Color3.fromRGB(129,228,255)
local colors={"ff5245","ffdc46","58ffbc","55b5ff","ff73df"}
local function tint(d,i)
	return Color3.fromHex(d.effect=="fan" and colors[i or 1] or string.format("%06x",d.tint))
end

local function take(color,shape)
	local p=table.remove(pool)
	if not p then
		p=Instance.new("Part")
		p.Name="GunParticle"
		p.Anchored,p.CanCollide,p.CanQuery,p.CanTouch,p.CastShadow=true,false,false,false,false
	end
	p.Material,p.Color,p.Shape,p.Transparency=Enum.Material.Neon,color,shape or Enum.PartType.Ball,0
	p.Parent=workspace
	return p
end
local function release(p)
	p.Parent=nil
	table.insert(pool,p)
end
local function line(p,a,b,width)
	p.Size=V(width,width,math.max(.02,(b-a).Magnitude))
	p.CFrame=CF((a+b)*.5,b)
end
local function effect(life,color,update,shape)
	if #particles>=240 then return end
	local p=take(color,shape)
	table.insert(particles,{age=0,life=life,part=p,update=update})
	update(p,0)
end
local function beam(a,b,width,color,life)
	effect(life,color,function(p,t)
		line(p,a,b,width*(1-t)+.015)
		p.Transparency=t
	end,Enum.PartType.Block)
end
local function pulse(pos,color,size,life)
	effect(life,color,function(p,t)
		p.Size=Vector3.one*(.1+size*t)
		p.CFrame=CF(pos)
		p.Transparency=t
	end)
end
local function spray(pos,color,n,speed,wood)
	for _=1,n do
		local v=V(math.random()-.5,math.random(),math.random()-.5)*speed
		effect(.55,color,function(p,t)
			p.CFrame=CF(pos+v*t-Vector3.yAxis*(speed*t*t))*CFrame.Angles(t*12,v.X,t*7)
			p.Size=(wood and V(.15,.16,.78) or V(.26,.26,.55))*(1-t*.75)
			p.Transparency=t*t
			if wood then p.Material=Enum.Material.Wood end
		end,Enum.PartType.Block)
	end
end

local function smoke(from,dir,d)
	local cf=CF(from,from+dir)
	for i=1,10 do
		local a=i*math.pi/5
		local radial=cf.RightVector*math.cos(a)+cf.UpVector*math.sin(a)
		effect(.46,Color3.fromRGB(209,212,214),function(p,t)
			p.Material=Enum.Material.SmoothPlastic
			p.CFrame=CF(from+dir*t*2+radial*(.45+t*1.65)*d.camera+Vector3.yAxis*t)
			p.Size=Vector3.one*(.26+.78*t)
			p.Transparency=.24+.76*t
		end)
	end
end

local function pose(m,d)
	if not poses[m] then
		local state={d=d,spin={},spinColors={},mouth={},ammo={},recoil=0,age=0}
		for _,p in m:GetDescendants() do
			if p:IsA("Motor6D") then
				if p.Name=="AnimatePushka" or p.Name=="AnimateBarrels" then table.insert(state.spin,p) if p.Part1 then state.spinColors[p]=p.Part1.Color end
				elseif p.Name=="AnimateMouth" then table.insert(state.mouth,p)
				elseif p.Name=="CannonAim" then state.aim=p
				elseif p.Name=="NestRecoil" then state.deck=p end
			elseif p:IsA("BasePart") and (p.Name=="Harpoon" or p.Name:match("^Rocket_") or p.Name:match("^Wooden_Snaryad_")) then
				state.ammo[tonumber(p.Name:match("%d+$")) or 1]=p
			end
		end
		poses[m]=state
	end
	return poses[m]
end

local function recover(id)
	local q=rounds[id]
	if not q then return end
	q.shell.Parent=nil
	local list=shells[q.d.model]
	if #list<10 then table.insert(list,q.shell) else q.shell:Destroy() end
	rounds[id]=nil
end

local function lightning(a,b)
	local prev=a
	for i=1,9 do
		local nextPos=a:Lerp(b,i/9)
		if i<9 then nextPos+=V(math.random()- .5,math.random()-.5,math.random()-.5)*3 end
		beam(prev,nextPos,.45,Color3.fromHex("885aff"),.34)
		beam(prev,nextPos,.18,white,.24)
		prev=nextPos
	end
	pulse(b,Color3.fromHex("dec7ff"),5,.28)
end

local function hit(m,d,pos,part,isWater,did,i)
	local color=tint(d,i)
	if did and FX.current==m then FX.mark=.19 end
	if isWater then
		spray(pos,water,11,11)
		Sounds.play("Common","splash",pos)
	else
		Sounds.play(d.model,"hit",pos)
		if did and d.push then spray(pos,Color3.fromRGB(194,126,56),12,9,true) end
	end
	if d.radius then
		pulse(pos,color,d.radius*1.5,.38)
		spray(pos,white,16,18)
	elseif d.turn then
		for j=1,12 do
			local a=j*math.pi/6
			beam(pos,pos+V(math.sin(a),math.cos(a),math.random()-.5)*6,.23,color,.38)
		end
	else pulse(pos,color,d.seat and 1 or 3,.22) end
	local offset=part and part.CFrame:PointToObjectSpace(pos)
	local function point() return part and part.Parent and part.CFrame:PointToWorldSpace(offset) or pos end
	if d.burn then
		effect(d.ticks,color,function(p,t)
			p.Size=V(.16,2*(d.pool or 4)*(1-t*.5),2*(d.pool or 4)*(1-t*.5))
			p.CFrame=CF(point()+Vector3.yAxis*.11)*CFrame.Angles(0,0,math.pi/2)
			p.Transparency=.24+.35*t+.09*math.sin(t*35)
		end,Enum.PartType.Cylinder)
		for j=1,8 do
			local a=j*math.pi/4
			effect(d.ticks,white,function(p,t)
				local f=(t*4+j*.17)%1
				p.CFrame=CF(point()+V(math.cos(a)*2,2*f,math.sin(a)*2))
				p.Size=V(.42,1.9,.42)*(1-f*.9)
				p.Transparency=f
			end)
		end
	elseif d.effect=="rope" and did and part then
		effect(d.duration,Color3.fromHex("d19a57"),function(p,t)
			local axis=m:FindFirstChild("GunAxis")
			if axis and axis:FindFirstChild("Muzzle") and part.Parent then
				line(p,axis.Muzzle.WorldPosition,point(),.125)
			else p.Transparency=1 end
		end,Enum.PartType.Block)
		effect(d.duration,white,function(p)
			p.CFrame=CF(point(),m:GetPivot().Position)
			p.Size=V(.36,.36,2.1)
		end,Enum.PartType.Block)
	elseif d.freeze and part then
		for j=1,8 do
			local a=j*math.pi/4
			effect(d.duration,color,function(p,t)
				p.Size=V(.48,2.65,.48)*(1-.7*t)
				p.CFrame=CF(point()+V(math.cos(a)*1.6,.6,math.sin(a)*1.6))*CFrame.Angles(a,0,.4)
				p.Transparency=.2+t*.8
			end,Enum.PartType.Block)
		end
	end
end

local function shellFor(d)
	local list=shells[d.model] or {}
	shells[d.model]=list
	return table.remove(list) or Mount.shell(d)
end

local function shot(id,m,d,pos,dir,i,target)
	local color=tint(d,i)
	local s=pose(m,d)
	local ammo=s.ammo[i]
	if ammo then ammo.LocalTransparencyModifier=1 end
	s.recoil,s.fired=d.camera,os.clock()
	if FX.current==m then FX.kick=math.min(2,FX.kick+d.camera) end
	if i==1 or not Sounds.burst[d.model] then Sounds.play(d.model,"fire",m.GunAxis) end
	pulse(pos,color,d.seat and 1.15 or 3,.115)
	if not d.seat or i==1 then smoke(pos,dir,d) end
	if d.effect=="chain" then pulse(pos,white,4,.2) return end
	if d.freeze then
		local shell=shellFor(d)
		shell:PivotTo(CF(pos,pos+dir))
		shell.Parent=workspace
		rounds[-id]={shell=shell,age=0,pos=pos,from=pos,dir=dir,d=d,color=color,trail=0,life=d.range/d.speed}
		local cf=CF(pos,pos+dir)
		for j=1,28 do
			local v=(cf*CFrame.Angles(math.rad(math.random(-11,11)),math.rad(math.random(-14,14)),0)).LookVector
			effect(.52,color,function(p,t)
				p.Size=Vector3.one*(.25+1.6*t)
				p.Transparency=t
				p.CFrame=CF(pos+v*t*d.range)
			end)
		end
		return
	end
	local shell=shellFor(d)
	shell:PivotTo(CF(pos,pos+dir))
	shell.Parent=workspace
	rounds[id]={shell=shell,age=0,pos=pos,from=pos,dir=dir,d=d,target=target,color=color,trail=0}
end

local function receive(action,id,m,name,a,b,c,e,i)
	if action=="hit" or action=="end" then recover(id) end
	if not m or not m.Parent or not m.PrimaryPart then return end
	local d=Guns.byId[name]
	if not d or (workspace.CurrentCamera.CFrame.Position-m.PrimaryPart.Position).Magnitude>430 then return end
	if action=="charge" then
		local s=pose(m,d)
		s.age=math.max(0,workspace:GetServerTimeNow()-a)
		s.cycle,s.hot=b,c
		s.vent=nil
		-- Перезарядка: тот же старт и темп, что у рук стрелка
		local from,rate=Acts.reload(d,b,c)
		local turn=m:FindFirstChild("GunTurn")
		if from and turn then
			local token={}
			s.token=token
			task.delay(math.max(0,from-s.age),function()
				if poses[m]==s and s.token==token and turn.Parent and (m:GetAttribute("GunnerId") or m:FindFirstChild("Gunner")) then
					Sounds.play(d.model,"reload",turn,rate)
				end
			end)
		end
		if d.charge>0 then
			Sounds.play(d.model,"charge",m.GunAxis)
			effect(d.charge,tint(d),function(p,t)
				local axis=m:FindFirstChild("GunAxis")
				if not axis or not axis:FindFirstChild("Muzzle") then p.Transparency=1 return end
				p.CFrame=CF(axis.Muzzle.WorldPosition)
				p.Size=Vector3.one*(.24+t*2.35)
				p.Transparency=.7-.5*t
			end)
		end
	elseif action=="shot" then shot(id,m,d,a,b,c,e)
	elseif action=="hit" then hit(m,d,a,b,c,e,i)
	elseif action=="chain" then
		local shell=shellFor(d)
		shell:PivotTo(CF(a[1]))
		shell.Parent=workspace
		task.delay(.28,function()
			shell.Parent=nil
			if #shells[d.model]<6 then table.insert(shells[d.model],shell) else shell:Destroy() end
		end)
		if #a<2 then lightning(a[1],b) return end
		if FX.current==m then FX.mark=.22 end
		for j=2,#a do task.delay((j-2)*.065,lightning,a[j-1],a[j]) end
	end
end

Run.RenderStepped:Connect(function(dt)
	FX.mark=math.max(0,FX.mark-dt)
	FX.kick*=math.exp(-dt*11)
	for id,q in rounds do
		q.age+=dt
		local d,old=q.d,q.pos
		if q.age>(q.life or 6.2) then recover(id) continue end
		if d.turn then
			if q.target and q.target.Parent then q.dir=Guns.seek(q.dir,q.target.Position-old,d.turn*dt) end
			q.pos+=q.dir*d.speed*dt
		else q.pos=Guns.arc(q.from,q.dir*d.speed,Vector3.yAxis*d.gravity,q.age) end
		local v=q.pos-old
		if v.Magnitude>.001 then q.shell:PivotTo(CF(q.pos,q.pos+v)) end
		q.trail-=dt
		if q.trail<=0 then
			q.trail=.032
			beam(q.pos-q.dir*(d.seat and 7 or 3),q.pos,d.seat and .1 or .18,q.color,.09)
		end
	end
	for i=#particles,1,-1 do
		local f=particles[i]
		f.age+=dt
		if f.age>=f.life then release(f.part) table.remove(particles,i)
		else f.update(f.part,f.age/f.life) end
	end
	for m,s in poses do
		if not m.Parent or not m:FindFirstChild("GunAxis") then poses[m]=nil continue end
		s.age+=dt
		local d=s.d
		local done=s.age>(s.cycle or d.reload)
		local k=done and 0 or s.recoil
		s.recoil*=math.exp(-dt*12)
		if s.hot and not s.vent and s.age>1.02 and m.GunAxis:FindFirstChild("Muzzle") then
			s.vent=true
			local tip=m.GunAxis.Muzzle.WorldPosition
			smoke(tip,Vector3.yAxis,{camera=.6})
			Sounds.play("Common","vent",tip)
		elseif not s.hot then s.vent=nil end
		if d.heat and s.hot then
			for motor,base in s.spinColors do
				if motor.Part1 then motor.Part1.Color=base:Lerp(red,math.clamp((s.cycle-s.age)*.6,0,1)) end
			end
		end
		if s.aim then s.aim.Transform=CF(0,0,k*.46) end
		if s.deck then s.deck.Transform=CF(0,-k*.12,k*.09) end
		for _,motor in s.mouth do
			motor.Transform=CFrame.Angles(-.68*math.clamp(math.min(s.age,.95-s.age)*5,0,1),0,0)
		end
		for _,motor in s.spin do
			local a=math.min(s.age,1.5)
			motor.Transform=CFrame.Angles(0,0,done and 0 or (d.heat and 16 or 28)*a*math.min(1,a/d.charge))
		end
		if done then
			for _,p in s.ammo do p.LocalTransparencyModifier=0 end
			poses[m]=nil
		end
	end
end)
RS:WaitForChild("GunFX").OnClientEvent:Connect(receive)
require(script.Parent:WaitForChild("GunnerPose")).start(function(m) return poses[m] end)
return FX
