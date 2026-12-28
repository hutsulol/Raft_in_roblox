-- Время и наблюдения подаёт катер. Сценарий воспроизводится по seed.
local Brain = {}
local loader = {"Lift", "Carry", "Lower", "Push", "WipeBrow", "Walk", "Stretch", "LoaderIdle", "LoaderCheck"}
local mechanic = {"Wrench", "Listen", "Walk", "Hammer", "WipeHands", "Scratch", "MechanicIdle", "MechanicCheck", "Hurry"}
local reactions = {
	Notice = "Startle", Warn = "Point", Flee = "Run", Cower = "Duck", Hurt = "Flinch", Grieve = "Grieve",
	Stagger = "Brace", Surrender = "HandsUp", Plead = "Plead", Freed = "Disbelief", Farewell = "Wave",
}
local function roll(b)
	b.seed = b.seed * 16807 % 2147483647
	return b.seed / 2147483647
end
function Brain.new(seed, isLoader)
	local b = {seed = math.max(1, seed % 2147483647), loader = isLoader, step = 0, untilT = 0, quiet = 0}
	b.brave, b.lazy = roll(b) > .5, roll(b) > .5
	b.delay = (b.brave and .3 or .2) + roll(b) * .09
	return b
end

function Brain.tick(b, t, sense, clips)
	local function play(state, clip, duration)
		clip = clip or reactions[state]
		if state ~= "Work" then b.step = 0 end
		b.entered, b.state, b.clip = t, state, clip
		b.untilT = t + (duration or clips[clip].length)
		b.serial = (b.serial or 0) + 1
	end
	local function joy()
		return (b.loader and "LoaderJoy" or "MechanicJoy") .. (roll(b) < .5 and "A" or "B")
	end
	if sense.force then
		if b.forced ~= sense.force then
			local key = sense.force
			local clip = ({Work = b.loader and "Lift" or "Wrench", Joy = joy(), Rest = "Yawn", Peek = "PeekLeft"})[key]
			if clips[key] then clip = key end
			if not clip and not reactions[key] then return false end
			play(key, clip, math.huge)
			b.forced = key
		end
		return true
	elseif b.forced then b.forced, b.state, b.untilT = nil, nil, 0 end
	local done = t >= b.untilT
	if sense.freed then
		if not b.freed then
			b.freed = true
			play("Freed")
		elseif done then
			if b.state == "Freed" then play("Joy", joy(), 4.6)
			elseif b.state == "Joy" then play("Thanks", "Thanks")
			elseif b.state == "Thanks" then play("Farewell")
			else b.finished = true end
		end
		return
	end
	if sense.defeated then
		if not b.surrendered then
			b.surrendered = true
			play("Surrender")
		elseif done then
			if sense.close and b.state ~= "Plead" then play("Plead")
			else play("Surrender", roll(b) < .68 and "Tremble" or "LookAround", 1.7 + roll(b)) end
		end
		return
	end
	if sense.shot and sense.shot > (b.heard or -1) then
		b.heard = sense.shot
		b.quiet = sense.shot + (b.brave and 3.6 or 5)
		if not b.react then b.react = sense.shot + b.delay end
	end
	if sense.fire or sense.boarded then
		if not b.danger then
			b.danger = t
			b.react = b.react or t+b.delay
			b.heard = t
		end
		b.quiet = math.max(b.quiet,t+2)
	else b.danger = nil end
	if t < (b.lock or 0) or (b.react and t < b.react and b.state) then return end
	if sense.warn and sense.warn ~= b.warn and t >= sense.warn + b.delay then
		b.react = nil
		b.warn = sense.warn
		play("Warn")
		b.lock = b.untilT
	elseif sense.loss and sense.loss ~= b.loss and t >= sense.loss + b.delay then
		b.loss = sense.loss
		play("Grieve")
		b.lock = b.untilT
	elseif b.react and t >= b.react and t < b.quiet then
		b.react = nil
		if t-b.heard >= .85 then play("Cower","Cower")
		elseif b.state == "Peek" then play("Cower")
		elseif sense.hurt and t - sense.hurt < .8 then play("Hurt")
		elseif b.state ~= "Cower" and b.state ~= "Flee" then play("Notice")
		else return end
		b.lock = b.untilT
	elseif t < b.quiet then
		if b.state == "Cower" and t > (b.heard or t) + 2 and not sense.fire and not sense.boarded then
			play("Peek", roll(b) < .5 and "PeekLeft" or "PeekRight")
		elseif b.state == "Peek" and not done then return
		elseif b.state == "Flee" and sense.moving then return
		elseif b.state == "Cower" and not done then return
		elseif b.state == "Cower" and b.clip == "Duck" then play("Cower", "Cower")
		elseif sense.route and b.fled ~= b.heard and b.state ~= "Flee" then
			b.fled = b.heard
			play("Flee")
		else play("Cower", b.state == "Cower" and "Cower" or "Duck") end
	elseif sense.stagger and t >= (b.braced or 0) then
		play("Stagger")
		b.lock, b.braced = b.untilT, t + 6 + roll(b)*3
	elseif sense.seen and not b.seen and not sense.island then
		b.seen = true
		play("Notice")
		b.lock = b.untilT
	elseif b.state == "Work" and t-b.untilT > 1 then
		b.step = 0
		play("Work", b.loader and "LoaderIdle" or "MechanicIdle")
	elseif (done and not sense.moving) or (b.state ~= "Work" and b.state ~= "Rest" and b.state ~= "Turn") then
		b.react = nil
		local chain = b.loader and loader or mechanic
		if b.step == #chain or (b.step == 4 and b.lazy and roll(b) < .65) then
			b.step = 0
			play("Rest", roll(b) < .5 and "Lean" or "Yawn", b.lazy and 4 or 2.4)
		else
			b.step += 1
			local taskName = chain[b.step]
			if not sense.route and (taskName == "Walk" or taskName == "Hurry") then
				taskName = roll(b) < .5 and "TurnLeft" or "TurnRight"
			end
			play("Work", taskName)
		end
	end
	if not sense.seen then b.seen = nil end
end
return Brain
