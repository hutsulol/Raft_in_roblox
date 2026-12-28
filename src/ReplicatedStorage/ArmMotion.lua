-- Кадр в системе корня, в студах стандартного R6. gun и группы — полные
-- преобразования из системы экспорта. Один и тот же кадр для клиента и запекания.
local Motion = require(script.Parent:WaitForChild("WeaponMotion"))
local A = {}
-- У винтовок ладонь прижимается к рукоятке сверху краем бруска R6.
-- ППШ и ПКМ имеют метку второй руки на барабане и коробе соответственно.
local stocked = { Uzi=true, PPSh=true, AK=true, M4=true, Rem=true, SVD=true, PKM=true }
local C, V = CFrame.new, Vector3.new
local function rot(x, y, z)
	return CFrame.fromEulerAnglesYXZ(math.rad(x), math.rad(y), math.rad(z))
end
local function ease(t, a, b)
	local u = math.clamp((t - a) / (b - a), 0, 1)
	return u * u * (3 - 2 * u)
end
local function pulse(t, a, b, c)
	return ease(t, a, b) - ease(t, b, c)
end
local function about(point, turn)
	return C(point) * turn * C(-point)
end
local function extent(cf, half)
	local x, y, z = cf.RightVector, cf.UpVector, cf.LookVector
	return V(math.abs(x.X), math.abs(x.Y), math.abs(x.Z)) * half.X
		+ V(math.abs(y.X), math.abs(y.Y), math.abs(y.Z)) * half.Y
		+ V(math.abs(z.X), math.abs(z.Y), math.abs(z.Z)) * half.Z
end

-- Примеряем реальные габариты неподвижных мешей к голове и торсу до привязки рук.
-- Выдвигаем вперёд весь хват, поэтому ствол не поворачивается вокруг лица.
local function clear(g, m, p)
	local body = C(p.px, p.py - 1, p.pz) * rot(p.hx,p.hy,p.hz) * rot(p.cx,p.cy,p.cz) * C(0,1,0)
	local head = body * V(0,1,0) + rot(p.lp,p.ly,0) * V(0,.5,0)
	local torsoHalf = extent(body, V(1,1,.5))
	local headHalf = extent(rot(p.lp,p.ly,0), V(1,.5,.5))
	local dz = math.max(0, (g * m.Muzzle).Z - head.Z + headHalf.Z + .25)
	local function avoid(center, size, pos, half)
		local delta = pos - center
		if math.abs(delta.X) < size.X + half.X + .04 and math.abs(delta.Y) < size.Y + half.Y + .04 then
			dz = math.max(dz, delta.Z + size.Z + half.Z + .06)
		end
	end
	for _, box in m.boxes do
		local cf = g * box.cf
		local half = extent(cf, box.half)
		avoid(body.Position, torsoHalf, cf.Position, half)
		avoid(head, headHalf, cf.Position, half)
	end
	return g - V(0,0,dz)
end

-- Угол прицела ограничен передним сектором и одинаков на сервере и при показе.
function A.angles(dir)
	return math.deg(math.asin(math.clamp(dir.Y,-1,1))), math.deg(math.atan2(-dir.X,-dir.Z))
end

local function stance(d, m, a, p, reload)
	local id, now = d.id, a.clock
	local pitch, yaw = A.angles(a.dir or -Vector3.zAxis)
	local fire, inspect = a.fire or 10, a.inspect or 10
	-- Encore, Watch: Lift → Back → Follow на 23%, 44%, 72% интервала.
	-- Кисти уже возвращаются, когда грудь ещё принимает импульс.
	local beat = fire / math.min(.23, 1/d.rate)
	local kick = pulse(beat,0,.23,.79) - .08*pulse(beat,.72,.92,1.37)
	local back = pulse(beat,.02,.44,1.06)
	local chin = pulse(beat,.29,.72,1.21) - .23*pulse(beat,0,.23,.48)
	local check = pulse(inspect, 0, .42, 1.65)
	local lean = ease(reload,0,.15) - ease(reload,.84,1)
	local aim = math.max(a.aim or 0, 1 - ease(fire, .2, .47)) * (1 - lean) * (1 - check)
	local run = math.clamp((a.speed - 7) / 8, 0, 1) * (1 - aim) * (1 - lean)
	local bob = math.sin(a.phase * 4 * math.pi) * math.min(1, a.speed / 4)
	local breath = math.sin(now * 1.7)
	local short = d.slide or id == "Piton"
	local q = d.timings
	local belt = q.belt or q.back or .35
	local wind = pulse(reload,0,.058,.17)
	local shift = pulse(reload,.04,belt,.84)
	local look = ease(reload,0,.1)-ease(reload,.74,.96)
	local settle = pulse(reload,.85,.948,1)
	local heavy = math.clamp(d.kick/9,.5,1.4)
	p.hy, p.cy = -10 + 3*run - 5*wind + 8*shift, -12 + 7*lean + 3*back - 6*shift
	p.cx, p.cz = -4 - 6*run + 3*back*heavy - 7*shift + 2*settle, 3*shift - 2*wind + 1.4*chin
	p.ly, p.lp = yaw*aim + 12*check + 15*shift - 9*look, pitch*aim - 17*look - 6*shift - 9*check + 2.4*chin
	p.px += .065*wind - .15*shift + .04*settle
	p.pz += .07*back*heavy - .09*shift
	p.py += .09 - .055*lean - .085*shift + .026*chin
	local x = (short and .45 or .71) - .21 * aim + .21 * run - .16 * lean
	local tubeTurn = 0
	local y = .32 + .44 * aim - .32 * run + .19 * lean + .28 * check + .026 * breath + .06 * bob
	local z = (short and -1.6 or -1.29) - .17 * aim + .1 * kick - .13 * check
	if stocked[id] then
		-- Сместить приклад к правому плечу, не меняя ось прицеливания.
		x += .43 * aim + .17 * (1-aim) * (1-lean)
		y += .09 + .08 * (1-aim)
		p.cy += 10 * aim
		z += .15 * aim
	end
	if id == "RPG" then
		-- Развернуть срез трубы к левой руке, прежде чем подать ракету.
		local draw = ease(reload,0,.115) - ease(reload,.876,1)
		tubeTurn = ease(reload,.105,.29) - ease(reload,.72,.89)
		x, y, z = 1.68 - .42*tubeTurn, .88 + .14*aim - .34*lean, -1.66 - 1.78*draw + 1.08*tubeTurn
		p.cy -= 11
	end
	local tilt = -13 * (1 - aim) - 19 * run + pitch * aim + d.kick * kick
	local swivel = 12 * (1 - aim) + yaw * aim + 14 * run
	local roll = -5 - 8 * run + 5 * aim
	if id == "RPG" then swivel = yaw * aim end
	x += .08*wind - .09*shift + .045*settle
	y += .04*wind - .04*shift
	z += .055*back - .09*wind
	roll += 7*wind - 6*shift + 4*settle
	local set = q.seat and pulse(reload,q.seat-.07,q.seat,q.seat+.06) or 0
	local take = q.drop and pulse(reload,q.drop-.11,q.drop,q.belt) or 0
	y += .09 * set - .07 * take
	p.cx += 2 * set - 3 * take
	tilt += (id == "Piton" and 42 or id == "Rem" and 4 or 23) * lean + 17 * check + 4 * set - 5 * take
	swivel += (id == "RPG" and 59*tubeTurn or 10*lean) + 27 * check
	roll += (id == "Rem" and 50 or id == "PKM" and -12 or stocked[id] and -23 or -46) * lean
		+ check * (64 - 97 * ease(inspect,.58,1.04))
	local g = C(x, y + p.py, z) * rot(tilt,swivel,roll) * C(-m.Palm)
	return clear(g, m, p)
end

local function magazine(f, d, m, t, belt)
	local id, g, q = d.id, f.gun, d.timings
	local pivot = m.Magazine
	local drum, box = id == "PPSh", id == "PKM"
	local rock = id == "AK" and 36 or id == "SVD" and 21 or drum and 12 or 0
	local low = box and .85 or drum and .72 or (d.slide or id=="Uzi") and .86 or .59
	local hold = m.magGrip or pivot - V(0,low * .48,0)
	local function loose(u)
		return g * C(box and -.32*u or 0, -low*u, -rock*.008*u)
			* about(pivot, rot(rock*u, 0, (drum and -24 or 0)*u))
	end
	local out = loose(ease(t,q.drop-.11,q.drop))
	local fresh = C(belt) * rot(12,18,-22) * C(-hold)
	local feed = fresh:Lerp(loose(1), ease(t,q.belt,q.seat-.08))
	local arc = pulse(t,q.belt,(q.belt+q.seat-.08)/2,q.seat-.08)
	feed += V(-.15,-.08,-.14)*arc
	feed = feed:Lerp(g, ease(t,q.seat-.08,q.seat))
	feed *= C(0,.045*pulse(t,q.seat-.025,q.seat,q.seat+.045),0)
	f.groups.Magazine = t < q.drop and out or feed
	f.hide.Magazine = t >= q.drop and t < q.belt
	f.drop = loose(1)
	local left = f.left:Lerp(out * hold, ease(t,box and q.open or 0,q.drop-.11))
	if t >= q.drop then
		left = (loose(1) * hold):Lerp(feed * hold, ease(t,q.drop,q.belt))
	end
	f.left = left:Lerp(f.left, ease(t,q.seat+.02,q.seat+.12))
end

local function reloadParts(f, d, m, t, elapsed, count, fit)
	local g, id, q = f.gun, d.id, d.timings
	local belt = fit and fit.belt or V(-.91,-.81,-.77)
	local grip = f.left
	local function move(name, cf) f.groups[name] = cf return cf * m[name] end
	if id == "Rem" then
		belt = fit and fit.belt or V(-.68,-.68,-1.02)
		local endLoad = q.enter + count * q.shell
		local loop = math.clamp((elapsed - q.enter) / q.shell, 0, count)
		local u = loop % 1
		local load = g * C(0,-.17,.29)
		local from = C(belt) * g.Rotation * rot(-24,0,0) * C(-m.Shell)
		local reach = loop >= 1 and .455 or 0
		local shell = from:Lerp(load,ease(u,reach,.90)):Lerp(g,ease(u,.76,1))
		f.hide.Shell = elapsed < q.enter or elapsed >= endLoad
		local hand = move("Shell", shell)
		local pump = pulse(elapsed-endLoad,.04,.32,q.pump-.08)
		f.groups.Pump = g * C(0,0,.36*pump)
		f.groups.Bolt = g * C(0,0,.26*pump)
		local support = f.groups.Pump * m.Grip2
		if elapsed < q.enter then f.left = grip:Lerp(belt,ease(elapsed,0,q.enter))
		elseif elapsed >= endLoad then f.left = (g*m.Shell):Lerp(support,ease(elapsed,endLoad,endLoad+.16))
		else
			f.left = loop >= 1 and (g*m.Shell):Lerp(hand,ease(u,0,reach)) or hand
			if u < reach then f.hide.Shell = true end
		end
	elseif id == "Piton" then
		local open = ease(t,.06,q.open) - ease(t,q.shut-.075,q.shut)
		local center = m.cylinderCenter or m.Cylinder
		local hinge = m.Cylinder
		-- У импорта с pivot по центру ось откидывания восстанавливаем слева снизу.
		if (center-hinge).Magnitude < .05 then hinge = center + V(-.195,-.195,0) end
		local cyl = g * about(hinge,rot(0,0,90*open))
		f.groups.Cylinder = cyl
		local at = cyl * center
		local grab = at + g.RightVector * -.12
		local hand = grip:Lerp(grab,ease(t,0,.12))
		hand = hand:Lerp(belt,ease(t,q.eject,q.belt))
		local loader = belt:Lerp(at + g.LookVector * -.34,ease(t,q.belt,q.seat-.07))
		loader = loader:Lerp(at,ease(t,q.seat-.07,q.seat))
		if t >= q.belt then hand = loader end
		f.left = hand:Lerp(grip,ease(t,q.shut,1))
		if t >= q.belt and t < q.seat then f.loader = C(loader)*g.Rotation end
		f.cases = C(at)*g.Rotation
	elseif id == "RPG" then
		local back = C(-1.4,1.27,.79) * rot(72,0,-12) * C(-m.Rocket)
		local over = C(-2.32,1.78,-.42) * rot(52,12,-9) * C(-m.Rocket)
		local side = C(-1.7,1.55,-1.7) * rot(30,18,0) * C(-m.Rocket)
		if fit then back,over,side = fit.back,fit.over,fit.side end
		local rocket = back:Lerp(over,ease(t,q.back,.36)):Lerp(side,ease(t,.36,q.clear))
		rocket = rocket:Lerp(g*C(0,0,fit and -.65 or -1.29),ease(t,q.clear,q.align))
		rocket = rocket:Lerp(g,ease(t,q.align,q.seat))
		f.hide.Rocket = t < q.back
		local hand = move("Rocket",rocket)
		local reach = grip:Lerp(fit and fit.reach or V(-1.56,.91,-1.73),ease(t,0,.135))
		reach = reach:Lerp(over*m.Rocket,ease(t,.135,.201))
		f.left = reach:Lerp(hand,ease(t,.201,q.back)):Lerp(grip,ease(t,q.seat,1))
	else
		magazine(f,d,m,t,belt)
		local c = q.charge
		local tug = pulse(t,c-.065,c,c+.047)
		if d.slide or id == "M4" then
			local key = d.slide and "Slide" or "Bolt"
			local lock = f.empty and 1 - ease(t,c,c+.037) or 0
			f.groups[key] = g*C(0,0,lock*(d.slide or d.bolt))
			local slap = g * (m[key] + V(-.16,0,.02))
			local tap = pulse(t,q.seat+.02,c,c+.11)
			f.left = f.left:Lerp(slap,tap)
			if id=="M4" then
				f.left -= g.RightVector*(.51*tap*(1-tap))
				f.tap = ease(t,q.seat-.025,c-.055)-ease(t,c+.045,c+.165)
			end
		else
			local bolt = move("Bolt",g*C(0,0,d.bolt*tug))
			local reach = ease(t,c-.15,c-.065) - ease(t,c,c+.09)
			if id == "Uzi" then
				f.left = f.left:Lerp(bolt + g.UpVector*.11 - g.RightVector*.145,reach)
				f.left -= g.RightVector*(.85*reach*(1-reach))
				f.tap = ease(t,c-.225,c-.115)-ease(t,c+.055,c+.16)
			else
				f.right = f.right:Lerp(bolt + g.RightVector*.12,reach)
				f.right += g.RightVector*(.69*reach*(1-reach))
				f.pull = reach
			end
		end
		if id == "PKM" then
			local opening = ease(t,.04,q.open) - ease(t,q.shut-.085,q.shut)
			local top = g * about(m.Cover,rot(-83*opening,0,0))
			f.groups.Cover = top
			local lid = top * (m.Cover + V(-.17,0,.42))
			local cover = pulse(t,0,q.open,.2) + pulse(t,.69,.76,.85)
			f.left = f.left:Lerp(lid,cover)
			f.left -= g.RightVector*(.37*cover*(1-cover))
			local pull = ease(t,q.seat,q.feed)
			f.hide.Belt = t >= q.open and t < q.seat
			f.groups.Belt = g*C(-.51*(1-pull),0,0)
			local link = f.groups.Belt * ((m.Belt or m.Bolt)-V(.17,0,0))
			local feed = pulse(t,q.seat,q.feed,.74)
			f.left = f.left:Lerp(link,feed)
			f.tap = ease(t,0,.065)-ease(t,.18,.27)+ease(t,.54,.63)-ease(t,.81,.9)
		end
	end
end

-- Общая механика предмета. Риги независимо задают положение оружия и контакты.
function A.mechanism(d,m,a,g,t,fit)
	local f = { gun=g, groups={}, hide={}, right=g*m.Palm, left=g*m.Grip2, empty=a.ammo==0 }
	local fire = a.fire or 10
	local cycle = pulse(fire,0,.029,math.min(.115,.88/d.rate))
	if d.slide or d.bolt then
		local lock = f.empty and (d.slide or d.id=="M4") and ease(fire,0,.029) or 0
		f.groups[d.slide and "Slide" or "Bolt"] = g*C(0,0,(d.slide or d.bolt)*math.max(lock,cycle))
	end
	if m.Hammer then
		f.groups.Hammer = g * about(m.Hammer,rot(36*math.max(cycle,pulse(a.click or 10,0,.055,.12)),0,0))
	end
	if d.id == "Rem" then
		f.hide.Shell = true
		f.groups.Pump = g*C(0,0,.36*pulse(fire,.19,.4,.63))
		f.groups.Bolt = g*C(0,0,.26*pulse(fire,.19,.4,.63))
		f.left = f.groups.Pump*m.Grip2
	elseif d.id == "RPG" then
		f.hide.Rocket = f.empty and fire >= .14
		if fire < .14 then f.groups.Rocket = g*C(0,0,-fire*35) end
	elseif d.id == "Piton" then
		f.groups.Cylinder = g * about(m.cylinderCenter or m.Cylinder,rot(0,0,60*ease(fire,0,.13)))
	end
	if a.reload then reloadParts(f,d,m,t,a.reload,a.count,fit) end
	return f
end

function A.sample(d, m, a)
	local p = Motion.locomotion("aim",a.phase,a.vx or 0,a.vz or -a.speed,a.clock)
	local q = d.timings
	local duration = q.shell and q.enter + (a.count or 0)*q.shell + q.pump or d.reload
	local t = a.reload and math.clamp(a.reload/duration,0,1) or 0
	local g = stance(d,m,a,p,t)
	local f = A.mechanism(d,m,a,g,t)
	if stocked[d.id] or d.id=="RPG" then
		-- Локальная точка контакта на каждой руке. У затвора опора переходит
		-- с верхнего края на внутреннюю грань, рука обходит коробку справа.
		p.pull, p.tap = ease(f.pull or 0,0,.43),f.tap or 0
		p.rightContact = V(-.08-.42*p.pull,-.95,-.47+.16*p.pull)
		p.leftContact = V(.42+.08*p.tap,-.94,-.49)
		p.receiver = g.Rotation * rot(90,0,0)
		p.handUp = g.UpVector:Lerp(Vector3.yAxis, d.id=="RPG" and .85 or .16).Unit
	elseif d.slide or d.id=="Piton" then
		p.rightContact = V(-.1,-.97,-.31)
		p.leftContact = V(.28,-.96,-.24)
		p.handUp = Vector3.yAxis
	end
	p.gx,p.gy,p.gz = f.right.X,f.right.Y,f.right.Z
	p.ox,p.oy,p.oz = f.left.X,f.left.Y,f.left.Z
	p.og = 0
	f.pose = p
	return f
end

return A
