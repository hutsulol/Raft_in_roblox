-- Ключи режиссуры: доля времени, наклон, разворот, перенос веса, присед,
-- кивок, взгляд, подъём рук Л/П, разведение Л/П, прыжок, высота ящика.
local C, rad = CFrame.new, math.rad
local function rot(x,y,z) return CFrame.Angles(rad(x),rad(y),rad(z)) end
local LA, RA, LL, RL = "Left Arm","Right Arm","Left Leg","Right Leg"
local M = {fps = 30, order = {"Torso","Head",LA,RA,LL,RL}, clips = {}}
local idle = {0, 0,0,0,0, 0,0, 6,9, 0,0}
local brace = {0, 32,0,-.08,.72, 26,0, 133,142, -19,-22}
local up = {0, 5,0,.03,.08, 12,0, 161,166, 12,15}
local carry = {0, -6,0,0,.12, 12,0, 62,62, -24,-24,0,2.52}
local function finish(k)
	local a = table.clone(k)
	a[1] = 1
	return a
end
local function clip(name, length, mood, loop, ...)
	local keys = {}
	for _, a in {...} do table.insert(keys, {t = a[1]*length, values = a}) end
	M.clips[name] = {length = length, loop = loop, mood = mood, keys = keys}
end
local function cycle(name, length, mood, first, ...)
	local keys = {first,...}
	table.insert(keys,finish(first))
	clip(name,length,mood,true,table.unpack(keys))
end
local function action(name, length, mood, ...)
	local keys = {idle,...}
	table.insert(keys,finish(idle))
	clip(name,length,mood,false,table.unpack(keys))
end
cycle("Walk",1,"Idle",idle,{.2,5,-8,-.09,.05,1,6,26,-18},{.48,3,1,0,0,0,0,4,6},{.72,6,8,.09,.05,2,-5,-19,26})
cycle("Hurry",.76,"Focused",idle,{.19,12,-10,-.1,.09,0,6,42,-25},{.48,9,0,0,.03,-5,0,13,9},{.74,13,10,.1,.09,1,-7,-24,43})
cycle("Run",.64,"Scared",brace,{.22,29,-14,-.12,.53,-6,9,89,13},{.5,33,1,.02,.67,-4,-1,48,53},{.76,26,12,.1,.47,-7,-8,16,96})
for _, side in {-1,1} do
	action(side < 0 and "TurnRight" or "TurnLeft",1.14,"Idle",
		{.18,2,0,-.1*side,.06,2,24*side,7,9},{.49,6,26*side,.14*side,.12,1,30*side,16,22},
		{.8,1,12*side,.06*side,.03,4,-9*side,9,12})
	clip(side < 0 and "PeekRight" or "PeekLeft",1.6,"Scared",false,brace,
		{.16,38,0,0,.78,18,14*side,132,141},{.48,16,15*side,-.26*side,.32,-9,34*side,57,79},
		{.76,10,19*side,-.28*side,.26,-6,16*side,44,74},finish(brace))
end
cycle("LoaderIdle",2.4,"Idle",idle,{.3,4,8,-.13,.08,10,15,12,24},{.74,-3,3,.13,.02,-6,-12,6,12})
action("LoaderCheck",1.9,"Focused",{.23,6,7,.1,.09,9,13,22,44},{.61,18,-15,-.15,.21,24,-22,58,32},{.82,7,-10,-.1,.07,10,9,30,17})
cycle("MechanicIdle",2.6,"Idle",idle,{.24,-3,-9,.14,.03,4,-22,15,18},{.56,4,-3,.08,.08,8,2,9,27},{.84,1,5,-.06,.02,3,12,10,12})
action("MechanicCheck",2.1,"Focused",{.24,8,-8,-.06,.1,18,-16,48,63},{.54,16,7,.12,.19,22,6,49,82},{.77,14,2,.07,.12,13,12,43,61})
cycle("Lean",2.4,"Tired",idle,{.25,8,9,.14,.12,17,-8,24,17},{.57,17,13,.22,.28,23,-12,28,32},{.84,14,6,.16,.18,12,8,17,21})
action("Yawn",2.35,"Yawning",{.2,6,0,-.1,.12,6,0,5,45},{.48,-12,5,.05,.02,-22,-9,19,114,12,-39},{.73,-7,4,.09,.04,-10,2,16,108,5,-33},{.88,8,0,0,.1,10,0,4,58})
clip("Lift",1.95,"Focused",false,idle,{.14,9,0,.05,.08,19,0,23,26},{.42,47,0,0,1.08,22,0,54,54,-24,-24,0,.66},
	{.55,49,0,0,1.12,12,0,54,54,-24,-24,0,.66},{.84,-9,0,-.04,.04,5,0,65,65,-24,-24,0,2.65},finish(carry))
cycle("Carry",1.16,"Focused",carry,{.26,-5,-4,-.08,.17,9,8,62,62,-24,-24,0,2.46},{.5,-8,0,0,.07,6,2,62,62,-24,-24,0,2.59},{.76,-4,4,.08,.17,10,-7,62,62,-24,-24,0,2.46})
clip("Lower",1.7,"Focused",false,carry,{.18,-9,0,0,.08,19,0,64,64,-24,-24,0,2.6},{.62,47,0,0,1.08,22,0,54,54,-24,-24,0,.66},
	{.74,44,0,0,1,18,0,51,51,-24,-24,0,.66},finish(idle))
action("Push",1.8,"Focused",{.25,-8,5,-.14,.28,6,-6,50,53},{.58,23,0,.04,.32,-7,0,114,112,-6,-6},{.73,27,-4,.12,.4,-12,3,119,116,-8,-8})
action("WipeBrow",1.9,"Tired",{.21,6,8,.1,.12,12,9,33,15},{.45,3,8,.14,.08,8,8,129,12,-23,0},{.7,-4,-6,-.13,.03,5,-12,133,4,-40,0})
action("Stretch",2.1,"Tired",{.2,14,0,.07,.17,12,0,-16,-18},{.49,-15,-12,-.1,.01,-19,19,-27,-29,6,9},{.76,-11,11,.12,.04,-8,-12,-19,-25})
cycle("Wrench",2.2,"Focused",idle,{.2,22,-11,.14,.6,19,-19,18,62},{.38,34,-8,.09,.93,21,-4,43,88,-7,-12},
	{.51,30,14,-.12,.86,13,8,41,57,-5,-20},{.66,35,-6,.08,.96,16,-7,44,94},{.79,31,9,-.08,.88,16,11,45,63})
action("Hammer",1.9,"Focused",{.25,10,-12,-.13,.22,14,-8,49,127},{.39,28,14,.12,.5,20,5,69,55},
	{.55,20,1,.05,.37,11,6,59,91},{.68,13,-8,-.1,.24,15,-9,51,131},{.79,31,13,.13,.49,18,4,72,48})
action("Listen",2.4,"Focused",{.2,13,15,-.14,.19,6,-15,33,12},{.46,34,21,-.24,.54,3,-49,52,26},{.72,31,16,-.18,.5,-7,-33,55,18})
action("WipeHands",1.7,"Idle",{.24,11,8,.13,.14,18,9,57,66,-34,-30},{.4,8,-6,-.08,.09,14,0,71,52,-28,-36},{.58,12,5,.06,.12,21,5,51,72,-35,-30},{.77,5,-6,-.12,.04,9,12,69,48,-30,-34})
action("Scratch",1.95,"Idle",{.22,3,-7,-.1,.1,4,15,16,65},{.47,-6,-11,-.16,.06,8,17,4,151,1,-15},{.59,-4,-8,-.14,.04,11,21,5,142,1,-23},{.7,-5,-8,-.13,.04,6,17,5,154,1,-15})
action("Startle",.82,"Surprised",{.21,6,0,0,.15,9,0,17,15},{.47,-16,8,-.14,.02,-14,22,77,64,13,19},{.76,-6,4,.06,.09,-6,15,44,56})
action("Point",1.4,"Surprised",{.23,-4,-17,-.16,.15,-5,-15,57,39},{.43,11,16,.14,.07,-8,-9,104,104,-34,0},{.74,8,12,.08,.09,-6,0,98,97,-26,0})
clip("Duck",.62,"Scared",false,idle,{.22,-7,4,.05,.03,-4,-12,46,54},{.72,38,-8,-.13,.88,24,3,149,137,-13,-12},finish(brace))
cycle("Cower",1.18,"Scared",brace,{.18,35,-3,-.13,.79,25,6,144,138,-16,-19},{.42,32,1,-.05,.72,21,-4,131,146,-18,-21},
	{.6,34,3,.03,.75,26,6,139,135,-16,-17},{.83,30,2,.08,.69,18,7,129,144,-20,-22})
clip("Flinch",.64,"Hit",false,idle,{.28,-17,16,-.2,.26,16,-25,67,33},{.61,24,-9,.11,.58,26,14,92,111},finish(brace))
action("Brace",1.1,"Surprised",{.19,8,-7,.16,.13,-6,21,19,53,13,19},{.44,17,13,-.27,.34,-9,-18,86,57,23,15},{.7,6,6,-.15,.2,6,7,79,31,16,0})
action("Grieve",1.8,"Sad",{.18,-4,13,.12,.06,14,21,23,38},{.52,25,19,.2,.57,24,15,66,103,0,-33},{.79,31,16,.13,.66,26,8,43,89})
clip("HandsUp",.86,"Sad",false,brace,{.3,21,0,.1,.41,18,8,112,123,14,17},{.78,-3,0,.05,.02,5,2,172,174,11,13},finish(up))
cycle("Tremble",1.26,"Sad",up,{.18,7,-2,-.04,.13,15,5,154,171,13,14},{.32,3,1,-.05,.07,12,-4,165,161,10,18},{.61,9,3,.1,.15,14,7,157,152,14,13},{.8,4,2,.04,.1,11,6,170,157,14,16})
clip("Plead",1.85,"Sad",false,up,{.25,15,0,-.1,.34,-11,0,103,101,-22,-24},{.48,21,0,0,.57,-19,0,88,91,-33,-34},{.67,12,0,.1,.27,-9,0,107,114,-24,-24},finish(up))
clip("LookAround",2.1,"Sad",false,up,{.27,8,-11,.11,.13,3,-36,154,159,12,8},{.66,6,12,-.12,.09,8,41,164,151,8,14},finish(up))
clip("Disbelief",1,"Surprised",false,up,{.35,-8,-5,-.12,.05,-9,-18,120,98},{.69,11,7,.12,.14,22,7,68,72,-23,-25},finish(idle))
for _, trade in {"Loader","Mechanic"} do
	local a = trade == "Loader" and 1 or -1
	cycle(trade.."JoyA",1.15,"Happy",idle,{.19,23,0,-.08,.52,14,0,-22,-28},{.4,-9,6*a,.04,.03,-15,5,144,160,20,14,.45},
		{.52,-12,8*a,.06,0,-18,14*a,168,173,15,18,.62},{.66,-3,0,.02,0,-8,0,129,146,17,21,.29},{.79,15,0,0,.31,8,0,79,87})
	cycle(trade.."JoyB",1.53,"Happy",idle,{.16,-5,9*a,.12,.03,-6,7,80,89,8,6},{.29,6,-3,0,.12,3,0,82,84,-40,-40},
		{.39,-3,5*a,-.09,.05,-5,8,84,86,-7,-8},{.5,5,0,0,.1,2,0,83,84,-40,-40},
		{.73,-10,-13*a,-.14,.02,-11,-17*a,132+33*a,132-33*a,18,12})
end
action("Thanks",1.25,"Happy",{.25,-4,7,.09,.03,-6,-9,12,82,0,-40},{.56,28,0,0,.2,14,0,4,67,0,-41},{.8,8,0,-.05,.08,8,0,11,74,0,-36})
action("Wave",1.65,"Happy",{.22,-6,8,-.12,.03,-4,-7,17,139,0,-24},{.43,-3,4,-.08,.04,0,5,14,158,0,18},{.6,1,-4,.08,.08,3,6,8,166,0,-11},{.76,-4,6,-.1,.03,-3,-5,11,152,0,21})

-- Координаты относительно подошв. Наклон ноги идёт вокруг опорного ребра.
local function body(a, narrow)
	local weight = a[4] * (narrow and .48 or 1)
	local jump = a[12] or 0
	local pitch = a[2] * (narrow and .83 or 1)
	local torso = C(weight,3-a[5]+jump,-pitch*.009) * rot(-pitch,a[3]*(narrow and .42 or 1),-weight*24)
	local p = {Torso = torso, Head = torso*C(0,1,0)*rot(-a[6],a[7],weight*12)*C(0,.5,0)}
	for _, s in {-1,1} do
		local reach = a[s == -1 and 8 or 9]
		local spread = a[s == -1 and 10 or 11] or 0
		if narrow then spread = math.min(spread, 0) end
		local shoulder = .55+.32*math.clamp((reach-115)/45,0,1)
		p[s == -1 and LA or RA] = torso*C(s*(narrow and 1.31 or 1.5),shoulder,0)*rot(reach,0,0)*rot(0,0,s*spread)*C(0,-shoulder,0)
		local lean = -weight * 14 + s*a[5]*5
		local edge = lean > 0 and -.5 or .5
		p[s == -1 and LL or RL] = C(.5*s+edge,jump,0)*rot(0,0,lean)*C(-edge,1,0)
	end
	return p
end
for _, data in M.clips do
	for _, k in data.keys do
		k.p, k.narrow = body(k.values,false), body(k.values,true)
	end
end

function M.register(name, length, first, ...)
	cycle(name, length, "Focused", first, ...)
	local data = M.clips[name]
	data.business = true
	for _, k in data.keys do
		k.p, k.narrow = body(k.values,false), body(k.values,true)
	end
end

function M.sample(name, time, narrow)
	local clip = M.clips[name]
	local t = clip.loop and time % clip.length or math.clamp(time,0,clip.length)
	local keys, p = clip.keys, {}
	for i = 2, #keys do
		local a,b = keys[i-1],keys[i]
		if t > b.t then continue end
		local u = (t-a.t)/(b.t-a.t)
		u = u*u*(3-2*u)
		for _, limb in M.order do
			local first, last = narrow and a.narrow or a.p, narrow and b.narrow or b.p
			p[limb] = first[limb]:Lerp(last[limb],u)
		end
		p.jump = (a.values[12] or 0)*(1-u)+(b.values[12] or 0)*u
		p.height = (a.values[13] or .66)*(1-u)+(b.values[13] or .66)*u
		break
	end
	return p
end
return M
