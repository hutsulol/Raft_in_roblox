-- Локальная копия только для показа. События выстрела приходят после списания
-- патрона, длинные клипы читаем по серверным часам даже при позднем подключении.
local RS = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local Debris = game:GetService("Debris")
local Defs = require(RS:WaitForChild("ArmDefs"))
local Model = require(RS:WaitForChild("ArmModel"))
local Motion = require(RS:WaitForChild("ArmMotion"))
local R15 = require(RS:WaitForChild("ArmR15"))
local Cues = require(RS:WaitForChild("ArmCues"))
local FX = require(script.Parent:WaitForChild("ArmFX"))
local Pad = require(script.Parent:WaitForChild("ArmPad"))
local remote = RS:WaitForChild("ArmCommand")
local mouse = game:GetService("Players").LocalPlayer:GetMouse()
local View = {}
View.__index = View
local views = {}
local C, V = CFrame.new, Vector3.new

local function visual(part)
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
end

local function scale(cf,k)
	return C(cf.Position*k) * cf.Rotation
end

-- Бутафория не участвует в физике плота. После касания хранится точка на
-- конкретной доске, в том числе у плота с повёрнутой PrimaryPart.
local cases = {}
local function fall(char,model,velocity,life,id)
	local ray = RaycastParams.new()
	ray.FilterDescendantsInstances = { char }
	local cf = model:GetPivot()
	local size = model:GetExtentsSize()
	local deck, localCF, roll = nil,nil,0
	local conn
	conn = Run.Heartbeat:Connect(function(dt)
		if not model.Parent then conn:Disconnect() return end
		if deck then
			if deck.Parent then
				roll += dt
				local travel = id and .65*(1-math.exp(-4*roll)) or 0
				model:PivotTo(deck.CFrame * localCF * C(0,0,travel) * CFrame.Angles(travel/.033,0,0))
			end
			return
		end
		velocity -= V(0,workspace.Gravity*dt,0)
		local step = velocity*dt
		local hit = workspace:Raycast(cf.Position,step,ray)
		if hit then
			deck = hit.Instance
			local n = cf:VectorToObjectSpace(hit.Normal)
			local lift = (math.abs(n.X)*size.X + math.abs(n.Y)*size.Y + math.abs(n.Z)*size.Z)*.5
			cf = C(hit.Position + hit.Normal*lift) * cf.Rotation
			if id then
				local axis = hit.Normal:Cross(velocity)
				if axis.Magnitude<.001 then axis = hit.Normal:Cross(Vector3.xAxis) end
				if axis.Magnitude>.001 then cf = CFrame.fromMatrix(hit.Position+hit.Normal*.035,axis.Unit,hit.Normal) end
				if hit.Material==Enum.Material.Wood or hit.Material==Enum.Material.WoodPlanks then
					FX.sound(id,"case",hit.Position)
				end
			end
			localCF = deck.CFrame:ToObjectSpace(cf)
		else
			cf = (cf + step)*CFrame.Angles(dt*6,dt*3,dt*5)
		end
		model:PivotTo(cf)
	end)
	if id then
		task.delay(life,function()
			conn:Disconnect()
			model.Parent=nil
			if #cases<40 then table.insert(cases,model) else model:Destroy() end
		end)
	else Debris:AddItem(model,life) end
end

local function brass(parent)
	local part = Instance.new("Part")
	part.Shape, part.Size = Enum.PartType.Cylinder, V(.18,.067,.067)
	part.Color, part.Material = Color3.fromRGB(209,150,62), Enum.Material.Metal
	visual(part)
	part.Parent = parent
	return part
end

local function ring(i)
	local angle = i*math.pi/3
	return C(.105*math.cos(angle),.105*math.sin(angle),0)*CFrame.Angles(0,math.pi/2,0)
end

function View:eject(cf,count)
	for i=1,count do
		local model = table.remove(cases) or Instance.new("Model")
		local part = model.PrimaryPart or brass(model)
		model.PrimaryPart = part
		part.CFrame = cf * (count == 1 and CFrame.identity or ring(i))
		model.Parent = workspace
		local v = count == 1 and V(7,6,2) or V(-2-i*.23,1,1+i*.36)
		fall(self.char,model,self.root.AssemblyLinearVelocity + cf:VectorToWorldSpace(v),2,self.d.id)
	end
end

function View:drop(cf)
	local model = Instance.new("Model")
	for _, item in self.m.meshes do
		if item.key ~= "Magazine" then continue end
		local part = item.part:Clone()
		for _, child in part:GetDescendants() do
			if child:IsA("BasePart") or child:IsA("JointInstance") or child:IsA("Constraint") then child:Destroy() end
		end
		part.LocalTransparencyModifier = 0
		part.CFrame, part.Parent = cf * scale(item.rest,self.k), model
	end
	model.Parent = workspace
	fall(self.char,model,self.root.AssemblyLinearVelocity + cf:VectorToWorldSpace(V(-1,-2,-.8)),5)
end

local function send(self, action)
	local dir
	if action == "aim" or action == "fire" then
		local delta = (self.pad and self.pad:point(self.char) or mouse.Hit.Position) - self.root.CFrame * V(0,1.35*self.k,0)
		if delta.Magnitude < .001 then return end
		dir = delta.Unit
	end
	remote:FireServer(self.tool,self.epoch,action,dir)
end

local function input(self)
	local function bind(signal,fn) table.insert(self.conns,signal:Connect(fn)) end
	local function press()
		send(self,"fire")
		if self.d.auto then self.repeatAt = os.clock() + 1/self.d.rate end
	end
	local function release() self.repeatAt = nil end
	-- Палец: огонь, прицел и перезарядка кнопками. Касание экрана поворачивает
	-- камеру и стрелять не должно.
	self.pad = Pad.new({
		press = press, release = release,
		aim = function(on)
			self.aimAt = on and 0 or nil
			if not on then send(self,"lower") end
		end,
		reload = function() send(self,self.tool:GetAttribute("ArmReload") and "cancel" or "reload") end,
	})
	if not self.pad then
		bind(self.tool.Activated,press)
		bind(self.tool.Deactivated,release)
	end
	local function aimKey(key)
		return key.UserInputType == Enum.UserInputType.MouseButton2 or key.KeyCode == Enum.KeyCode.ButtonL2
	end
	bind(Input.InputBegan,function(key,processed)
		if processed then return end
		if aimKey(key) then self.aimAt = 0
		elseif key.KeyCode == Enum.KeyCode.R or key.KeyCode == Enum.KeyCode.ButtonY then
			send(self,self.tool:GetAttribute("ArmReload") and "cancel" or "reload")
		elseif key.KeyCode == Enum.KeyCode.X then send(self,"cancel")
		elseif key.KeyCode == Enum.KeyCode.F then send(self,"inspect") end
	end)
	bind(Input.InputEnded,function(key)
		if aimKey(key) then self.aimAt = nil send(self,"lower") end
	end)
	bind(Input.WindowFocusReleased,function()
		self.repeatAt, self.aimAt = nil, nil
		if self.pad then self.pad:reset() end
		send(self,"lower")
	end)
end

function View.new(s,owner)
	local tool = s.tool
	local id = tool:GetAttribute("ArmId")
	local folder = RS:FindFirstChild("TideArsenal")
	local src = folder and folder:FindFirstChild(id)
	local cfg = tool:FindFirstChild("Configs")
	if not src or not cfg or not cfg:FindFirstChild("Ammo") then return end
	local model = src:Clone()
	local d = Defs.byId[id]
	local m = Model.read(model,d)
	if not m then model:Destroy() return end
	local self = setmetatable({ tool=tool, owner=owner, epoch=tool:GetAttribute("ArmEpoch"), char=s.char, root=s.root,
		model=model, d=d, m=m, k=s.rig.k, conns={}, ammo=cfg.Ammo, aim=0, extras={} }, View)
	for _, item in m.meshes do
		visual(item.part)
		item.part.Size *= self.k
	end
	-- При отсутствии отдельной ленты показываем звенья между коробом и приёмником.
	if id == "Piton" or id == "PKM" and not m.Belt then
		for i=1,6 do self.extras[i] = brass(model) end
	end
	views[tool] = self
	if owner then input(self) end
	return self
end

function View:detach()
	views[self.tool] = nil
	for _, c in self.conns do c:Disconnect() end
	self.repeatAt,self.aimAt=nil,nil
	if self.pad then self.pad:destroy() self.pad=nil end
end

function View:destroy()
	self:detach()
	self.model:Destroy()
end

function View:place(root)
	local f = self.frame
	if not f then return end
	for _, item in self.m.meshes do
		item.part.CFrame = root * scale((f.groups[item.key] or f.gun) * item.rest,self.k)
		item.part.LocalTransparencyModifier = f.hide[item.key] and 1 or 0
	end
	for i, part in self.extras do
		local cf
		if self.d.id == "Piton" then
			cf = f.loader and f.loader * ring(i)
		elseif not f.hide.Belt then
			local pos = self.m.Magazine:Lerp(self.m.Bolt,i/6) - V(.17*math.sin(i*.52),0,0)
			cf = (f.groups.Belt or f.gun)*C(pos)*CFrame.Angles(0,math.pi/2,0)
		end
		part.Transparency = cf and 0 or 1
		if cf then part.CFrame = root * scale(cf,self.k) end
	end
	if not self.model.Parent then self.model.Parent = workspace end
end

remote.OnClientEvent:Connect(function(tool,epoch,event,at,dir,ammo,trace)
	local self = views[tool]
	if not self or self.epoch ~= epoch or not self.model.Parent then
		if trace then
			local cam = workspace.CurrentCamera
			if cam and (cam.CFrame.Position-trace.origin).Magnitude<450 then
				FX.fire(trace,CFrame.lookAt(trace.origin,trace.hits[1].pos),false)
			end
		end
		return
	end
	-- Не пропускаем короткий ход затвора, даже если пакет шёл дольше выстрела.
	self[event], self.dir, self.remaining = math.max(at,workspace:GetServerTimeNow()-.012), dir, ammo
	if event == "click" then self.repeatAt = nil FX.sound(self.d.id,"click",self.root.Position) end
	if event == "fire" then self.trace, self.spent = trace, true end
end)

function View:update(s,v,dt)
	local now, clock = workspace:GetServerTimeNow(), os.clock()
	if self.repeatAt and clock >= self.repeatAt then
		send(self,"fire")
		self.repeatAt = clock + 1/self.d.rate
	end
	if self.aimAt and clock >= self.aimAt then
		send(self,"aim")
		self.aimAt = clock + .1
	end
	local tool, d, m = self.tool, self.d, self.m
	local start, inspect = tool:GetAttribute("ArmReload"), tool:GetAttribute("ArmInspect")
	local aim = tool:GetAttribute("ArmAim")
	self.aim += ((aim and 1 or 0)-self.aim)*(1-math.exp(-16*dt))
	local fire = self.fire and now-self.fire or 10
	local elapsed = start and math.max(0,now-start)
	local count = tool:GetAttribute("ArmCount") or 0
	local a = { speed=v.Magnitude, vx=v.X, vz=v.Z, phase=s.phase, clock=now,
		equip=s.clock, away=s.away,
		aim=self.aim, dir=fire<.4 and self.dir or aim, fire=fire, click=self.click and now-self.click,
		reload=elapsed, count=count, inspect=inspect and now-inspect,
		ammo=fire<.09 and self.remaining or self.ammo.Value }
	local f = s.rig.r6 and Motion.sample(d,m,a) or R15.sample(s.rig.arm15,d,m,a)
	self.frame = f
	local root = s.root.CFrame * (s.base or CFrame.identity)
	local function world(cf) return root * scale(cf,self.k) end
	if self.trace then
		FX.fire(self.trace,world(f.gun*C(m.Muzzle)),self.owner)
		self.trace = nil
	end
	if d.id=="Rem" and fire>=Cues.pumpAt and self.pumped~=self.fire then
		self.pumped=self.fire
		FX.sound(d.id,"pump",root.Position)
	end
	if self.spent and fire >= (d.id=="Rem" and .38 or .018) then
		self.spent = nil
		if d.id ~= "Piton" and d.id ~= "RPG" then self:eject(world(f.gun*C(m.Eject)),1) end
	end
	if elapsed then
		local q = d.timings
		local prev = self.start == start and self.elapsed or math.max(-1,elapsed-.15)
		local function crossed(sec) return prev < sec and elapsed >= sec end
		if q.drop and crossed(q.drop*d.reload) then self:drop(world(f.drop)) end
		if q.eject and crossed(q.eject*d.reload) then self:eject(world(f.cases),d.size-self.ammo.Value) end
		if self.start~=start or self.count~=count then
			self.cues,self.count=Cues.reload(d,count),count
		end
		for _,cue in self.cues do
			if crossed(cue[1]) then FX.sound(d.id,cue[2],root.Position) end
		end
	end
	self.start,self.elapsed = start,elapsed
	return f.pose or f
end

return View
