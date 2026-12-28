-- У экспорта нос по +Z, у PatrolLogic по -Z. Все посты и оси ниже уже в системе патруля.
local Combat = {}
local flip = CFrame.Angles(0, math.pi, 0)
local yawLimit, low, high = math.rad(100), math.rad(-8), math.rad(28)

function Combat.spec(level, patrol)
	local speed = ({38, 35, 32})[level]
	return {
		id = "CombatL" .. level, level = level, ru = "боевой " .. level,
		boatNames = { "PirateCombatBoat_Level" .. level },
		crewNames = patrol.crewNames, weaponNames = patrol.weaponNames, gripPitch = patrol.gripPitch,
		speed = speed, chase = speed, orbit = 11, distance = 65, coopPause = .73, hunts = true, ownHullBlocks = true,
		hull = ({120, 200, 280})[level], hp = 120, drop = patrol.drop,
		-- IdleSit уже опускает торс R6 на 1,35 студа.
		helmOffset = Vector3.new(0, -.5, 0), gunnerOffset = Vector3.new(0, -.5, 0),
		rifleOffset = Vector3.new(3.2, 0, 3.4), jumpOffset = Vector3.new(1.7, 3, 1),
		repairCap = 36, repairRate = 2,
	}
end

function Combat.template(storage, spec)
	local folder = storage:FindFirstChild("PirateCombatBoats")
	local m = folder and folder:FindFirstChild(spec.boatNames[1])
	if m and m:IsA("Model") and m.PrimaryPart and m.PrimaryPart.Name == "WaterlineRoot"
		and m:FindFirstChild("DriverSeat") and m:FindFirstChild("GunnerSeat")
		and m:GetAttribute("TurretYawPivot") and m:GetAttribute("TurretPitchPivot") and m:GetAttribute("Muzzle") then
		return m
	end
end

function Combat.simplifyFloor(src)
	-- 63 узких полосы настила для физики демо заменяем секциями того же профиля.
	for i = 1, 63, 7 do
		local first, last = src.Collision["Floor"..i], src.Collision["Floor"..(i+6)]
		local middle = src.Collision["Floor"..(i+3)]
		middle.Size = Vector3.new(middle.Size.X, middle.Size.Y,
			(first.CFrame.Position-last.CFrame.Position).Magnitude + first.Size.Z)
		for j = i, i+6 do
			local strip = src.Collision["Floor"..j]
			if strip ~= middle then strip:Destroy() end
		end
	end
end

function Combat.prepare(src, spec, logic)
	local origin = src.PrimaryPart.CFrame * flip
	local function localPoint(name)
		return flip:VectorToObjectSpace(src:GetAttribute(name))
	end
	local t = {
		base = localPoint("TurretYawPivot"), axle = localPoint("TurretPitchPivot"),
		tip = localPoint("Muzzle"), yaw = 0, pitch = 0, swivel = CFrame.identity, groups = {}, moving = {},
	}
	local floor = src.Collision.Floor32
	local deck = origin:PointToObjectSpace(floor.CFrame.Position).Y + floor.Size.Y/2
	local helm = origin:PointToObjectSpace(src.DriverSeat.CFrame.Position)
	local seat = origin:PointToObjectSpace(src.GunnerSeat.CFrame.Position)
	local posts = {}
	local function post(index, pos, fixed)
		local p = logic.post(logic.posts.Patrol[index], 1)
		p.standV, p.faceV = pos, -Vector3.zAxis
		p.fireV, p.fireFaceV = {pos, pos}, {p.faceV, p.faceV}
		p.patrolV, p.seatV, p.seatFaceV, p.canMirror = nil, nil, nil, nil
		p.halfAngle, p.rangeStuds, p.fixed = 180, 90, fixed
		if fixed then p.idle = "IdleSit" end
		table.insert(posts, p)
	end
	post(2, helm + spec.helmOffset, true)
	post(1, seat + spec.gunnerOffset, true)
	if spec.level >= 2 then
		local rifle = Vector3.new(0, deck, helm.Z) + spec.rifleOffset
		post(3, rifle, false)
		posts[3].eyeHeight = 4 -- над бронебортом, с того борта, где стоит стрелок
		posts[3].fireV = { Vector3.new(-rifle.X, deck, rifle.Z), rifle }
	end
	t.jump = Vector3.new(src:GetAttribute("Beam")/2 - spec.jumpOffset.X, deck + spec.jumpOffset.Y,
		helm.Z + spec.jumpOffset.Z)
	for _, d in src:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("ProximityPrompt") or d:IsA("WeldConstraint")
			or d:IsA("Seat") or d:IsA("VehicleSeat") then
			d:Destroy()
		elseif d:IsA("MeshPart") then
			local group = d:GetAttribute("Group")
			if group then t.groups[group] = d end
		end
	end
	Combat.simplifyFloor(src)
	if t.groups.Mechanic then
		t.shoulder = localPoint("MechanicShoulder")
		t.bodyRel = origin:ToObjectSpace(t.groups.Mechanic.CFrame)
		t.armRel = origin:ToObjectSpace(t.groups.MechanicArm.CFrame)
	end
	return origin, posts, t
end

function Combat.bind(t, parts)
	for _, e in parts do
		local group = e.part:GetAttribute("Group")
		if group == "TurretYaw" or group == "TurretPitch" or group == "TurretHousing" then
			table.insert(t.moving, {entry=e, rest=e.rel, yawOnly=group=="TurretYaw"})
		end
	end
end

function Combat.turn(t, dt, point)
	local limit = t.yawLimit or yawLimit
	local d = point - t.axle
	local yaw = math.atan2(-d.X, -d.Z)
	local pitch = math.atan2(d.Y, Vector3.new(d.X, 0, d.Z).Magnitude) - (t.restPitch or 0)
	local minPitch, maxPitch = t.low or low, t.high or high
	t.yaw += math.clamp(math.clamp(yaw, -limit, limit)-t.yaw, -dt*1.9, dt*1.9)
	t.pitch += math.clamp(math.clamp(pitch, minPitch, maxPitch)-t.pitch, -dt*1.2, dt*1.2)
	local swivel = CFrame.new(t.base) * CFrame.Angles(0, t.yaw, 0) * CFrame.new(-t.base)
	local barrel = swivel * CFrame.new(t.axle) * CFrame.Angles(t.pitch, 0, 0) * CFrame.new(-t.axle)
	for _, m in t.moving do m.entry.rel = (m.yawOnly and swivel or barrel) * m.rest end
	t.swivel, t.muzzle, t.barrel = swivel, barrel:PointToWorldSpace(t.tip), barrel
	return math.abs(yaw) <= limit and pitch >= minPitch and pitch <= maxPitch
		and math.abs(t.yaw-yaw) < (t.tolerance or .01) and math.abs(t.pitch-pitch) < (t.tolerance or .01)
end

-- Порог отхода PatrolLogic.badlyDamaged. У запасного RaiderL0 вместо HP
-- всего корпуса считаем число самых крупных панелей, закрывающих 30% площади.
function Combat.raidGoal(b)
	if b.hullMax then return b.hullMax*.75 end
	if not b.damage then return 0 end
	local panels={}
	for _,e in b.parts do
		if e.hullArea and e.hp then table.insert(panels,e) end
	end
	table.sort(panels,function(a,c) return a.hullArea>c.hullArea end)
	local area,goal=0,0
	for _,e in panels do
		area+=e.hullArea
		goal+=e.hp
		if area>=b.damage.totalArea*.3 then break end
	end
	return goal
end

-- Когда катер один, первая очередь показывает угрозу настилу. Затем каждая четвёртая.
function Combat.targetsRaft(p, profile)
	return (p.volley or 0) % 4 == (profile.firstOnRaft and 0 or 3)
end

-- Когда катер один, первая очередь показывает угрозу настилу. Затем каждая четвёртая.
function Combat.targetsRaft(p, profile)
	return (p.volley or 0) % 4 == (profile.firstOnRaft and 0 or 3)
end

-- Ствол должен удерживать ту же цель всю подготовку, включая знак над головой.
function Combat.trigger(p, fire, now, id, raft, profile)
	if p.lock ~= id then
		p:cancelAim()
		p.lock = id
	end
	if not id or now < (p.pauseUntil or 0) then return false end
	if not raft and not fire.claim(p, id, now) then
		p:cancelAim()
		return false
	end
	if (p.burstLeft or 0) == 0 then
		p.aiming, p.burstLeft, p.nextRound = true, profile.rounds, now + 1.6
	end
	if now < p.nextRound then return false end
	p.aiming = false
	p.burstLeft -= 1
	p.nextRound = now + .18
	if p.burstLeft == 0 then
		p.pauseUntil = now + profile.pause
		p.volley = (p.volley or 0) + 1
		fire.cancel(p)
	end
	return true
end

function Combat.repair(b, dt)
	local c = b.civilian
	if not c or c.dead or c.hum.Health <= 0 or c.state ~= "Work" or b.phase ~= "ESCORT"
		or not b.raid or b.hullHP <= 0 or c.model:GetAttribute("OnFire") then return 0 end
	local gain = math.min(b.spec.repairRate * dt, b.spec.repairCap - (b.repaired or 0), b.hullMax - b.hullHP)
	if gain <= 0 then return 0 end
	b.repaired = (b.repaired or 0) + gain
	b.hullHP += gain
	return gain
end

function Combat.launch(b, center)
	if not b.raid or not b.raid.onBoarder or b.phase ~= "ESCORT" or not b.folder.Parent or b:aliveCrew() == 0 then return nil end
	local d = b.originCF:PointToObjectSpace(center)
	if not b.raftRad or d.Magnitude > b:passOffset() + 18 then return false end
	b.boardingUntil = b.age + 1.4
	local side = d.X >= 0 and 1 or -1
	local jump = b.turret and b.turret.jump or Vector3.new(4, 5, 3)
	local from = b.originCF:PointToWorldSpace(Vector3.new(side*jump.X, jump.Y, jump.Z))
	return { from = from, across = b.originCF.RightVector * side * 9 + b.heading * 3, waterY = b.waterY }
end

function Combat.jump(launch, swimY, elapsed)
	local a = math.min(1, elapsed / .75)
	local pos = launch.from + launch.across * a
	return Vector3.new(pos.X, launch.from.Y + (swimY-launch.from.Y)*a + 3*4*a*(1-a), pos.Z)
end

return Combat
