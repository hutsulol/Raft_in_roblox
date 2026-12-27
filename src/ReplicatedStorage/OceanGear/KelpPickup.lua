-- Kelp reaches share the hook's IK solver and first-person sleeves. Only the
-- upper limbs are blended, so the swim cycle and controller never stop.
local Players = game:GetService("Players")
local first = require(script.Parent.Parent.FirstPerson)
local ik = require(script.Parent.ArmIK)
local audio = require(script.Parent.HookAudio)
local me = Players.LocalPlayer
local V, C, A = Vector3.new, CFrame.new, CFrame.Angles
local pickup, active = {}, {}

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x*x*(3-2*x)
end

local function clear(player)
	local state = active[player]
	if not state then return end
	state.prop:Destroy()
	active[player] = nil
end
Players.PlayerRemoving:Connect(clear)

function pickup.busy(player)
	return active[player] ~= nil
end

function pickup.begin(player, token, plant, contact)
	if not player or not player.Character or not plant or not plant.Parent then return end
	clear(player)
	-- Save the textured mesh before the server removes just this whorl.
	local prop = plant:Clone()
	prop.Name = "GatheredFronds"
	for _,child in prop:GetChildren() do
		if not child:IsA("SurfaceAppearance") then child:Destroy() end
	end
	prop.Anchored, prop.CastShadow = true, false
	prop.CanCollide, prop.CanTouch, prop.CanQuery = false, false, false
	prop.LocalTransparencyModifier = 0
	active[player] = {
		token=token, character=player.Character, plant=plant, prop=prop,
		origin=plant.CFrame, size=plant.Size, started=time(), contact=contact,
	}
end

function pickup.grip(player, token, ok)
	local state = active[player]
	if not state or state.token ~= token then return end
	state.success = ok
	state.closeAt = math.max(time(), state.started + state.contact)
	if ok and player == me then audio.pickup("Leaves") end
end

-- The leading hand reaches first. The other cups the leaves, then both pull
-- back together. Wait at contact if the inventory reply is still in flight.
local function motion(state, sign)
	local now = time()
	local t = (now - state.started) / state.contact
	local after = if state.closeAt then math.max(0, now - state.closeAt) else 0
	local reach = smooth((t - (if sign < 0 then .12 else 0)) / .88)
	local close = smooth((t-.52)/.48)
	local pull = smooth((after-.06)/.37)
	local blend = smooth(t/.62) * (1-smooth((after-.35)/.26))
	return reach, close, pull, blend, after
end

-- Build a hand frame whose local -Y points along the forearm.
local function aim(point, direction, side, sign)
	local axis = direction.Unit
	local across = side - axis*side:Dot(axis)
	if across.Magnitude < .05 then
		across = axis:Cross(if math.abs(axis.Y) < .9 then Vector3.yAxis else Vector3.zAxis)
	end
	return CFrame.fromMatrix(point, across.Unit, -axis)*A(0, sign*.34, 0)
end

local function poseArm(state, torso, side, sign, saved)
	local reach, close, pull, blend = motion(state, sign)
	local cf = torso.CFrame
	local scale = math.clamp(torso.Size.X*.5, .65, 1.5)
	local origin = cf * V(0, torso.Size.Y*.31, 0)
	local delta = state.origin.Position - origin
	local forward = if delta.Magnitude > .1 then delta.Unit else cf.LookVector
	local across = cf.RightVector
	local wide = sign*(1.17-.75*close)
	local sweep = origin + (across*wide + forward*(.68+reach*1.14) - cf.UpVector*.18)*scale
	local chest = cf * (V(sign*.48, .42, -1.32)*scale)
	local point = sweep:Lerp(chest, pull)
	local shoulder = origin + across*(sign*scale)
	local direction = point-shoulder
	if direction.Magnitude < .05 then return end
	local goal = aim(point, direction, across, sign)
	local solved = {}
	if torso.Name == "UpperTorso" then
		ik.bendArm(torso, side, goal, cf, solved)
	else
		local joint = torso:FindFirstChild(side.." Shoulder")
		if not joint then return end
		local socket = cf*joint.C0
		local arm = aim(socket.Position, direction, across, sign)
		solved[joint] = joint.Transform
		joint.Transform = socket.Rotation:ToObjectSpace(arm.Rotation*joint.C1.Rotation)
	end
	for joint,rest in solved do
		saved[joint] = rest
		joint.Transform = rest:Lerp(joint.Transform, blend)
	end
end

function pickup.pose(saved)
	for player,state in active do
		local ch = state.character
		local torso = ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso")
		local h = ch:FindFirstChildOfClass("Humanoid")
		if player.Character ~= ch or not torso or not h or h.Health <= 0 or h.Sit
			or time()-state.started > 2.2 or (state.closeAt and time()-state.closeAt >= .61) then
			clear(player)
			continue
		end
		if state.plant.Parent then state.origin = state.plant.CFrame end
		poseArm(state, torso, "Right", 1, saved)
		poseArm(state, torso, "Left", -1, saved)
	end
end

local function inView(state, view, sign)
	local reach, close, pull, blend = motion(state, sign)
	local target = view.eye:PointToObjectSpace(state.origin.Position)
	local d = math.max(1, -target.Z)
	local x = math.clamp(target.X/d, -.34, .34)
	local y = math.clamp(target.Y/d, -.28, .22)
	local spread = sign*(.92 - .65*close)
	local hand = V(spread + x*reach, -1.34 + reach*(1.18+y), -.98 - reach*1.21)
	hand = hand:Lerp(V(sign*.28,-.73,-1.23),pull)
	hand += V(.37*sign,-.6,0)*(1-blend)
	local frame = C(hand)*A(.16+.2*pull, sign*(.20+.28*close), sign*(.08-.3*close))
	if sign == 1 then view.right(frame) else view.left(frame) end
	return view.project(frame).Position
end

local function palm(character, side)
	local hand = character:FindFirstChild(side.."Hand")
	if hand then return hand.Position end
	local arm = character:FindFirstChild(side.." Arm")
	if arm then return arm.CFrame*V(0,-arm.Size.Y*.43,0) end
end

function pickup.render(firstPerson)
	for player,state in active do
		local ch = state.character
		local right,left
		local closeView = player == me and firstPerson()
		if closeView then
			local view = first.view(ch)
			right, left = inView(state, view, 1), inView(state, view, -1)
		else
			right, left = palm(ch, "Right"), palm(ch, "Left")
		end
		if not state.success or not right or not left then continue end
		local _,_,_,_,after = motion(state, 1)
		local prop = state.prop
		if after >= .46 then
			prop.Parent = nil
			continue
		end
		local gather = smooth(after/.14)
		local stow = smooth((after-.30)/.16)
		local scale = (if closeView then .83 else 1.68)/math.max(state.size.X, state.size.Z)
		local palms = (right+left)*.5
		local along = state.origin.Position - palms
		if not closeView and along.Magnitude > .01 then palms += along.Unit*.23 end
		local centre = state.origin.Position:Lerp(palms, gather)
		prop.Size = state.size * ((1-gather) + gather*scale*(1-.63*stow))
		prop.CFrame = C(centre) * state.origin.Rotation * A(-.77*gather,.41*gather,.27*gather)
		prop.Transparency = stow
		if not prop.Parent then prop.Parent = workspace end
	end
end
return pickup
