-- Reuse the original LowBay performance without its port HUD, inventory or patrol graph.
local tags = game:GetService("CollectionService")
local pack = game.ReplicatedStorage:WaitForChild("BastionWatch")
local Encore = require(pack:WaitForChild("Encore"))
local Motion = require(pack:WaitForChild("Motion"))
local active = {}
local soundIds=require(game:GetService("ReplicatedStorage"):WaitForChild("WatchSounds"))
local function audio(id, part, gain, pitch)
	if not part.Parent then return end
	local sound = Instance.new("Sound")
	sound.Name = "Court_"..id
	sound.SoundId = soundIds[id]
	sound.Volume, sound.PlaybackSpeed = gain, pitch or 1
	sound.RollOffMinDistance = id == "Step" and 6 or 20
	sound.RollOffMaxDistance = id == "Step" and 29 or 82
	sound.RollOffMode = Enum.RollOffMode.Linear
	sound.Parent = part
	game.Debris:AddItem(sound, 4)
	sound:Play()
end

local function callout(rig, caller, line)
	local b = Instance.new("BillboardGui")
	b.Name = "Callout"
	b.Adornee, b.MaxDistance = rig.Head, 82
	b.StudsOffsetWorldSpace = Vector3.new(0, 3.45, 0)
	-- фразы отряда шире и держатся на экране: по ним игрок читает замысел пиратов
	b.Size = UDim2.fromOffset(line and 26 + utf8.len(line) * 12.5 or caller and 153 or 40, line and 32 or 38)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1,1)
	label.BorderSizePixel = 0
	label.Font, label.TextSize = Enum.Font.GothamBold, line and 18 or 22
	label.TextColor3 = Color3.fromHex("291B23")
	label.BackgroundColor3 = Color3.fromHex(line and "FFF0CE" or caller and "FF834B" or "FFDB81")
	label.Text = line or caller and "КАРАМБА!" or "!"
	Instance.new("UICorner",label).CornerRadius = UDim.new(0,11)
	local pointer = Instance.new("Frame")
	pointer.Size, pointer.Rotation = UDim2.fromOffset(11,11), 45
	pointer.AnchorPoint, pointer.Position = Vector2.new(.5,.5), UDim2.fromScale(.5,.94)
	pointer.BorderSizePixel, pointer.BackgroundColor3 = 0, label.BackgroundColor3
	pointer.Parent, label.Parent, b.Parent = label, b, rig.Head
	return b
end

local function attach(rig)
	if active[rig] or not rig:IsDescendantOf(workspace) then return end
	active[rig] = Motion.attach(rig, rig:GetAttribute("DuskIndex"), Encore, audio)
end
local function detach(rig)
	local a = active[rig]
	active[rig] = nil
	if a and a.bubble then a.bubble:Destroy() end
end
tags:GetInstanceAddedSignal("BastionDusk"):Connect(attach)
tags:GetInstanceRemovedSignal("BastionDusk"):Connect(detach)
for _,rig in tags:GetTagged("BastionDusk") do task.spawn(attach, rig) end

local function canPlay(_, mode) return mode == "Move" or mode == "Peek" end
game:GetService("RunService").PreSimulation:Connect(function(dt)
	local now = workspace:GetServerTimeNow()
	for rig,a in active do
		if not rig.Parent then detach(rig) continue end
		local stamp = rig:GetAttribute("CryAt") or 0
		local age = now - stamp
		local caller = rig:GetAttribute("Caller")
		local fell = rig:GetAttribute("FellAt")
		if not fell and age < 1.3 and stamp > 0 and a.lastCry ~= stamp then
			a.lastCry = stamp
			a.bubble = callout(rig, caller)
			if caller then
				audio("Lookout", rig.Head, .96, ({1.035,.99,.94,.965})[a.index])
				task.delay(1.02, function()
					if active[rig] and not rig:GetAttribute("FellAt") then audio("Bell",rig.Head,.19,1) end
				end)
			end
		end
		local sayAt = rig:GetAttribute("SayAt")
		if sayAt and a.lastSay ~= sayAt then
			a.lastSay = sayAt
			if not fell and now - sayAt < 1.5 and rig:GetAttribute("Say") then
				if a.bubble then a.bubble:Destroy() end
				a.bubble = callout(rig, false, rig:GetAttribute("Say"))
				a.bubbleTill = sayAt + 2.3
			end
		end
		if a.bubble and (fell or now > (a.bubbleTill or 0) and age > (caller and 2.45 or 1.65)) then
			a.bubble:Destroy()
			a.bubble = nil
		end
		local mode = if fell then "Down" elseif age < .82 then (caller and "Call" or "Hear")
			else rig:GetAttribute("Pose") or "Patrol"
		a:update(math.min(.06,dt),now,canPlay,mode,fell or stamp)
		if a.pending then
			Encore.pop(workspace, {CFrame=a.propCF}, a.root.Position.Y - 3, .26, a.pending)
			a.pending = nil
		end
	end
end)
