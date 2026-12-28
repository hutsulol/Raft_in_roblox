-- Снять материалы и поставить заказ нужно в одном такте. Ресурсы те же, что у InventoryCrafting.
local Workshop={}
local D=require(game:GetService("ReplicatedStorage").DefenseDefs)

local function water(raft)
	local total,sources=0,{}
	for _,m in raft:GetChildren() do
		if m:GetAttribute("WaterType")=="fresh" and (m:GetAttribute("WaterLevel") or 0)>0 then
			total+=m:GetAttribute("WaterLevel")
			table.insert(sources,m)
		end
	end
	return total,sources
end

function Workshop.inventory(p,raft,s)
	local inv=table.clone(_G.GetInventory(p))
	for _,key in {"Clay","Sand"} do
		if _G.GetBagUnitsFor then inv[key]=(inv[key] or 0)+_G.GetBagUnitsFor(p,key) end
	end
	for _,key in D.parts do inv[key]=s.parts[key] end
	inv.Water=water(raft)
	return inv
end

function Workshop.pay(p,raft,s,cost)
	local inv=Workshop.inventory(p,raft,s)
	for key,n in cost do if not ((inv[key] or 0)>=n) then return false end end
	-- Сначала проверяем фактическое списание. При отказе возвращаем уже снятые материалы.
	local paid,bags={},{}
	for key,n in cost do
		if s.parts[key] or key=="Water" then continue end
		if (key=="Sand" or key=="Clay") and _G.RemoveBagUnits then
			bags[key]=_G.RemoveBagUnits(p,key,n)
			n-=bags[key]
		end
		if n>0 then
			paid[key]=_G.RemoveResourceFromInventory(p,key,n)
			if paid[key]~=n then
				for k,v in paid do if v>0 then _G.AddResourceToInventory(p,k,v) end end
				for k,v in bags do if v>0 then _G.AddToBag(p,k,v*5) end end
				return false
			end
		end
	end
	for key,n in cost do
		if s.parts[key] then
			s.parts[key]-=n
		elseif key=="Water" then
			local _,sources=water(raft)
			for _,m in sources do
				local level=m:GetAttribute("WaterLevel")
				local take=math.min(n,level)
				m:SetAttribute("WaterLevel",level-take)
				if take==level then m:SetAttribute("WaterType","none") end
				if _G.RefreshPurifier then task.defer(_G.RefreshPurifier,m) end
				n-=take
				if n==0 then break end
			end
		end
	end
	if _G.SendInventory then task.defer(_G.SendInventory,p) end
	return true
end

function Workshop.make(cf)
	local m=Instance.new("Model")
	m.Name="DefenseWorkshop"
	m:SetAttribute("NoSave",true)
	m:SetAttribute("NoRaftWeld",true)
	local function block(key,size,x,y,z,color)
		local p=Instance.new("Part")
		p.Name,p.Size,p.CFrame=key,size,cf*CFrame.new(x,y,z)
		p.Color,p.Material=Color3.fromHex(color),Enum.Material.WoodPlanks
		p.Anchored,p.CanCollide,p.CanTouch,p.Massless=true,false,false,true
		p.Parent=m
		return p
	end
	local floor=block("Base",Vector3.new(8,.2,8),0,.1,0,"9a623b")
	m.PrimaryPart=floor
	for _,x in {-3.65,3.65} do
		for _,z in {-3.65,3.65} do block("Post",Vector3.new(.34,5.6,.34),x,3,z,"6c402b") end
	end
	block("Roof",Vector3.new(8,.35,8),0,5.825,0,"1f6685")
	block("Bench",Vector3.new(6,2.4,2.5),0,1.4,-1.7,"ab703e")
	block("Vise",Vector3.new(1.7,.7,.9),1,2.95,-1.8,"354759").Material=Enum.Material.Metal
	for key,pos in {Master=Vector3.new(0,.1,1),Output=Vector3.new(-2,2.5,-1.7),Progress=Vector3.new(0,6.6,0)} do
		local a=Instance.new("Attachment")
		a.Name,a.Position,a.Parent=key,pos,floor
	end
	local sign=Instance.new("BillboardGui")
	sign.Size,sign.MaxDistance,sign.Parent=UDim2.fromOffset(230,44),55,floor.Progress
	local label=Instance.new("TextLabel")
	label.Name,label.Size,label.BackgroundTransparency="Status",UDim2.fromScale(1,1),.2
	label.BackgroundColor3,label.TextColor3=Color3.fromHex("143A6B"),Color3.fromHex("FFD95A")
	label.Font,label.TextSize,label.TextWrapped,label.Parent=Enum.Font.GothamBold,15,true,sign
	return m
end

function Workshop.entrance(building,callback)
	local prompt=Instance.new("ProximityPrompt")
	prompt.Name,prompt.ActionText,prompt.ObjectText="DefensePrompt","Оборона","Арсенал"
	prompt.RequiresLineOfSight,prompt.MaxActivationDistance=false,4
	prompt.Triggered:Connect(callback)
	prompt.Parent=building.Base.Master
end

function Workshop.inside(building,position)
	local p=building.Base.CFrame:PointToObjectSpace(position)
	return math.abs(p.X)<=4 and math.abs(p.Z)<=4 and p.Y>=0 and p.Y<=6
end

-- До стройки на свободной доске видна только подсказка о цене.
function Workshop.offer(raft,cell,callback)
	local a=Instance.new("Attachment")
	a.Name,a.Parent="ArsenalSite",raft.PrimaryPart
	a.WorldPosition=cell.pos+Vector3.yAxis
	local p=Instance.new("ProximityPrompt")
	p.ActionText,p.ObjectText="Построить арсенал","6 досок · 1 слиток"
	p.HoldDuration,p.MaxActivationDistance,p.RequiresLineOfSight=1,9,false
	p.Triggered:Connect(callback)
	p.Parent=a
	return a
end

function Workshop.attach(m,raft)
	for _,p in m:GetChildren() do
		local w=Instance.new("WeldConstraint")
		w.Part0,w.Part1,w.Parent=raft.PrimaryPart,p,p
		p.Anchored=false
	end
	m.Parent=raft
end
return Workshop
