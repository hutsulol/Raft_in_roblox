-- Ставит стрелка в позу у орудия: каждый кадр после Animator, поверх его клипов.
-- Стрелок — игрок (атрибут GunnerId на пушке) или матрос в папке Gunner. Тело R15 или R6.
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local Players=game:GetService("Players")
local Rig=require(RS:WaitForChild("GunnerRig"))
local Acts=require(RS:WaitForChild("GunnerActs"))
local Sounds=require(RS:WaitForChild("GunSounds"))
local Guns=require(RS:WaitForChild("GunDefs"))
local CF,V=CFrame.new,Vector3.new
local Pose={}
local active,rigs={},setmetatable({},{__mode="k"})
local REACH=260

local LOOKS={
	ball={V(.72,.72,.72),"32373f",Enum.PartType.Ball}, shovel={V(.5,.12,.7),"59616d"}, bolt={V(.12,.12,2.6),"8a5a34"},
	match={V(.07,.6,.07),"c99a62"}, clip={V(.5,.8,.35),"c9a24a"}, rocket={V(.36,.36,1.3),"c9402f"},
}
local function item(st,prop)
	local kind=prop and prop.kind
	if st.kind==kind then return end
	st.kind=kind
	if st.item then st.item:Destroy() st.item=nil end
	local look=kind and LOOKS[kind]
	if not look then return end
	local p=Instance.new("Part")
	p.Name,p.Size,p.Color="GunnerItem",look[1],Color3.fromHex(look[2])
	p.Shape,p.Material=look[3] or Enum.PartType.Block,Enum.Material.SmoothPlastic
	p.Anchored,p.CanCollide,p.CanQuery,p.CanTouch=true,false,false,false
	p.Parent=workspace
	st.item=p
end

local function release(m)
	local st=active[m]
	if not st then return end
	active[m]=nil
	item(st)
	if st.loop then st.loop:Destroy() end
	for _,j in st.rig.j do if j.m.Parent then j.m.Transform=CFrame.identity end end
end

local function body(m)
	local id=m:GetAttribute("GunnerId")
	if id then
		local p=Players:GetPlayerByUserId(id)
		return p and p.Character
	end
	return m:FindFirstChild("Gunner")
end

local function rigOf(char)
	local rig=rigs[char]
	if rig then
		for _,j in rig.j do if not j.m.Parent then rig=nil break end end
	end
	if not rig then
		rig=Rig.read(char)
		rigs[char]=rig
	end
	return rig
end

-- state(m): счётчики выстрела и перезарядки из GunEffects
function Pose.start(state)
	local list,scan={},0
	Run.PreSimulation:Connect(function(dt)
		local clock=os.clock()
		if clock>scan then
			scan=clock+.25
			table.clear(list)
			local raft=workspace:FindFirstChild("Raft")
			local eye=workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position
			if raft and eye then
				for _,m in raft:GetChildren() do
					if m:GetAttribute("GunId") and m:FindFirstChild("GunTurn") and m:FindFirstChild("GunAxis")
						and (m.GunAxis.Position-eye).Magnitude<REACH then table.insert(list,m) end
				end
			end
		end
		for m in active do if not table.find(list,m) or not m.Parent then release(m) end end
		for _,m in list do
			local char=m.Parent and body(m)
			local hrp=char and char:FindFirstChild("HumanoidRootPart")
			local head=char and char:FindFirstChild("Head")
			local hum=char and char:FindFirstChildOfClass("Humanoid")
			local rig=hrp and head and rigOf(char)
			if not rig or (hum and hum.Health<=0) then release(m) continue end
			local st=active[m]
			if st and st.rig~=rig then release(m) st=nil end
			if not st then
				st={rig=rig,soft=0,walk=0,char=char}
				active[m]=st
			end
			local d=Guns.byId[m:GetAttribute("GunId")]
			local s=state(m)
			local turn=m.GunTurn.CFrame*CF(0,0,.45)
			local aim=m.GunAxis.CFrame
			local _,yaw=m.PrimaryPart.CFrame:ToObjectSpace(turn):ToEulerAnglesYXZ()
			local speed=st.yaw and math.deg((yaw-st.yaw+math.pi)%(2*math.pi)-math.pi)/math.max(dt,1/240) or 0
			st.yaw=yaw
			st.walk+=(math.clamp(speed/70,-1,1)-st.walk)*(1-math.exp(-dt*12))
			st.soft+=((s and s.recoil or 0)-st.soft)*(1-math.exp(-dt*20))
			local goal,prop=Acts.goal(d,{
				age=s and s.age or 99,cycle=s and s.cycle or d.reload,hot=s and s.hot,
				kick=st.soft,clock=clock,walk=st.walk,fired=s and s.fired and clock-s.fired,
			},{aim=aim,turn=turn,head=head.CFrame,drop=turn:PointToObjectSpace(aim.Position).Y-3.22})
			goal.dt=dt
			local joints=Rig.solve(rig,hrp.CFrame,goal)
			for name,cf in joints do rig.j[name].m.Transform=cf end
			item(st,prop)
			if st.item then
				local hand=char:FindFirstChild((prop.hand=="R" and "Right" or "Left")..(rig.type=="R15" and "Hand" or " Arm"))
				if hand then st.item.CFrame=hand.CFrame*CF(0,rig.type=="R15" and -.25 or -1.1,-.35) end
			end
			-- Скрип поворотного круга: громче, чем быстрее ведёт
			local loud=math.min(1,math.abs(st.walk)*1.4)
			if loud>.06 and not st.loop then
				st.loop=Sounds.play("Common",d.seat and "turn_light" or "turn_heavy",m.GunTurn,1,true)
				st.base=st.loop and st.loop.Volume
			end
			if st.loop then
				st.loop.Volume=st.base*loud
				if loud<.02 then st.loop:Destroy() st.loop=nil end
			end
		end
	end)
end
return Pose
