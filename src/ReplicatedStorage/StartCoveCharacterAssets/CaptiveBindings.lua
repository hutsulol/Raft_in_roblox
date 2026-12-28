-- The arm meshes include iron cuffs and dangling chain links. Fit each winding
-- in its own cuff space, then lace the two exposed edges together.
local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local V, PI = Vector3.new, math.pi
local Binding = {}
Binding.__index = Binding

local function wrist(tube, detail)
	local function edge(x)
		return math.sign(x)*math.abs(x)^0.24
	end
	for k=-1,1 do
		tube(function(u)
			local t = u*2*PI
			return V(0.536*edge(math.cos(t)), 0.121*k + 0.013*math.sin(t), 0.525*edge(math.sin(t)))
		end, detail and 60 or 16, 0.064, true)
	end
end

local function joiningKnot(tube, detail)
	for k=-1,1 do
		tube(function(u)
			local t = u*2*PI
			return V(k*0.1 + 0.044*math.sin(t),0.171*math.sin(t),0.094*math.cos(t))
		end, detail and 24 or 10, 0.058, true)
	end
	tube(function(u)
		local t = u*2*PI
		return V(0.176*math.sin(t),0.103*math.sin(2*t),-0.13-0.042*math.cos(t))
	end, detail and 36 or 16, 0.056, true)
	for side=-1,1,2 do
		tube(function(u)
			return V(side*(0.081+0.129*u),-0.075-(0.27+0.07*side)*u,-0.151+0.03*u-0.06*math.sin(PI*u))
		end, detail and 12 or 5, 0.049, false)
	end
end

local function ankles(tube, detail)
	local function rounded(x)
		return math.sign(x) * math.abs(x)^0.58
	end
	-- Three turns. The slight diagonal keeps the rope from reading as a cuff.
	for k = -1, 1 do
		tube(function(u)
			local t = u*2*PI
			local x = rounded(math.cos(t))
			return V(1.09*x, k*0.129 + x*0.044 + 0.012*math.sin(3*t+k), 0.56*rounded(math.sin(t)))
		end, detail and 96 or 20, 0.069, true)
	end
	-- Frapping turns cross the windings in the small gap between the arms.
	for k = -1, 1 do
		tube(function(u)
			local t = u*2*PI
			local y = rounded(math.sin(t))
			return V(0.101*k + 0.077*y, 0.216*y, 0.638*rounded(math.cos(t)))
		end, detail and 48 or 12, 0.055, true)
	end
	tube(function(u)
		local t = 2*PI*u
		return V(0.217*math.sin(t), 0.145*math.sin(2*t), -0.704-0.067*math.cos(t))
	end, detail and 42 or 14, 0.063, true)
	for side = -1, 1, 2 do
		tube(function(u)
			return V(side*(0.12 + 0.32*u + 0.064*math.sin(PI*u)), -0.09 - (0.456+side*0.065)*u, -0.72 + 0.15*u - 0.066*math.sin(PI*u))
		end, detail and 14 or 5, 0.056, false)
	end
end

local function weave(paths)
	local em = assert(AssetService:CreateEditableMesh())
	local colors = {}
	local low, high = V(10,10,10), V(-10,-10,-10)
	for i, hex in { "603C23", "91603A", "CE945A", "AA7143" } do
		colors[i] = em:AddColor(Color3.fromHex(hex), 1)
	end
	local uv = em:AddUV(Vector2.zero)
	local function tri(a,b,c)
		local face = em:AddTriangle(a[1],b[1],c[1])
		em:SetFaceColors(face,{a[2],b[2],c[2]})
		em:SetFaceUVs(face,{uv,uv,uv})
	end
	paths(function(point,n,r,closed)
		-- Equidistant rings keep the twist pitch uniform through the corners.
		local points, lengths = {point(0)}, {0}
		for i=1,n*3 do
			points[i+1] = point(i/(n*3))
			lengths[i+1] = lengths[i] + (points[i+1]-points[i]).Magnitude
		end
		local at, line = 1, {}
		for i=0,n do
			local s = lengths[#lengths]*i/n
			while at < #lengths-1 and s > lengths[at+1] do at += 1 end
			line[i] = points[at]:Lerp(points[at+1],(s-lengths[at])/(lengths[at+1]-lengths[at]))
		end
		local first, prev
		local axis = if n == 96 or n == 60 then Vector3.yAxis elseif n == 48 or n == 24 then Vector3.xAxis else Vector3.zAxis
		for i=0,n do
			local ring = {}
			if i == n and closed then
				ring = first
			else
				local tangent = ((line[i+1] or line[i])-(line[i-1] or line[closed and n-1 or 0])).Unit
				local x = axis:Cross(tangent).Unit
				local y = tangent:Cross(x)
				for j=1,12 do
					local angle = j*PI/6 + i/n*2*PI*math.floor(n/9)
					local radius = r * (if j%4 == 0 then 0.79 else 1)
					local p = line[i] + (x*math.cos(angle)+y*math.sin(angle))*radius
					low, high = low:Min(p), high:Max(p)
					ring[j] = {em:AddVertex(p),colors[j%4+1]}
				end
				first = first or ring
			end
			if prev then
				for j=1,12 do
					local k = j%12+1
					tri(prev[j],prev[k],ring[j])
					tri(prev[k],ring[k],ring[j])
				end
			end
			prev = ring
		end
		if not closed then
			for i=2,11 do tri(prev[1],prev[i],prev[i+1]) end
		end
	end,true)
	-- Cache a fixed mesh per shape. Both cuffs use the same geometry.
	em:RemoveUnused()
	local fixed = AssetService:CreateEditableMeshAsync(Content.fromObject(em), {FixedSize = true})
	if fixed then
		em:Destroy()
		em = fixed
	end
	local part = AssetService:CreateMeshPartAsync(Content.fromObject(em))
	part.CFrame = CFrame.new((low+high)*0.5)
	part.Color = Color3.new(1,1,1)
	part.Material = Enum.Material.SmoothPlastic
	return part
end

local function setup(part, model)
	part.Name = "Hemp"
	part.Anchored,part.CanCollide,part.CanQuery,part.CanTouch = true,false,false,false
	part.CastShadow = false
	part.Parent = model
end

local templates = {}
local function bundle(name,paths)
	local model = Instance.new("Model")
	model.Name = name
	local template = templates[paths]
	if template then
		local p = template:Clone()
		setup(p,model)
	else
		-- Same silhouette on clients without EditableMesh memory or permission.
		paths(function(point,n,r)
			for i=1,n do
				local a,b = point((i-1)/n),point(i/n)
				local p = Instance.new("Part")
				p.Shape = Enum.PartType.Cylinder
				p.Size = V((b-a).Magnitude+r*0.55,r*2,r*2)
				p.Color = Color3.fromHex(if i%2 == 0 then "AC622E" else "CA8644")
				p.Material = Enum.Material.Fabric
				p.CFrame = CFrame.lookAt((a+b)*0.5,b)*CFrame.Angles(0,PI*0.5,0)
				setup(p,model)
			end
		end,false)
	end
	model.WorldPivot = CFrame.identity
	return model
end

local function span(l,r,lo,ro)
	local a,b = l.CFrame*lo,r.CFrame*ro
	local delta = b-a
	local x = if delta.Magnitude > 0.05 then delta.Unit else l.CFrame.RightVector
	local z = x:Cross(l.CFrame.UpVector+r.CFrame.UpVector)
	if z.Magnitude < 0.01 then return CFrame.new((a+b)*0.5)*l.CFrame.Rotation end
	z = z.Unit
	return CFrame.fromMatrix((a+b)*0.5,x,z:Cross(x),z)
end

function Binding:follow()
	local c = self.actor
	-- Distant actors stop animating. Avoid moving the entire low-memory
	-- bundle at render frequency when it is only a few pixels across.
	local camera = workspace.CurrentCamera
	if camera and not workspace:GetAttribute("PoisonCoveCutscenePlaying") then
		local delta = camera.CFrame.Position - c.Torso.Position
		if delta.Magnitude > 96 then
			local now = os.clock()
			if now < (self.nextUpdate or 0) then return end
			self.nextUpdate = now + (if delta.Magnitude > 420 then 0.5 else 1/15)
		end
	end
	-- Centre and tilt measured on the imported cuffs, ignoring the chain links.
	-- The new captive (CoveCrew) has plain R6 arms: straight cuffs just above the hands.
	local plain = c:FindFirstChild("Skin_LeftArm") ~= nil
	local left = c["Left Arm"].CFrame * (if plain then CFrame.new(0,-0.42,0) else CFrame.new(-0.093,-0.253,0.043) * CFrame.Angles(0,0,-0.16))
	local right = c["Right Arm"].CFrame * (if plain then CFrame.new(0,-0.42,0) else CFrame.new(0.093,-0.253,0.043) * CFrame.Angles(0,0,0.16))
	self.left:PivotTo(left)
	self.right:PivotTo(right)
	for i,cord in self.ties do
		local y = (i-2)*0.121 - 0.013
		local a,b = left*V(0.345,y,-0.521),right*V(-0.345,y,-0.521)
		local delta = b-a
		local length = delta.Magnitude
		local x = if length > 0.01 then delta.Unit else left.RightVector
		local back = x:Cross(left.UpVector+right.UpVector)
		local basis = if back.Magnitude > 0.01 then CFrame.fromMatrix((a+b)*0.5,x,back.Unit:Cross(x),back.Unit)
			else CFrame.new((a+b)*0.5)*left.Rotation
		if math.abs(cord.Size.X-length-0.04) > 0.003 then
			cord.Size = V(length+0.04,0.116,0.116)
		end
		cord.CFrame = basis
		if i == 2 then self.knot:PivotTo(basis) end
	end
	self.boots:PivotTo(span(c["Left Leg"],c["Right Leg"],if plain then V(0,-0.4,0) else V(0.27,-0.51,0),if plain then V(0,-0.4,0) else V(0.07,-0.51,0)))
end

-- Keep the fitted windings visible from the first frame, even when building
-- a MeshPart takes longer than the opening shot on a mobile client.
local function refine(self)
	local function replace(model,template)
		local part = template:Clone()
		part.CFrame = model:GetPivot() * template.CFrame
		model:ClearAllChildren()
		setup(part,model)
	end
	for _,paths in {wrist,joiningKnot,ankles} do
		if templates[paths] == false then break end
		if templates[paths] == nil then
			local ok,mesh = pcall(weave,paths)
			templates[paths] = ok and mesh or false
			if not ok or self.releasing or not self.actor.Parent or not self.hands.Parent then return end
			if paths == wrist then
				replace(self.left,mesh)
				replace(self.right,mesh)
			else
				replace(if paths == joiningKnot then self.knot else self.boots,mesh)
			end
		end
	end
end

function Binding.new(c)
	local old = c:WaitForChild("SceneRopes",10)
	if not old or not c.Parent then return end
	-- Only remove the old client geometry, never any of the actor's joints.
	old:ClearAllChildren()
	if c:GetAttribute("Freed") then return end
	for _,name in {"Torso","Left Arm","Right Arm","Left Leg","Right Leg"} do
		if not c:WaitForChild(name,10) then return end
	end
	if not c.Parent or c:GetAttribute("Freed") then return end
	local hands = Instance.new("Model")
	hands.Name = "WristBindings"
	local self = setmetatable({
		actor=c, hands=hands, boots=bundle("AnkleKnot",ankles),
		left=bundle("LeftWinding",wrist), right=bundle("RightWinding",wrist),
		knot=bundle("WristKnot",joiningKnot), ties={},
	},Binding)
	self.left.Parent,self.right.Parent,self.knot.Parent = hands,hands,hands
	for i=1,3 do
		local cord = Instance.new("Part")
		cord.Shape = Enum.PartType.Cylinder
		cord.Color = Color3.fromHex("BC793F")
		cord.Material = Enum.Material.Fabric
		setup(cord,hands)
		self.ties[i] = cord
	end
	self:follow()
	self.hands.Parent,self.boots.Parent = old,old
	task.defer(refine,self)
	return self
end

function Binding:release(island)
	self.releasing = true
	self.hands.WorldPivot = self.knot:GetPivot()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = {island:FindFirstChild("Ground"),island:FindFirstChild("Shore")}
	for i,model in {self.hands,self.boots} do
		local start = model:GetPivot()
		local side = self.actor.Torso.CFrame.RightVector
		local p = start.Position + side * (if i==1 then -1.32 else 0.82)
		local hit = workspace:Raycast(p+V(0,2,0),V(0,-14,0),params)
		local goal = CFrame.new(p.X, (hit and hit.Position.Y or p.Y-0.6)+0.13,p.Z)*CFrame.Angles(0,i*1.27,0)
		local t0 = os.clock() + (i-1)*0.08
		local conn
		conn = RunService.RenderStepped:Connect(function()
			local u = math.clamp((os.clock()-t0)/0.42,0,1)
			if not model.Parent then conn:Disconnect() return end
			model:PivotTo(start:Lerp(goal,u*u)+V(0,0.12*math.sin(PI*u),0))
			model:ScaleTo(1-0.68*u*u)
			if u >= 1 then
				conn:Disconnect()
				model:Destroy()
			end
		end)
	end
end

return Binding
