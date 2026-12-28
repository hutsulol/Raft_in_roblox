-- Только для автономного полигона. Нет сохранений, покупок и выдачи в основной игре.
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
assert(Run:IsStudio(),"Полигон доступен только в Studio")
local Guns=require(RS.GunDefs)
local Pool=require(RS.RewardRollPool)
local Shots=require(script.Parent.GunShots)
local Raider=require(RS.RaiderCombat)
local Control=require(script.Parent.CannonMountControl)
local Test=require(script.Parent.RangeTest)
local command,raft=RS.RangeCommand,workspace.Raft
local auto=workspace:GetAttribute("AutoTest")==true
local player,gun,stats,definition
local boatA,boatB,pirate=workspace.BoatA,workspace.BoatB,workspace.Pirate_Target
local V=Vector3.new

local function hpLabel(m,name)
	local gui=Instance.new("BillboardGui")
	gui.Size,gui.StudsOffset,gui.AlwaysOnTop=UDim2.fromOffset(168,30),V(0,8,0),true
	gui.Parent=m.PrimaryPart
	local text=Instance.new("TextLabel")
	text.Size,text.BackgroundColor3,text.BackgroundTransparency=UDim2.fromScale(1,1),Color3.fromHex("102338"),.14
	text.TextColor3,text.Font,text.TextSize=Color3.fromHex("ffdf84"),Enum.Font.GothamBold,16
	text.Parent=gui
	return function(hp) text.Text=name.."  "..math.round(hp).." HP" end
end
local function record(key,amount)
	if not stats then return end
	stats.damage+=amount
	stats.targets[key]=true
	if definition.burn and math.abs(amount-definition.burn)<.001 then
		stats.burns+=1
	else
		stats.hits+=1
	end
end
local function boat(m,key,name)
	local display=hpLabel(m,name)
	local b={folder=m,hp=100000}
	display(b.hp)
	function b:hullHit(_,mult)
		local damage=mult*100
		self.hp-=damage
		display(self.hp)
		record(key,damage)
	end
	Raider.registerHull(b)
	local start,phase=m:GetPivot(),0
	Run.Heartbeat:Connect(function(dt)
		local speed=m:GetAttribute("GunSpeed") or 1
		if stats and m==boatA then
			if speed==0 then stats.freeze=true end
			if speed==definition.slow then stats.slow=true end
		end
		phase+=dt*speed
		m:PivotTo(start+V(2*math.sin(phase*.7),.12*math.sin(phase*2),0))
	end)
end
boat(boatA,"A","Катер 1")
boat(boatB,"B","Катер 2")
local showHP=hpLabel(pirate,"Пират")
local previous=pirate.Humanoid.Health
showHP(previous)
pirate.Humanoid.HealthChanged:Connect(function(hp)
	if hp<previous then record("pirate",previous-hp) end
	previous=hp
	showHP(hp)
end)
-- Цели зарегистрированы как корпуса RaiderCombat, пират получает Humanoid:TakeDamage.
Shots.bind(function() return nil end,function() error("Неизвестный корабль") end)
Control.start(RS.CannonControl)
local launch=Shots.launch
function Shots.launch(m,d,p,...)
	if stats and m==gun and p==player then stats.shots+=1 end
	return launch(m,d,p,...)
end
raft.ChildAdded:Connect(function(m)
	if not auto and m:GetAttribute("GunId") then Control.register(m) end
end)
_G.SpendPirate=function(p,price)
	local balance=p:GetAttribute("Pirate") or 0
	if balance<price then return false end
	p:SetAttribute("Pirate",balance-price)
	return true
end

-- Входящие ядра существуют до перехвата либо до пересечения линии плота.
local incoming,delayLeft={},0
Run.Heartbeat:Connect(function(dt)
	if not auto or (stats and definition.effect=="aa") then
		delayLeft-=dt
		if delayLeft<=0 then
			delayLeft=.65
			local p=Instance.new("Part")
			p.Name,p.Shape,p.Size="Incoming",Enum.PartType.Ball,V(1.3,1.3,1.3)
			p.Anchored,p.CanCollide,p.Material=true,false,Enum.Material.Neon
			p.Position,p.Color,p.Parent=V(0,9,-50),Color3.fromHex("ff5935"),workspace
			incoming[p],Shots.shells[p]=true,true
		end
	end
	for p in incoming do
		if not p.Parent then
			if stats then stats.intercepts+=1 stats.hits+=1 end
		elseif p.Position.Z < -12 then
			p.Position+=V(0,0,13*dt)
			continue
		else p:Destroy() end
		incoming[p],Shots.shells[p]=nil,nil
	end
end)

local function waitFor(label,f,timeout)
	local untilTime=os.clock()+(timeout or 5)
	repeat
		local value=f()
		if value then return value end
		task.wait()
	until os.clock()>untilTime
	error("Таймаут: "..label)
end
local function mounted()
	for _,m in raft:GetChildren() do if m:GetAttribute("GunId") then return m end end
end
local function equipped()
	return player.Character:FindFirstChild(definition.model)
end
local function inBag()
	return player.Backpack:FindFirstChild(definition.model)
end
local io={report=print,settle=task.wait}
function io.prepare(id,s)
	definition,stats=Guns.byId[id],s
	player.Character:PivotTo(CFrame.new(0,4,-4))
	task.wait(.25)
end
function io.roll(rng)
	local id=_G.RollRewardCrate(player,2,rng)
	RS.OpenWeaponCrate:FireClient(player,2,id)
	return id
end
function io.equip(id)
	local tool=waitFor("выдача "..id,inBag,12)
	assert(tool.TextureId==definition.icon,"иконка")
	player.Character.Humanoid:EquipTool(tool)
	waitFor("экипировка",equipped)
	task.wait(.25)
end
local received=0
RS.CupAction.OnServerEvent:Connect(function(p,action)
	if p==player and action=="placeBuilding" then received+=1 end
end)
function io.reject(cell)
	local before=received
	command:FireClient(player,cell,definition.model)
	waitFor(cell,function() return received>before end)
	task.wait(.1)
	assert(equipped() and not mounted(),"принята неверная клетка "..cell)
end
function io.place()
	command:FireClient(player,"edge",definition.model)
	gun=waitFor("край",mounted)
	assert(not equipped() and gun:GetAttribute("GunId")==definition.model and gun:FindFirstChild("Weapon"))
	assert((gun.PrimaryPart.Position-V(0,.5,-10)).Magnitude<.1,"положение")
end
function io.enter()
	command:FireClient(player,"check",definition.model)
	waitFor("репликация пушки",function() return stats.replicated end)
	Control.register(gun)
	Control.enter(gun,player)
	assert(gun:GetAttribute("GunBusy"),"пост")
	command:FireClient(player,"aim",gun)
	task.wait(.65)
end
function io.fire(seconds)
	command:FireClient(player,"fire",gun)
	waitFor("спуск",function() return stats.start end)
	task.wait(math.max(0,stats.start+seconds-os.clock()))
end
RS.CannonControl.OnServerEvent:Connect(function(p,action,_,_,held)
	if stats and player==p and action=="gunAim" and held and not stats.start then stats.start=os.clock() end
end)
function io.leave()
	assert(gun:GetAttribute("GunBusy"),"потеря управления")
	command:FireClient(player,"leave")
	waitFor("выход",function() return not gun:GetAttribute("GunBusy") end)
end
function io.pickup()
	task.wait(.16)
	command:FireClient(player,"pickup",gun)
	waitFor("подбор",function() return not gun.Parent and inBag() end)
end
function io.cleanup()
	stats=nil
	local m=mounted()
	if m then m:Destroy() end
	local tool=inBag() or equipped()
	if tool then tool:Destroy() end
	gun=nil
	task.wait(.35)
end

local function setup(p)
	p:SetAttribute("RaftSaveApplied",true)
	p:SetAttribute("Pirate",100000)
	for _,id in Guns.order do
		p:SetAttribute("WUnlock_"..id,1)
		p:SetAttribute("Donate_"..id,true)
	end
end
command.OnServerEvent:Connect(function(p,action,id)
	if auto and p==player and stats and action=="replicated" and id==definition.model then
		stats.replicated=true
	elseif action=="ready" then
		setup(p)
		if auto and not player then
			player=p
			waitFor("системы",function() return _G.RollRewardCrate and _G.GiveGun and p.Character and p.Character.PrimaryPart end)
			task.wait(1)
			Test.run(Guns,Pool,p,io)
		end
	elseif not auto and p:GetAttribute("RaftSaveApplied") then
		if action=="roll" then
			RS.OpenWeaponCrate:FireClient(p,2,_G.RollRewardCrate(p,2))
		elseif action=="give" and Guns.byId[id] then
			_G.GiveGun(id,p)
			local hum=p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			local tool=p.Backpack:FindFirstChild(id)
			if hum and tool and not p:GetAttribute("_CannonControl") then hum:EquipTool(tool) end
			RS.RewardReveal:FireClient(p,{itemName=id})
		end
	end
end)
RS:SetAttribute("RangeReady",true)
