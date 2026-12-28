local V, CF, rgb = Vector3.new, CFrame.new, Color3.fromRGB
local wood, metal = Enum.Material.Wood, Enum.Material.Metal
local oak, dark, iron, brass = rgb(143,84,47), rgb(73,44,33), rgb(50,56,59), rgb(226,162,69)
local cream, red, sea = rgb(238,216,167), rgb(163,55,43), rgb(48,116,117)
local paint = {sea, rgb(182,116,51), red}
local steel = {rgb(67,91,92), rgb(89,98,78), rgb(99,80,74)}

-- Корпус и подвижные фасады разделены. Шарнир движется вокруг кромки,
-- поэтому ручка и филёнка не расходятся даже в середине поворота.
return function(model, origin, kind, def, variant, opened, template)
	local w, h, d = def.w, def.h, def.d
	local armor = kind == "Arms"
	local color = (armor and steel or paint)[variant]
	local material = armor and metal or wood
	local frame = armor and iron or dark
	local joints = {}
	local function part(name, x, y, z, width, height, depth, tint, mat, mover, rotation)
		local p = Instance.new("Part")
		p.Name, p.Size = name, V(width,height,depth)
		p.CFrame = origin * CF(x,y,z) * (rotation or CFrame.identity)
		p.Color, p.Material = tint, mat or material
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Anchored, p.CanTouch, p.CanCollide = true, false, false
		p.CanQuery = false
		if mover then mover(p) end
		p.Parent = model
		return p
	end
	local box = part("Body",0,h/2,0,w,h,d,frame)
	box.Transparency, box.CanCollide, box.CanQuery = 1, true, true
	model.PrimaryPart = box

	local function group(pivot, delta)
		local root
		return function(p)
			p.Anchored, p.Massless = false, true
			if root then
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1, weld.Parent = root, p, root
			else
				root = p
				local joint = Instance.new("Motor6D")
				joint.Part0, joint.Part1 = box, p
				joint.C0 = box.CFrame:ToObjectSpace(origin*pivot)
				joint.C1 = p.CFrame:ToObjectSpace(origin*pivot)
				joints[joint] = joint.C0*delta
				if opened then joint.C0 = joints[joint] end
				joint.Parent = box
			end
		end
	end
	if kind == "Cache" then
		-- У сундука отмели фасад направлен по локальной -Z корпуса.
		local body = template:FindFirstChild("Chest_Body",true)
		local hinge = template:FindFirstChild("LidPivot",true)
		local scale = w/body.Size.X
		local base = CF(0,body.Size.Y*scale/2,0)*CFrame.Angles(0,math.pi,0)
		local function relative(p)
			local rel = body.CFrame:ToObjectSpace(p.CFrame)
			return base * (CF(rel.Position*scale)*rel.Rotation)
		end
		local lid = group(CF(relative(hinge).Position),CFrame.Angles(math.rad(-78),0,0))
		for _, name in {"Chest_Body","Chest_Lid","Chest_Emblem"} do
			local p = template:FindFirstChild(name,true):Clone()
			for _, child in p:GetChildren() do
				if not child:IsA("SurfaceAppearance") then child:Destroy() end
			end
			p.Size, p.CFrame = p.Size*scale, origin*relative(p)
			p.Transparency, p.Anchored = 0, true
			p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
			if name == "Chest_Lid" then lid(p) end
			p.Parent = model
		end
		return box, joints, 0.9
	end

	local low = kind == "Box" or kind == "Locker"
	local doors = armor or kind == "Kitchen" or kind == "Wardrobe"
	local cap = kind == "Kitchen" and cream or (armor and color or oak)
	part("Back",0,h/2,-d/2+.065,w-.12,h-.12,.13,frame)
	part("Top",0,h-.08,0,w,.16,d,cap)
	part("Plinth",0,.1,0,w-.08,.2,d-.08,frame)
	for _, s in {-1,1} do
		part("Side",s*(w/2-.11),h/2,0,.17,h-.24,d-.06,color)
		part("Foot",s*(w/2-.18),.13,0,.26,.26,d-.13,frame)
	end
	local function bottle(x,y,z,tint)
		part("Bottle",x,y+.22,z,.32,.44,.32,tint,Enum.Material.SmoothPlastic)
		part("Neck",x,y+.53,z,.16,.18,.16,tint,Enum.Material.SmoothPlastic)
		part("Cork",x,y+.65,z,.14,.08,.14,oak,wood)
	end
	local function book(x,y,z,tint)
		local angle = CFrame.Angles(0,.18,0)
		part("Cover",x,y+.035,z,.83,.07,.53,tint,wood,nil,angle)
		part("Pages",x,y+.12,z,.78,.1,.49,cream,wood,nil,angle)
		part("Cover",x,y+.2,z,.83,.06,.53,tint,wood,nil,angle)
	end
	local lootY
	if doors then
		lootY = h*.54
		part("Shelf",0,lootY-.06,0,w-.33,.12,d-.32,frame)
		part("Shelf",0,h*.27,0,w-.33,.1,d-.32,frame)
		local width = (w-.46)/2
		for _, s in {-1,1} do
			local x, z = s*(width/2+.02), d/2-.09
			local swing = group(CF(s*(width+.02),0,z),CFrame.Angles(0,s*math.rad(86),0))
			part("Door",x,h/2,z,width,h-.45,.13,color,nil,swing)
			part("Panel",x,h/2,z+.076,width-.21,h-.78,.04,armor and frame or oak,nil,swing)
			if armor then
				for i=1,3 do part("Vent",x,h-.55-i*.14,z+.11,width-.33,.065,.035,color,metal,swing) end
			else
				part("Inset",x,h/2,z+.11,width-.31,h-.9,.04,color,nil,swing)
			end
			part("Handle",s*.23,h*.5,z+.19,.12,.48,.12,brass,metal,swing)
			for _, y in {.48,h-.48} do
				part("Hinge",s*(w/2-.21),y,z+.09,.29,.15,.07,iron,metal,swing)
			end
		end
	else
		local count = kind == "Dresser" and 3 or (kind == "Night" and 2 or 1)
		local dh = kind == "Shelf" and .85 or (h-.36)/count
		for i=1,count do
			local y = .2 + (i-.5)*dh
			local z = d/2-.12 + (i==count and .09 or 0)
			local slide = group(CF(0,y,z),CF(0,0,(i==count and .54 or .24)*d))
			part("Drawer",0,y,z,w-.46,dh-.055,.14,color,nil,slide)
			part("Bottom",0,y-dh/2+.09,z-d*.41,w-.49,.1,d*.77,oak,wood,slide)
			for _, s in {-1,1} do
				part("Runner",s*(w/2-.31),y-.02,z-d*.41,.1,dh-.18,d*.73,oak,wood,slide)
			end
			part("Plate",0,y,z+.09,.62,.23,.05,iron,metal,slide)
			part("Pull",0,y,z+.17,.39,.11,.14,brass,metal,slide)
			lootY = y+.1
		end
		if kind == "Shelf" then
			for i=1,2 do
				local y = 1.17+(i-1)*1.38
				part("Shelf",0,y-.07,0,w-.35,.14,d-.09,oak)
				bottle(-.82,y,0,i==1 and sea or red)
				bottle(-.35,y,0,cream)
				if i==1 then book(.61,y,0,red) else bottle(.63,y,0,brass) end
			end
		end
	end
	if low then
		for _, s in {-1,1} do
			part("Strap",s*w*.34,h+.025,0,.15,.05,d,iron,metal)
			part("Rivet",s*w*.34,h+.065,d*.34,.09,.04,.09,brass,metal)
		end
	elseif kind == "Kitchen" or (variant == 1 and kind ~= "Shelf") then
		bottle(-w*.26,h,-.1,sea)
		bottle(-w*.1,h,.13,cream)
	else
		book(w*.18,h,0,red)
	end
	part("Chip",-w*.29,h-.08,d/2+.012,.27,.055,.03,cream)
	part("Chip",-w*.22,h-.12,d/2+.013,.11,.04,.03,frame)
	return box, joints, lootY
end
