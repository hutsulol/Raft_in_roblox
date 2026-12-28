-- Серверная команда для съёмки. Мишени не попадают в WaveDirector, наград нет.
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local Players=game:GetService("Players")
local Guns=require(RS.GunDefs)
local Mount=require(RS.GunMount)
local Shots=require(script.Parent.GunShots)
local PlaceCheck=require(RS.PlaceCheck)

local function block(parent,size,cf,color)
	local p=Instance.new("Part")
	p.Size,p.CFrame,p.Color=size,cf,Color3.fromHex(color)
	p.Anchored,p.CanCollide,p.CanTouch=true,false,false
	p.Parent=parent
	return p
end
local function boat(parent)
	local m=Instance.new("Model")
	m.Name="Катер-мишень"
	m:SetAttribute("GunTarget",true)
	m.PrimaryPart=block(m,Vector3.new(12,3,6),CFrame.identity,"893f25")
	block(m,Vector3.new(13,.45,6.4),CFrame.new(0,1.58,0),"ffb941")
	block(m,Vector3.new(4,2.3,4),CFrame.new(-1,2.9,0),"fff1c4")
	block(m,Vector3.new(4.1,.9,4.1),CFrame.new(-1,3.15,0),"1e4663")
	block(m,Vector3.new(.23,6,.22),CFrame.new(-3.3,4.2,0),"422b23")
	block(m,Vector3.new(2.6,1.6,.15),CFrame.new(-4.5,6.4,0),"f04536")
	for i=1,3 do
		local w=3.6-i*.86
		local p=block(m,Vector3.new(w,w,.16),CFrame.new(2.7,1,3.1+i*.11),i==2 and "fff1cf" or "ef3434")
		p.Shape=Enum.PartType.Cylinder
		p.Size=Vector3.new(.16,w,w)
		p.CFrame*=CFrame.Angles(0,math.pi/2,0)
	end
	m.Parent=parent
	return m
end

local function choose(raft)
	local cells,flat=Mount.cells(raft)
	local free={}
	local test=Mount.make(Guns.byId.Cannon,0)
	for _,cell in cells do
		local cf=Mount.snap(cells,flat,cell.pos,0)
		if cf then
			test:PivotTo(cf)
			if not PlaceCheck.blocked(test,raft) then table.insert(free,cf) end
		end
	end
	test:Destroy()
	local best={}
	for _,cf in free do
		local group={cf}
		for _,v in free do
			local p=cf:PointToObjectSpace(v.Position)
			if math.abs(p.Z)<.6 and math.abs(math.abs(p.X)-10)<.6 and cf.LookVector:Dot(v.LookVector)>.99 then
				table.insert(group,v)
			end
		end
		if #group>#best then best=group end
	end
	return best
end

return function(remote)
	local running=false
	_G.GunShow=function(id,player)
		if running or (id~="all" and not Guns.byId[id]) then return false end
		player=player or Players:GetPlayers()[1]
		local raft=workspace:FindFirstChild("Raft")
		if not player or not raft or not raft.PrimaryPart or player:GetAttribute("_CannonControl") then return false end
		local slots=choose(raft)
		if #slots==0 then warn("Для съёмки нужен свободный край плота") return false end
		local pp=raft.PrimaryPart
		for i,cf in slots do slots[i]=pp.CFrame:ToObjectSpace(cf) end
		local ids=id=="all" and Guns.order or {id}
		local folder=Instance.new("Folder")
		folder.Name,folder.Parent="GunShow",workspace
		local placed={}
		local function place(i,name)
			local d=Guns.byId[name]
			local m=Mount.make(d,(5-d.stars)*2)
			m:SetAttribute("NoSave",true)
			placed[i]=m
			Mount.attach(m,raft,pp.CFrame*slots[i])
			return m
		end
		running=true
		task.spawn(function()
			local ok,err=xpcall(function()
				local pair={boat(folder),boat(folder)}
				for i=2,#slots do place(i,Guns.order[i]) end
				Run.Heartbeat:Wait()
				for _,name in ids do
					if not player.Parent or not pp.Parent then break end
					local m=place(1,name)
					local d=Guns.byId[name]
					local distance=d.effect=="ice" and 36 or 78
					local t,launch,rounds=0,0,{}
					local push={Vector3.zero,Vector3.zero}
					local travel={0,0}
					while t<6.12 and player.Parent and pp.Parent and m.Parent do
						local dt=Run.Heartbeat:Wait()
						local cf=pp.CFrame*slots[1]
						t+=dt
						for j,b in pair do
							travel[j]+=dt*(b:GetAttribute("GunSpeed") or 1)
							push[j]+=(b:GetAttribute("GunPush") or Vector3.zero)*dt
							local x=(j==1 and -6 or 14)+math.sin(travel[j]*.93)*3
							b:PivotTo(cf*CFrame.new(x,.6,-distance-(j-1)*12)+push[j])
						end
						if t>.12 and not m:GetAttribute("Rolling") then
							m:SetAttribute("Rolling",true)
							remote:FireClient(player,"film",m)
						end
						if d.effect=="aa" and t>=launch then
							launch=t+1.85
							for j=-1,1 do
								local p=block(folder,Vector3.one*1.35,cf*CFrame.new(8*j,8,-70),"ff5634")
								p.Shape,p.Material,p.CanQuery=Enum.PartType.Ball,Enum.Material.Neon,false
								p:SetAttribute("ShowShell",true)
								Shots.shells[p]=true
								rounds[p]={x=j,t=t}
							end
						end
						for p,data in rounds do
							local a=(t-data.t)/1.8
							if not p.Parent or a>=1 then
								rounds[p],Shots.shells[p]=nil,nil
								p:Destroy()
							else
								p.CFrame=cf*CFrame.new(data.x*8,6+12*math.sin(math.pi*a),-70+60*a)
							end
						end
					end
					for p in rounds do Shots.shells[p]=nil p:Destroy() end
					m:Destroy()
				end
			end,debug.traceback)
			if player.Parent then remote:FireClient(player,"filmEnd") end
			for _,m in placed do m:Destroy() end
			for p in Shots.shells do if p:GetAttribute("ShowShell") then Shots.shells[p]=nil end end
			folder:Destroy()
			running=false
			if not ok then warn(err) end
		end)
		return true
	end
end
