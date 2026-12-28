-- Раскадровка для съёмки в Studio и запекания в Lune. Время физики в секундах.
local Show = { duration = 28, cut = 12.5 }
local V, C = Vector3.new, CFrame.new
local function smooth(u)
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

function Show.rig(model)
	local j = {}
	for _, m in model:GetDescendants() do
		if m:IsA("Motor6D") then
			local key = m.Name == "RootJoint" and "Root" or m.Name:gsub(" ", "")
			j[key] = { m.C0, m.C1 }
		end
	end
	return { r6 = true, k = 1, floor = 3, j = j }
end

function Show.sequence(rig, motion, flight)
	local release = 9 + motion.RELEASE
	local from = flight.origin(C(0, 3, 0))
	local target = V(0, 3, -31)
	local vel, travel = flight.launch(from, target)
	local pitch = math.deg(math.asin(vel.Unit.Y))
	local hit = release + travel
	local back, catch = hit + flight.STUCK, hit + flight.STUCK + flight.RETURN
	local impact = CFrame.lookAt(target, target + vel - V(0, flight.GRAVITY * travel, 0))
	local function speed(t)
		return 6 * smooth((t - 1.5) / .4) + 10 * smooth((t - 3.4) / .5) - 16 * smooth((t - 4.95) / .55)
	end
	local distance, phase = { [0] = 0 }, { [0] = 0 }
	for i = 1, 660 do
		local v = speed((i - .5) / 120)
		distance[i] = distance[i-1] + v / 120
		phase[i] = phase[i-1] + motion.cadence(v) * math.min(v / 1.5, 1) / 120
	end
	local function sample(t)
		local i = math.min(math.round(t * 120), 660)
		local base = motion.locomotion("spear", phase[i], 0, -speed(t), t)
		local clip, start, label
		if t < 5.85 then
			label = t < 1.5 and "Стойка" or t < 3.4 and "Шаг" or t < 5.4 and "Бег" or "Стойка"
		elseif t < 7 then clip, start, label = "SpearStab", 5.85, "Укол"
		elseif t < 9 then clip, start, label = "SpearDraw", 7, "Прицел"
		elseif t < 9 + motion.clips.SpearThrow.length then
			clip, start, label = "SpearThrow", 9, "Бросок"
		elseif t < catch then
			clip, start = "SpearHaul", 9 + motion.clips.SpearThrow.length
		else clip, start, label = "SpearCatch", catch, t < catch + .9 and "Ловля" or "Стойка" end
		local pose = base
		if clip then
			local dt = t - start
			local c = motion.clips[clip]
			if dt < c.length or c.loop then
				pose = motion.sample(clip, dt)
				if clip == "SpearDraw" or clip == "SpearThrow" and dt < .2 then
					pose = motion.pitch(pose, pitch)
				end
				if dt < .09 then pose = motion.mix(sample(start - .001), pose, smooth(dt / .09)) end
			elseif clip == "SpearDraw" then
				pose = motion.pitch(motion.locomotion("aim", phase[i], 0, 0, t), pitch)
			end
		end
		return pose, label, distance[660] - distance[i]
	end
	return function(clock)
		local side = clock >= Show.cut
		local t = side and clock - Show.cut or clock
		-- Повтор сбоку: две секунды вокруг броска при 40 % скорости.
		local slow = side and t >= 8.8 and t < 13.8
		if side then t -= math.clamp(t - 8.8, 0, 5) * .6 end
		local pose, label, z = sample(t)
		local r = motion.solve(rig, pose)
		local root = C(0, 3, z)
		local weapon = root * r.weapon
		local grip = weapon.Position
		if t >= release and t < hit then
			weapon, label = flight.flying(from, vel, t - release), "Полёт"
		elseif t >= hit and t < back then
			weapon, label = flight.stuck(impact, t - hit, travel * 5), "Попадание"
		elseif t >= back and t < catch then
			local stuck = flight.stuck(impact, flight.STUCK, travel * 5)
			weapon, label = flight.returning(stuck, weapon, (t - back) / flight.RETURN), "Возврат"
		end
		local focus = V(.85, 2.85, z - .9)
		local eye = V(4.85, 5.6, z + 8.6)
		if side then
			eye, focus = V(10.65, 4.45, z - 2.5), V(.65, 2.85, z - .6)
			if t >= release and t < catch - .04 then
				local follow = math.max(-weapon.Z - 1.18, 0) + 1.65 * smooth((-weapon.Z - 20) / 7)
				local lift = smooth(follow / 8) * math.max(weapon.Y - 3.2, 0)
				focus += V(0, lift, 0)
				eye += V(0, lift, 0)
				eye, focus = eye - V(0, 0, follow), focus - V(0, 0, follow)
			end
		end
		return {
			t = t, side = side, slow = slow, label = label, root = root, parts = r.parts,
			weapon = weapon, grip = grip, other = root * r.other, hold = pose.og,
			rope = t >= release and t < catch, pirate = C(target + V(0, 0, -.5)) * CFrame.Angles(0, math.pi, 0),
			camera = CFrame.lookAt(eye, focus), fov = 40,
		}
	end
end
return Show
