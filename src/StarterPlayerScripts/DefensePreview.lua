-- Снимок объёмной модели из тех же групп, что и у живого борта.
local RS=game:GetService("ReplicatedStorage")
local Guns=require(RS.GunDefs)
local D=Guns.defense
local Mount=require(RS.GunMount)
local Defs=require(RS.AllyBoatDefs)
local skins=RS:WaitForChild("AllyBoatVisuals")

local function weapon(id)
	local m=Mount.make(Guns.byId[id],0,true)
	m.Nest:Destroy()
	return m
end

local function boat(id,item)
	local m=Instance.new("Model")
	local skin=skins[id]:Clone()
	skin.Parent=m
	for _,p in skin:GetChildren() do
		local i=tonumber((p:GetAttribute("Group") or ""):match("^Pedestal(%d)$"))
		if i and not D.pedestal(item.guns[Defs.slots[i]]) then p:Destroy() end
	end
	for key,gun in item.guns do
		local mark=skin:GetAttribute(key)
		if not mark then continue end
		local g=weapon(gun)
		g:ScaleTo(Defs.scale)
		g:PivotTo(D.marker(mark,gun)*CFrame.new(Vector3.new(0,-.685,.45)*Defs.scale))
		g.Parent=m
	end
	return m
end

return function(parent,x,y,w,h,id,item)
	local v=Instance.new("ViewportFrame")
	v.BackgroundTransparency=1
	v.Position,v.Size=UDim2.fromOffset(x,y),UDim2.fromOffset(w,h)
	v.Ambient,v.LightColor=Color3.fromRGB(178,184,199),Color3.fromRGB(255,244,218)
	v.LightDirection=Vector3.new(-.6,-1,.4)
	local m=item and boat(id,item) or weapon(id)
	m.Parent=v
	local center,size=m:GetBoundingBox()
	local cam=Instance.new("Camera")
	cam.FieldOfView=24
	local eye=item and Vector3.new(1,.54,.62) or Vector3.new(1,.5,-.88)
	local aim=CFrame.lookAt(center.Position+eye,center.Position).Rotation
	local distance=0
	for _,p in m:GetDescendants() do
		if not p:IsA("BasePart") or p.Transparency==1 then continue end
		local cf=aim:ToObjectSpace(p.CFrame-center.Position)
		for a=-1,1,2 do for b=-1,1,2 do for c=-1,1,2 do
			local pt=cf*(p.Size*Vector3.new(a,b,c)*.5)
			distance=math.max(distance,pt.Z+math.max(math.abs(pt.Y),math.abs(pt.X)*h/w)/math.tan(math.rad(12)))
		end end end
	end
	cam.CFrame=CFrame.new(center.Position)*aim*CFrame.new(0,0,distance*1.04)
	cam.Parent,v.CurrentCamera,v.Parent=v,cam,parent
	return v
end
