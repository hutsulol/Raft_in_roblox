-- Местные копии не участвуют в добыче и бою. Их можно убрать при выгрузке острова.
local RS, Players = game:GetService("ReplicatedStorage"),game:GetService("Players")
local Marine = require(RS.MarineCrew)
local Deck = require(script.Parent.WorkerDeck)
local Civilian = require(script.Parent.BoatCivilian)
local Display, active = {}, {}
local function place(rig, island, building, slot)
	local cf, size = building:GetBoundingBox()
	local ray = RaycastParams.new()
	ray.FilterType,ray.FilterDescendantsInstances = Enum.RaycastFilterType.Include,{island}
	local bounds = Deck.envelope(rig,true)
	for j = 0,15 do
		local angle = (j+slot*8)*math.pi/8
		local v = cf*Vector3.new(math.cos(angle)*(size.X*.5+4),0,math.sin(angle)*(size.Z*.5+4))
		local hit = workspace:Raycast(v+Vector3.yAxis*45,-Vector3.yAxis*105,ray)
		if not hit or hit.Normal.Y < .998 or hit.Position.Y < cf.Y-size.Y*.5-5 then continue end
		local base = hit.Position
		local frame = CFrame.lookAt(base,Vector3.new(cf.X,base.Y,cf.Z))
		local ok = true
		for _, x in {-1,1} do
			for _, z in {-.74,.6} do
				local support = workspace:Raycast(frame*Vector3.new(x,1,z),-Vector3.yAxis*2,ray)
				if not support or math.abs(support.Position.Y-base.Y)>.05 then ok = false end
			end
		end
		if not ok then continue end
		local obstacles = {}
		for _, p in workspace:GetPartBoundsInBox(frame*CFrame.new(0,3,0),Vector3.new(7,6,7)) do
			if p.Transparency<.95 and p ~= hit.Instance then
				table.insert(obstacles,Deck.box(p.CFrame,p.Size,p:IsA("WedgePart")))
			end
		end
		for _, c in active do
			if (base-c.localPos).Magnitude<6 then ok = false end
		end
		if ok and Deck.fits(frame,bounds,obstacles) then return frame,Deck.near(frame,obstacles) end
	end
end

local function near(pos)
	for _, p in Players:GetPlayers() do
		local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if r and (r.Position-pos).Magnitude < 160 then return true end
	end
	return false
end

local retry = {}
function Display.sync(sites)
	local wanted = {}
	local folder = RS:FindFirstChild("MarineModels")
	if not folder or not Civilian.islandRig then return end
	for _, site in sites do
		if site.post or #site.jobs == 0 then continue end
		local building = site.kind == "light" and site.island:FindFirstChild("Lighthouse") or site.model
		if not building or not building:IsA("Model") or not near(building:GetPivot().Position) then continue end
		for slot, job in ipairs(site.jobs) do
			local key = site.id .. job.worker.uid
			wanted[key] = true
			if active[key] or (retry[key] or 0)>os.clock() then continue end
			local template = folder:FindFirstChild("Crew_"..job.worker.trade)
			local rig = template and Civilian.islandRig(template)
			if not rig then continue end
			local frame,nearby = place(rig,site.island,building,slot)
			if not frame then rig.model:Destroy() retry[key] = os.clock()+15 continue end
			local c = {rig=rig,model=rig.model,island=true,loader=job.worker.trade=="loader",localPos=frame.Position,
				plan={frame=frame,points={frame.Position},narrow=true,nearby=nearby},boat={originCF=CFrame.identity,heading=frame.LookVector}}
			active[key] = c
			rig.model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
			Civilian.step(c,0,os.clock(),Players,Marine)
			rig.model.Parent = workspace
		end
	end
	for key,c in active do
		if not wanted[key] or not c.model.Parent then c.model:Destroy() active[key] = nil end
	end
	for key in retry do if not wanted[key] then retry[key] = nil end end
end
game:GetService("RunService").Heartbeat:Connect(function(dt)
	for _, c in active do Civilian.step(c,dt,os.clock(),Players,Marine) end
end)
return Display
