-- Только для временного Script в ServerScriptService. Подробности в out/HANDOFF.md.
if not game:GetService("RunService"):IsStudio() then return end
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local Defs = require(RS:WaitForChild("ArmDefs"))
local Factory = require(SSS:WaitForChild("ArmTool"))
local C,V = CFrame.new,Vector3.new
local shelf
local running = false
local function playerOrFirst(player)
	return assert(player or Players:GetPlayers()[1],"Запустите Play с персонажем R15 или R6")
end

local function stand(player)
	local c = player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	assert(hum and hum.Health>0 and (hum.RigType==Enum.HumanoidRigType.R6 or hum.RigType==Enum.HumanoidRigType.R15),"Нужен живой R15 или R6")
	return c,hum,c:WaitForChild("HumanoidRootPart",3)
end

local function onDeck(root)
	local raft = assert(workspace:FindFirstChild("Raft"),"Нет workspace.Raft")
	local params = RaycastParams.new()
	params.FilterType,params.FilterDescendantsInstances = Enum.RaycastFilterType.Include,{raft}
	params.RespectCanCollide = true
	local hit = workspace:Raycast(root.Position,-Vector3.yAxis*10,params)
	assert(hit and hit.Normal.Y>.65,"Встаньте на палубу плота")
	local forward = root.CFrame.LookVector*V(1,0,1)
	return hit.Instance,CFrame.lookAt(hit.Position,hit.Position+forward.Unit)
end

local function attach(part,base)
	part.Anchored,part.Massless,part.CanCollide,part.CanTouch = false,true,false,false
	local w = Instance.new("WeldConstraint")
	w.Part0,w.Part1,w.Parent = base,part,part
end

function _G.ArmsShow(player)
	assert(Defs.studio,"До Play включите StudioPreview у ArmDefs")
	local _,_,root = stand(playerOrFirst(player))
	local deck,cf = onDeck(root)
	if shelf then shelf:Destroy() end
	shelf = Instance.new("Folder")
	shelf.Name,shelf.Parent = "ArmsCheck",workspace
	local function board(name,at,size,mat,tint)
		local p = Instance.new("Part")
		p.Name,p.Size,p.CFrame,p.Material,p.Color = name,size,cf*at,mat,Color3.fromRGB(table.unpack(tint))
		p.CanQuery,p.Parent = true,shelf
		attach(p,deck)
		return p
	end
	local wood = Enum.Material.WoodPlanks
	local rack = board("Стойка",C(0,2.4,4.2),V(14.5,4.8,.24),wood,{76,52,40})
	for i,id in Defs.order do
		local data = Factory.model(id)
		if not data then warn("[Arms] FAIL "..id.." — не хватает меша или метки") continue end
		local copy = RS.TideArsenal[id]:Clone()
		copy:PivotTo(cf*C((i-6)*1.23,1.35,3.54)*CFrame.Angles(math.rad(79),0,0))
		local body = copy:FindFirstChild("Body",true)
		if not (body and body:IsA("BasePart")) then body = copy:FindFirstChildWhichIsA("BasePart",true) end
		for _,p in copy:GetDescendants() do
			if p:IsA("BasePart") then p.CanQuery=false attach(p,rack) end
		end
		local prompt=Instance.new("ProximityPrompt")
		prompt.ObjectText,prompt.ActionText,prompt.MaxActivationDistance = Defs.byId[id].title,"Взять",8
		prompt.RequiresLineOfSight,prompt.Parent = false,body
		prompt.Triggered:Connect(function(owner)
			local char,hum,hrp=stand(owner)
			if (body.Position-hrp.Position).Magnitude>10 then return end
			local bag = owner:FindFirstChildOfClass("Backpack")
			local tool = bag:FindFirstChild(Defs.byId[id].title) or char:FindFirstChild(Defs.byId[id].title)
			if not tool then tool=Factory.create(id) tool.Parent=bag end
			if tool:GetAttribute("ArmId")==id then hum:EquipTool(tool) end
		end)
		copy.Parent=shelf
	end
	for i,entry in {
		{"Дерево",wood,{149,91,54}},{"Песок",Enum.Material.Sand,{225,190,126}},
		{"Вода",Enum.Material.Glass,{54,169,221}},{"Металл",Enum.Material.DiamondPlate,{135,156,174}},
	} do
		local panel = board(entry[1],C((i-2.5)*4,3.65,-19),V(3.2,4.6,.24),entry[2],entry[3])
		if i==3 then panel:SetAttribute("ArmWater",true) end
	end
	print("[Arms] Стойка за спиной. Впереди дерево, песок, имитация воды и металл. Запуск проверки — _G.ArmsTest()")
end

function _G.ArmsTest(player)
	assert(not running and Defs.studio,"Проверьте StudioPreview или дождитесь конца прогона")
	local owner = playerOrFirst(player)
	local _,hum,root = stand(owner)
	local invoke = assert(SSS:WaitForChild("Arms"):WaitForChild("ArmCheck",4),"Не запущен Arms.server")
	local bag = owner:FindFirstChildOfClass("Backpack")
	running = true
	local passed = 0
	for i,id in Defs.order do
		local tools = {}
		local ok,reason = pcall(function()
			local d = Defs.byId[id]
			local function give(name)
				local t = assert(Factory.create(name),"Модель или метки "..name)
				table.insert(tools,t)
				t:SetAttribute("ArmCheckOnly",true)
				t.Name = "Проба "..name
				t.Parent = bag
				return t
			end
			local t = give(id)
			local swap = give(id)
			local function equip(tool)
				hum:EquipTool(tool)
				task.wait(.13)
				return assert(tool:GetAttribute("ArmEpoch"),"Нет надевания")
			end
			local epoch = equip(t)
			local function cmd(action)
				local aim = root.CFrame:VectorToWorldSpace(V(((i-1)%4-1.5)*4,0,-19).Unit)
				return invoke:Invoke(owner,t,epoch,action,action=="fire" and aim or nil)
			end
			local function check(m,r)
				assert(t.Configs.Ammo.Value==m and t.Configs.ReserveAmmo.Value==r,"Не совпал боезапас")
			end
			for n=d.size-1,0,-1 do
				assert(cmd("fire")=="fire","Отклонён выстрел")
				check(n,d.reserve)
				task.wait(1/d.rate+.015)
			end
			assert(cmd("fire")=="click","Нет щелчка")
			task.wait(.28)
			assert(cmd("reload")=="reload")
			task.wait(.24)
			assert(cmd("cancel")=="cancel")
			check(0,d.reserve)
			task.wait(.08)
			assert(cmd("reload")=="reload")
			task.wait(.2)
			equip(swap)
			assert(not cmd("fire"),"Выстрел уже снятым оружием")
			epoch=equip(t)
			assert(not t:GetAttribute("ArmReload"),"Продолжение после смены")
			check(0,d.reserve)
			if id=="Rem" then
				assert(cmd("reload")=="reload")
				task.wait(d.timings.enter+d.timings.shell+.09)
				assert(cmd("fire")=="fire")
				check(0,d.reserve-1)
				task.wait(1/d.rate+.05)
			end
			assert(cmd("reload")=="reload")
			task.wait(d.reload+.18)
			check(d.size,d.reserve-d.size-(id=="Rem" and 1 or 0))
		end)
		for _,tool in tools do tool:Destroy() end
		if ok then passed+=1 print("[Arms] PASS "..id) else warn("[Arms] FAIL "..id.." "..tostring(reason)) end
	end
	running = false
	print(("[Arms] PASS %d/11"):format(passed))
end
