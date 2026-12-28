local Brain = require(script.Parent:WaitForChild("WorkerBrain"))
local Motion = require(script.Parent:WaitForChild("WorkerMotion"))
local Deck = require(script.Parent:WaitForChild("WorkerDeck"))
local Rescue = require(script.Parent:WaitForChild("WorkerRescue"))
local Civilian = {protected = Rescue.protected, plan = Deck.plan}

function Civilian.position(...)
	local plan = Deck.plan(...)
	if plan then return plan.frame.Position,plan.frame.LookVector end
end

local function destination(c, threat)
	local best, value = nil,-math.huge
	for _, v in c.plan.points do
		local score = (v-c.localPos).Magnitude
		if threat then
			score = (v-threat).Magnitude
			local from = v+Vector3.yAxis*2
			local dir = threat-from
			if dir.Magnitude > .1 then
				local path = Deck.box(CFrame.lookAt(from,threat)*CFrame.new(0,0,-dir.Magnitude*.5),Vector3.new(.1,.1,dir.Magnitude))
				for _, o in c.plan.obstacles do
					if Deck.gap(path,o) <= 0 then score += 12 break end
				end
			end
		end
		if score > value then best,value = v,score end
	end
	return best
end

local function decide(c,now,players,defeated)
	local b, brain = c.boat,c.brain
	local closest, distance = nil,math.huge
	for _, player in players:GetPlayers() do
		local ch = player.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		local h = ch and ch:FindFirstChildOfClass("Humanoid")
		if not root or not h or h.Health <= 0 or ch:GetAttribute("RescueState") then continue end
		local pos = b.originCF:PointToObjectSpace(root.Position)
		local d = (pos-c.localPos).Magnitude
		if d < distance then distance,closest = d,pos end
	end
	c.visible = distance < 260 or c.force ~= nil or c.island or c.freed
	if not c.visible and c.frozen then return end
	local speed = b.currentSpeed or 0
	local stagger = c.heading and (c.heading:Dot(b.heading) < .9989 or c.speed-speed > 4)
	c.heading,c.speed = b.heading,speed
	local boarded = not c.island and closest and math.abs(closest.X)<5 and math.abs(closest.Z)<14 and distance<12
	local seen = not c.island and distance < (c.saw and 45 or 34)
	if seen and not c.saw and not boarded then
		local head = c.rig.joints.Head.part
		local params = RaycastParams.new()
		params.IgnoreWater = true
		params.FilterDescendantsInstances = {c.model}
		local finish = b.originCF*closest
		local hit = workspace:Raycast(head.Position,finish-head.Position,params)
		if hit and (hit.Position-finish).Magnitude>3 then seen = false end
	end
	if seen and not c.saw then c.saw = now end
	if not seen then c.saw = nil end
	local threat = c.source and now-(c.lastShot or 0)<6 and b.originCF:PointToObjectSpace(c.source) or closest
	local focus = not c.island and (defeated and closest or threat)
	if c.loss and now-c.loss<2 then focus = c.fallen end
	if focus and (defeated or distance < 45 or (c.lastShot and now-c.lastShot < 6)) then
		local rel = c.plan.frame:VectorToObjectSpace(focus-c.localPos)
		c.look = math.clamp(math.atan2(-rel.X,-rel.Z),-.76,.76)
	else c.look = 0 end
	Brain.tick(brain,now,{defeated=defeated, freed=c.freed, shot=c.lastShot, warn=c.warning,
		hurt=c.hurt, loss=c.loss, stagger=stagger, fire=c.model:GetAttribute("OnFire"), close=distance<24,
		seen=c.saw and now-c.saw>=brain.delay, boarded=boarded, route=#c.plan.points>1, moving=c.move~=nil,
		island=c.island, force=c.force},Motion.clips)
	if not brain.clip then return end
	if c.serial ~= brain.serial then
		c.previous,c.serial,c.start = c.pose,brain.serial,now
		c.model:SetAttribute("WorkerState",brain.state)
		c.model:SetAttribute("WorkerClip",brain.clip)
		c.move = nil
		local name = brain.clip
		if name == "Run" or name == "Walk" or name == "Hurry" or name == "Carry" then
			local point = destination(c,name=="Run" and threat or nil)
			local d = (point-c.localPos).Magnitude
			if d > .1 then
				local steps = math.max(2,math.ceil(d/.48))
				local duration = steps*Motion.clips[name].length*.5
				c.move = {from=c.localPos,to=point,steps=steps,duration=duration}
				brain.untilT = now+duration
			end
		end
	end
end

function Civilian.step(c, dt, now, players, marine)
	local b = c.boat
	local defeated = not c.island and b:aliveCrew()==0
	if not c.brain then c.brain = Brain.new(math.random(1,10000000),c.loader) end
	local brain = c.brain
	if defeated and b.phase=="DERELICT" and not c.fall then Rescue.mount(c) end
	if now >= (c.nextThink or 0) or (defeated and c.visible and not c.force and not brain.surrendered) or (c.freed and not brain.freed) then
		c.nextThink = now+.1
		decide(c,now,players,defeated)
	end
	if brain.finished then
		local spark = Instance.new("Sparkles")
		spark.Parent = c.rig.hrp
		b.civilian = nil
		b.folder:SetAttribute("HasCivilian",nil)
		game:GetService("Debris"):AddItem(c.model,.26)
		return
	end
	c.state = defeated and "Surrender" or (c.lastShot and now-c.lastShot<5 and "Cower" or "Work")
	if not brain.clip then return end
	local clip = Motion.clips[brain.clip]
	local t = now-c.start+math.min(dt,.5)
	if not c.visible and c.frozen then
		return
	end
	c.frozen = nil
	local mood = clip.mood
	if brain.clip=="Yawn" and (t<.5 or t>1.8) then mood = "Tired" end
	if brain.clip=="Carry" and not c.move then mood = "Idle" end
	if mood ~= c.mood then
		c.mood = mood
		marine.mood(c.model,mood)
	end
	local alpha = math.clamp(t/.28,0,1)
	c.yaw = (c.yaw or 0)+((c.look or 0)-(c.yaw or 0))*math.min(1,dt*6)
	local p = Motion.pose(brain.clip,t,c.plan.narrow,c.previous,alpha,c.yaw)
	local last = c.localPos
	if c.move then
		local m = c.move
		local u = math.clamp(t/m.duration,0,1)
		c.localPos = m.from:Lerp(m.to,u)
		Motion.stride(p,c.plan.frame:VectorToObjectSpace(m.to-m.from),u,m.steps)
		if u==1 then c.move = nil end
	end
	local frame = CFrame.new(c.localPos)*c.plan.frame.Rotation
	if Deck.clearance(c.rig,frame,p,c.plan.nearby,.01) < .01 then
		local neutral = Motion.pose(brain.clip,t,c.plan.narrow,c.previous,alpha)
		for _, k in {"Head","Torso","Left Arm","Right Arm","Wrench"} do p[k] = neutral[k] end
		if Deck.clearance(c.rig,frame,p,c.plan.nearby,.01) < .01 and c.pose then
			c.localPos,p,c.move = last,c.pose,nil
			frame = CFrame.new(last)*c.plan.frame.Rotation
		end
	end
	c.pose = p
	Motion.apply(c,b.originCF*frame,p)
	if not c.visible then
		c.frozen = {}
		for _, part in c.model:GetDescendants() do
			if part:IsA("BasePart") then c.frozen[part] = b.originCF:ToObjectSpace(part.CFrame) end
		end
	end
end
return Civilian
