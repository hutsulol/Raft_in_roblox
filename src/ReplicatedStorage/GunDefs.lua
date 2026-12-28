-- Один цикл от нажатия до следующего нажатия, включая подготовку и очередь.
-- Углы в градусах, скорость в студ/с. Цена — первая звезда, unlock — покупка в лобби.
local Guns = { order = {}, byId = {}, icons = {} }
Guns.defense = if script then require(script.Parent:WaitForChild("DefenseDefs")) else require("./DefenseDefs")
local function gun(id, title, icon, stars, price, damage, reload, speed, gravity, range, spread, effect, sound, tint, camera, extra)
	local d = extra or {}
	d.extra = d.extra == true
	d.model, d.shell, d.title = id, "Bullet_" .. id, title
	d.icon, d.stars, d.price = icon == 0 and "" or "rbxassetid://" .. tostring(icon), stars, price
	d.damage, d.reload, d.speed, d.gravity, d.range, d.spread = damage, reload, speed, gravity, range, spread
	d.effect, d.sound, d.tint, d.camera = effect, sound, tint, camera
	d.count, d.interval, d.charge = d.count or 1, d.interval or 0, d.charge or 0
	d.yaw, d.low, d.high = d.yaw or 75, d.low or -25, d.high or 42
	Guns.byId[id], Guns.icons[id] = d, d.icon
	table.insert(Guns.order, id)
end

gun("Cannon", "Бульдог", "118236242385241", .5, 120, 100, 2.5, 165, 72, 300, .12,
	"ball", "cannon", 0xffc164, 1, {push=19})
gun("MagmaCannon", "Горнило", "97658619335375", .5, 200, 100, 2.8, 145, 68, 265, .18,
	"lava", "magma", 0xff661e, .9, {burn=12, ticks=3, pool=8, unlock=30000})
gun("Big_Magma_Cannon", "Вулкан", "90669361199026", 2, 300, 200, 3.8, 152, 64, 305, .12,
	"blast", "shipFire", 0xff471b, 1.65, {charge=.5, radius=18, burn=24, ticks=3})
gun("Pulemet_lvl_1", "Трещотка", "106277044945645", 1.5, 220, 15, 2.15, 365, 0, 210, 1.3,
	"burst", "woodShot", 0xffdd66, .18, {charge=.28, count=9, interval=.088, seat=true, heat=.9, yaw=115})
gun("Pulemet_lvl_2", "Кофемолка", "79105833790080", 3, 350, 35, 4.8, 410, 0, 235, 1.7,
	"storm", "mgShot", 0xffa93e, .23, {charge=.42, count=16, interval=.056, seat=true, yaw=115, unlock=10000})
gun("Ballista", "Китобой", 0, 1.5, 220, 130, 2.6, 215, 54, 300, .06,
	"rope", "sabreWhoosh", 0x54daca, .55, {extra=true, slow=.5, duration=2.2, unlock=15000})
gun("Mortar", "Жаба", 0, 1.5, 240, 150, 3, 118, 76, 195, .15,
	"lob", "mortar", 0xb5ff62, .85, {extra=true, charge=.26, radius=15, low=46, high=84, rest=48, unlock=20000})
gun("IceCannon", "Пингвин", 0, 1.5, 240, 40, 1.35, 95, 0, 54, 16,
	"ice", "frostBreath", 0x88ecff, .16, {extra=true, slow=.6, duration=1.8, freeze=.55, charge=.8, unlock=25000})
gun("FireworkBattery", "Фейерверк", 0, 3, 350, 40, 3.25, 115, 0, 200, 7,
	"fan", "rocket", 0xff71b3, .32, {extra=true, count=5, interval=.13, turn=1.15, robux=499})
gun("StormBeacon", "Грозовой маяк", 0, 3, 350, 70, 3.4, 600, 0, 160, 0,
	"chain", "thunder", 0xbe99ff, .68, {extra=true, charge=.48, jumps=3, jumpRange=36, robux=699})
gun("Deffender", "Ёж", "86928740553428", .5, 150, 0, 1.65, 285, 0, 145, 6,
	"aa", "intercept", 0x42dbff, .35, {count=3, interval=.17, turn=8, yaw=180, high=85, fuse=6})

-- Отдельная полка тира. В основной игре доступность определяет сервер по чеку.
if Guns.defense.enabled or Guns.defense.range then
	gun("Bofors","Спарка",0,3,0,52,2.9,410,0,260,.4,"burst","woodShot",0xffcb74,1,
		{extra=true,robux=399,count=8,interval=.16,intercept=4,fuse=4})
	gun("Rockets","Залп",0,3,0,38,5.2,173,0,220,.6,"blast","rocket",0xff9644,1,
		{extra=true,robux=699,count=12,interval=.095,radius=8,turn=1.35})
	gun("Phalanx","Шквал",0,3,0,22,3.6,480,0,240,.55,"storm","mgShot",0xffca63,.2,
		{extra=true,robux=899,count=24,interval=.058,charge=.28,intercept=8,fuse=6})
	gun("Battleship","Линкор",0,3,0,199,4.6,185,63,340,.1,"blast","shipFire",0xff8844,1.8,
		{extra=true,robux=1199,count=2,interval=.18,radius=14,raftOnly=true})
	local function paid(id,size,shell,y,z)
		local d=Guns.byId[id]
		d.size,d.shellSize,d.productId=size,shell,Guns.defense.products[id]
		d.axis,d.muzzle,d.post={0,3.22,-.45},{0,y,z},{0,.375,3.32}
		d.receiptOnly=true
		d.icon="rbxasset://RaftGunsLocal/icons/"..id..".png"
		Guns.icons[id]=d.icon
	end
	paid("Bofors",{3.852,3.73,5.176},{.3477,.3477,1.335},3.22,-3.67)
	paid("Rockets",{3.7532,3.8487,3.7532},{.5374,.5374,1.68},3.856576,-2.12722)
	paid("Phalanx",{3.6544,5.02,4.8422},{.2092,.22,.9},3.32,-3.5)
	paid("Battleship",{3.9658,4.305,5.5529},{.6277,.6277,1.32},2.92,-4.05)
end

-- Размеры и положения маркеров из JSON, оси Roblox (X, Z, Y), вперёд −Z.
Guns.deck = {10, 6.417, 10}
do
	local d = Guns.byId.Ballista
	d.size, d.shellSize = {7.2942, 3.865, 5.833}, {0.3217, 0.2162, 1.2029}
	d.axis, d.muzzle, d.post = {0, 3.22, -0.45}, {0, 3.75, -3.9}, {0, 0.375, 3.32}
end
do
	local d = Guns.byId.Big_Magma_Cannon
	d.size, d.shellSize = {4.43, 5.1264, 5.0722}, {1.0716, 1.07, 0.8968}
	d.axis, d.muzzle, d.post = {0, 3.22, -0.45}, {0, 3.22, -3.14}, {0, 0.375, 3.32}
end
do
	local d = Guns.byId.Cannon
	d.size, d.shellSize = {3.8882, 3.7521, 4.9428}, {0.7785, 0.7785, 0.7453}
	d.axis, d.muzzle, d.post = {0, 3.22, -0.45}, {0, 3.22, -2.93}, {0, 0.375, 3.32}
end
do
	local d = Guns.byId.Deffender
	d.size, d.shellSize = {4.2134, 4.8245, 3.96}, {0.6319, 0.6319, 1.455}
	d.axis, d.muzzle, d.post = {0, 3.22, -0.45}, {0, 4.950468, -1.781738}, {0, 0.375, 3.32}
end
do
	local d = Guns.byId.FireworkBattery
	d.size, d.shellSize = {7.6431, 5.3768, 4.1461}, {0.3923, 0.3923, 1.1743}
	d.axis, d.muzzle, d.post = {0, 3.22, -0.45}, {0, 4.520553, -0.620178}, {0, 0.375, 3.32}
end
do
	local d = Guns.byId.IceCannon
	d.size, d.shellSize = {3.84, 4.495, 4.01}, {0.6582, 0.76, 1.11}
	d.axis, d.muzzle, d.post = {0, 3.22, -0.45}, {0, 2.78, -2.97}, {0, 0.375, 3.32}
end
do
	local d = Guns.byId.MagmaCannon
	d.size, d.shellSize = {4.2282, 4.7485, 4.095}, {0.7785, 0.7785, 0.7453}
	d.axis, d.muzzle, d.post = {0, 3.22, -0.45}, {0, 3.22, -2.75}, {0, 0.375, 3.32}
end
do
	local d = Guns.byId.Mortar
	d.size, d.shellSize = {4.1655, 4.6989, 4.1646}, {0.7785, 1.0725, 0.7453}
	d.axis, d.muzzle, d.post = {0, 3.22, -0.45}, {0, 4.1415, -1.279722}, {0, 0.375, 3.32}
end
do
	local d = Guns.byId.Pulemet_lvl_1
	d.size, d.shellSize = {4.0798, 4.17, 6.615}, {0.4755, 0.5, 1.02}
	d.axis, d.muzzle, d.post = {0, 3.22, -0.45}, {0, 3.22, -3.79}, {0, 2.46, 1.8}
end
do
	local d = Guns.byId.Pulemet_lvl_2
	d.size, d.shellSize = {4.6321, 4.275, 7.005}, {0.4755, 0.5, 1.02}
	d.axis, d.muzzle, d.post = {0, 3.22, -0.45}, {0, 3.22, -4.17}, {0, 2.46, 1.8}
end
do
	local d = Guns.byId.StormBeacon
	d.size, d.shellSize = {4.86, 5.0409, 3.86}, {0.7326, 1.2722, 0.39}
	d.axis, d.muzzle, d.post = {0, 3.22, -0.45}, {0, 4.74, -1.66}, {0, 0.375, 3.32}
end

-- До открытия старших рецептов платный ствол ограничен темпом доступной роли.
function Guns.power(d,day)
	if not d.receiptOnly or Guns.defense.range then return d.damage end
	local id=if d.intercept then (day>=18 and "Pulemet_lvl_2" or "Pulemet_lvl_1")
		else (day>=22 and "Big_Magma_Cannon" or day>=10 and "MagmaCannon" or "Cannon")
	local free=Guns.byId[id]
	local rate=(free.damage+(free.burn or 0)*(free.ticks or 0))*free.count/free.reload
	return math.min(d.damage,rate*1.225*d.reload/d.count)
end

function Guns.saved(name, attrs)
	local id = if type(name) == "string" and name:match("^Deffender_placed%d+$") then "Deffender" else name
	local d = Guns.byId[id]
	if not d then return nil end
	return d, math.clamp(math.floor(tonumber(attrs and attrs.GunLevel) or 0), 0, (5-d.stars)*2)
end

function Guns.tier(d, level)
	return math.clamp(math.floor(d.stars + level*.5), 0, 5)
end

function Guns.validAim(d, yaw, pitch)
	return type(yaw) == "number" and type(pitch) == "number" and math.abs(yaw) <= d.yaw
		and pitch >= d.low and pitch <= d.high
end

function Guns.begin(state, d, now, yaw, pitch)
	if not Guns.validAim(d, yaw, pitch) or now < (state.ready or 0) then return false end
	-- Две короткие очереди подряд перегревают ствол. Ожидание между ними даёт ему остыть.
	state.cycle = d.reload
	if d.heat then
		state.hot = (state.coolAt or 0) > now
		if d.longBurst and state.hot and not state.extended then
			state.extended,state.hot=true,false
		else state.extended=nil end
		state.cycle += if state.hot then d.heat else -d.heat
		state.coolAt = if state.hot then 0 else now+d.reload
	end
	state.ready = now + state.cycle
	state.started, state.index = now, 0
	return true
end

function Guns.nextRound(state, d, now)
	if not state.started or state.index >= d.count then return nil end
	if now < state.started + d.charge + state.index*d.interval then return nil end
	state.index += 1
	return state.index
end

function Guns.inRange(from, to, range)
	return (to-from).Magnitude <= range
end

function Guns.arc(origin, velocity, gravity, t)
	return origin + velocity*t - gravity*(t*t*.5)
end

function Guns.pitch(speed, gravity, x, y, high)
	if x <= .001 then return nil end
	if gravity == 0 then return math.deg(math.atan2(y, x)) end
	local v2 = speed*speed
	local disc = v2*v2 - gravity*(gravity*x*x + 2*y*v2)
	if disc < 0 then return nil end
	return math.deg(math.atan((v2 + (high and 1 or -1)*math.sqrt(disc))/(gravity*x)))
end

function Guns.seek(dir, to, angle)
	if to.Magnitude < .001 then return dir end
	local target = to.Unit
	local theta = math.acos(math.clamp(dir:Dot(target), -1, 1))
	if theta <= angle then return target end
	local side = target - dir*dir:Dot(target)
	if side.Magnitude < .001 then return dir end
	return dir*math.cos(angle) + side.Unit*math.sin(angle)
end

function Guns.chain(first, candidates, limit, radius)
	local out, used = {first}, {[first.key]=true}
	while #out < limit do
		local best, dist = nil, radius
		for _, t in candidates do
			local size = (t.pos - out[#out].pos).Magnitude
			if not used[t.key] and size <= dist then best, dist = t, size end
		end
		if not best then break end
		used[best.key] = true
		table.insert(out, best)
	end
	return out
end

function Guns.slow(state, d, now, full)
	state[d.effect] = now + d.duration
	if full and d.freeze then state.frozen = now + d.freeze end
end

function Guns.factor(state, now)
	if (state.frozen or 0) > now then return 0 end
	if (state.rope or 0) > now then return Guns.byId.Ballista.slow end
	if (state.ice or 0) > now then return Guns.byId.IceCannon.slow end
	return 1
end

function Guns.burnTick(burn, now)
	if burn.left <= 0 or now < burn.next then return false end
	burn.next += 1
	burn.left -= 1
	return true
end

return Guns
