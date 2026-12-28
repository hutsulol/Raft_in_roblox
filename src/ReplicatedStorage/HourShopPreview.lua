local RS = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Icons = require(RS:WaitForChild("ModelIcon"))
local Find = require(RS:WaitForChild("AssetFind"))
local D = require(RS:WaitForChild("SurvivorDefs"))
local Clips = require(RS:WaitForChild("CrewClips"))

local Preview = {}

local function disk(world, center, radius, thickness, color, alpha)
	local p = Instance.new("Part")
	p.Shape, p.Material = Enum.PartType.Cylinder, Enum.Material.SmoothPlastic
	p.Size = Vector3.new(thickness, radius*2, radius*2)
	p.CFrame = CFrame.new(center)*CFrame.Angles(0,0,math.pi/2)
	p.Color, p.Transparency, p.Anchored, p.CanCollide = color, alpha, true, false
	p.Parent = world
end

-- SurfaceGui Розы внутри ViewportFrame не рисуется. Проецируем её холст поверх головы.
local function faceLayer(src, head, vp)
	local face = src.Head:FindFirstChild("RoseFace")
	if not face then return end
	local layer = Instance.new("Frame")
	layer.BackgroundTransparency, layer.AnchorPoint = 1, Vector2.new(.5,.5)
	layer.Size, layer.ZIndex = UDim2.fromOffset(face.CanvasSize.X,face.CanvasSize.Y), vp.ZIndex+1
	local scale = Instance.new("UIScale",layer)
	for _, c in face:GetChildren() do
		if c:IsA("GuiObject") then c:Clone().Parent = layer end
	end
	layer.Parent = vp.Parent
	return function(camera, focal)
		local point = camera.CFrame:PointToObjectSpace(head.Position+head.CFrame.LookVector*head.Size.Z*.51)
		local k = focal / -point.Z
		layer.Position = UDim2.new(.5, point.X*k, .5, -point.Y*k)
		scale.Scale = head.Size.X*k/face.CanvasSize.X
	end
end

function Preview.show(parent, offer, entrance)
	local def = D.CATALOG[offer.id]
	local src
	if def then src = D.find(def.model)
	elseif offer.kind=="boat" then
		local skins=RS:FindFirstChild("AllyBoatVisuals")
		local skin=skins and skins:FindFirstChild(offer.id)
		if skin then
			src=Instance.new("Model")
			src.Name=offer.id
			skin:Clone().Parent=src
		end
	elseif offer.kind == "weapon" then src = Find.findPrefix(offer.id)
	elseif offer.id then src = Find.find(offer.id) end
	if not src then return end
	local vp = Icons.render(parent,src)
	if not vp then return end
	vp.ZIndex = entrance and 6 or 2
	vp.Ambient, vp.LightColor = Color3.fromRGB(155,175,210), Color3.fromRGB(255,239,213)
	local camera = vp.CurrentCamera
	camera.FieldOfView = 28
	local clone = vp:FindFirstChild(src.Name)
	if not clone then vp:Destroy() return end
	local world = Instance.new("WorldModel",vp)
	local model = Instance.new("Model",world)
	clone.Parent = model
	local anim, face
	local front = Vector3.new(.6,0,1).Unit
	if def then
		local root = clone:FindFirstChild("HumanoidRootPart")
		if not root or not clone:FindFirstChild("Head") then vp:Destroy() return end
		for _, d in clone:GetDescendants() do
			if d:IsA("Tool") or d.Name == "WorkProps" or d.Name == "WorkScene" or d:IsA("Animator") then
				d:Destroy()
			elseif d:IsA("BasePart") then d.Anchored = d == root end
		end
		if def.hdFace then
			local decal = clone.Head:FindFirstChildOfClass("Decal")
			if decal then decal.Transparency = 0 end
		end
		if def.retarget then clone:SetAttribute("RigRetarget","R6") end
		face = faceLayer(src,clone.Head,vp)
		front = (root.CFrame.LookVector*Vector3.new(1,0,1)).Unit
		anim = Clips.attach(clone)
		anim:play(entrance and "RebelWalk" or "RebelIdle")
	end
	local cf, size = model:GetBoundingBox()
	local width = math.sqrt(size.X^2+size.Z^2)
	local radius = math.max(width*.55, size.Y*.46)
	local foot = cf.Position - Vector3.yAxis*(size.Y*.5)
	local blue = Color3.fromHex("1C4F8F")
	disk(world,foot-Vector3.yAxis*radius*.05,radius,radius*.095,blue,0)
	disk(world,foot,radius,.015,Color3.fromHex("A9D6F7"),0)
	for i=1,5 do
		disk(world,foot+Vector3.yAxis*(.008+i*.002),radius*(.86-.089*i),.01,blue,.83)
	end
	local t, connection = 0
	local start = model:GetPivot()
	connection = Run.PreSimulation:Connect(function(dt)
		if not vp.Parent then connection:Disconnect() return end
		t += dt
		local view = vp.AbsoluteSize
		if view.X < 1 or view.Y < 1 then return end
		local left = entrance and math.max(0,1-t/.85) or 0
		if anim then
			if entrance then
				model:PivotTo(start-front*size.Y*.65*left)
				if left == 0 then anim:play("RebelIdle") end
			end
			anim:step(dt)
		end
		local angle = def and math.sin(t*.65)*.34 or t*.38
		local tilt = def and .13 or math.clamp(.29*width/size.Y,.24,.68)
		local dir = (CFrame.Angles(0,angle,0)*front + Vector3.yAxis*tilt).Unit
		local focal = view.Y*.5/math.tan(math.rad(14))
		local span = math.max(size.Y+radius*tilt*1.35, 2.25*radius*view.Y/view.X)
		local dist = focal*span*1.07/view.Y + radius*.55
		local center = cf.Position-Vector3.yAxis*radius*.04
		camera.CFrame = CFrame.lookAt(center+dir*dist,center)
		vp.LightDirection = (camera.CFrame.RightVector*.45+camera.CFrame.LookVector-Vector3.yAxis*.85).Unit
		if face then face(camera,focal) end
	end)
	vp.Destroying:Once(function() connection:Disconnect() end)
	return function() if anim then anim:once("RebelHail") end end
end

return Preview
