-- Что делает стрелок у каждой пушки: рукоятки, стойка, перезарядка. Времена перезарядки совпадают
-- с кусками reload в GunSounds: сменил звук — поправь и строку здесь.
local Acts = {}
local V, CF = Vector3.new, CFrame.new
local AXIS = V(0,3.22,-.45)

-- back — задний край ствольной части, y — высота рукояток, seat — сидит, pad — глубина ступней
Acts.guns = {
	Cannon={back=1.99,y=3.3}, MagmaCannon={back=1.35,y=3.3}, Big_Magma_Cannon={back=1.98,y=3.35},
	Pulemet_lvl_1={back=.6,y=3.75,seat=true}, Pulemet_lvl_2={back=.67,y=3.75,seat=true},
	Ballista={back=1.93,y=3.55}, Mortar={back=1.6,y=3.2}, IceCannon={back=1.02,y=3.4},
	FireworkBattery={back=1.13,y=3.3}, StormBeacon={back=1.3,y=3.1}, Deffender={back=1.25,y=3.3},
	Bofors={back=1.14,y=3.4}, Rockets={back=1.25,y=3.4}, Phalanx={back=.9,y=3.3,desk=true}, Battleship={back=1.5,y=3.2,desk=true},
}
function Acts.spec(id) return Acts.guns[id] or Acts.guns.Cannon end
function Acts.stand(id) return Acts.spec(id).back+1.42 end      -- где стоит стрелок за пушкой
function Acts.gripZ(id) return Acts.spec(id).back+.44 end

-- Дорожка руки: {время, x, y, z[, система]}. Без координат — рукоятка. Система: t — вместе с поворотом
-- (по умолчанию), h — от головы, k — у пояса справа/слева. ring={центр,радиус,обороты} крутит по кругу.
local M = {}
M.Cannon = {len=1.95,
	R={{.05},{.45,1.35,1.5,"back",.9},{.62,1.35,1.3,"back",.9},{.95,.55,3.1,"back",.7},{1.18,.2,3.2,"back",.75},{1.34,.1,3.22,"back",.12},
		{1.48,.2,3.2,"back",.75},{1.64,.1,3.22,"back",.12},{1.75,.1,4.0,"back",.15},{1.95}},
	L={{.8},{1.1,-.35,3.1,"back",.7},{1.64,-.5,3.3,"back",.35},{1.9}},
	lean={{.1,0},{.5,-.42},{.7,-.42},{1.1,-.08},{1.34,-.3},{1.48,-.1},{1.64,-.3},{1.95,0}}, prop={"ball",.62,1.34,"R"}}
M.MagmaCannon = {len=2.1,
	R={{.05},{.15,.55,3.3,"back",.12},{.46,1.25,3.3,"back",.55},{.66,.5,2.2,"back",1.15},{.95,.35,3.0,"back",.35},{1.15,.5,2.2,"back",1.15},
		{1.45,.35,3.0,"back",.35},{1.68,1.25,3.3,"back",.55},{1.95,.55,3.3,"back",.12},{2.1}},
	L={{.4},{.66,-.3,2.5,"back",.75},{.95,-.2,3.05,"back",.15},{1.15,-.3,2.5,"back",.75},{1.45,-.2,3.05,"back",.15},{1.75}},
	lean={{.4,0},{.66,-.38},{.95,-.12},{1.15,-.38},{1.45,-.12},{2,0}}, prop={"shovel",.62,1.6,"L"}}
M.Big_Magma_Cannon = {len=2.75,
	ring={from=.85,to=2.05,x=0,y=3.35,z=.3,r=.62,turns=.75,steps=3},
	R={{.6},{.85,.62,3.35,"back",.3},{2.05,-.02,3.97,"back",.3},{2.35,.35,4.1,"back",.7},{2.55,.2,3.6,"back",.1},{2.75}},
	L={{.6},{.85,-.62,3.35,"back",.3},{2.05,.02,2.73,"back",.3},{2.3}},
	lean={{.2,.1},{.5,.12},{.95,-.12},{2.05,-.12},{2.4,.06},{2.55,-.2},{2.75,0}}}
M.Pulemet_lvl_1 = {len=1.0,
	R={{.02},{.24,.35,4.25,"back",-.25},{.36,.45,4.1,"back",-.4},{.72,-.35,4.1,"back",-.4},{.79,.3,3.95,"back",-.2},{1.0}},
	lean={{0,0},{.3,-.1},{.8,-.14},{1,0}}}
M.Pulemet_lvl_2 = {len=2.8,
	R={{.75},{.95,.3,4.35,"back",-.2},{1.05,.55,4.6,"back",.1},{1.4,.3,4.5,"back",-.15},{1.7,.55,4.6,"back",.1},{2.05,.3,4.35,"back",-.2},{2.28,1.0,3.7,"back",-.1},{2.46,1.05,3.7,"back",.65},{2.62}},
	L={{1.9},{2.05,-.35,4.35,"back",-.1},{2.2}},
	lean={{.8,0},{1.1,-.16},{2.0,-.16},{2.4,.06},{2.7,0}}}
M.Ballista = {len=2.2,
	spin={from=.42,to=1.62,x=-1.0,y=2.6,z=-.25,r=.42,turns=4,hand="L"},
	L={{.2},{.42,-1.0,2.6,"back",-.25},{1.62,-1.0,2.6,"back",-.25},{1.85}},
	R={{1.35},{1.6,1.2,2.2,"back",.8},{1.75,1.0,2.6,"back",.8},{1.92,.3,4.1,"back",.35},{2.08,.2,3.95,"back",-.05},{2.2}},
	lean={{.2,0},{.45,-.34},{1.55,-.34},{1.9,-.1},{2.2,0}}, twist={{.2,0},{.5,.3},{1.5,.3},{1.8,-.15},{2.2,0}}, prop={"bolt",1.6,2.05,"R"}}
M.Mortar = {len=2.45,
	R={{.35},{.66,1.35,1.5,"back",.9},{.74,1.35,1.5,"back",.9},{1.12,.55,4.5,"back",.55},{1.28,.3,4.95,"back",0},{1.5,.6,4.2,"back",.7},{1.74,.45,3.4,"back",.1},{2.0},{2.45}},
	L={{.6},{1.0,-.3,4.2,"back",.6},{1.28,-.3,4.8,"back",.1},{1.5,-.6,4.2,"back",.7},{1.74,-.45,3.4,"back",.1},{2.0}},
	lean={{.35,0},{.68,-.42},{1.0,0},{1.28,-.18},{1.5,.05},{1.74,-.25},{2.1,0}}, prop={"ball",.72,1.28,"R"}}
M.IceCannon = {len=.45, R={{0},{.06,.75,3.9,"back",.35},{.16,.75,2.9,"back",.35},{.33,.75,3.7,"back",.35},{.45}}, lean={{0,0},{.16,-.2},{.4,0}}}
M.FireworkBattery = {len=2.45, ears=true, lean={{0,0},{.3,-.05},{1.6,-.05},{1.95,-.22},{2.05,.12},{2.45,.12}}, prop={"match",1.8,2.02,"R"}, R={{.1}}, L={{.1}}}
for i=0,4 do
	local t, side = .35+i*.27, i%2==0 and "R" or "L"
	local x = (side=="R" and 1 or -1)*(.9-.35*(i//2))
	local hand = M.FireworkBattery[side]
	table.insert(hand,{t-.12,x*1.2,3.0,"back",.8}) table.insert(hand,{t+.12,x,4.1,"back",.1})
end
for _, k in {{1.62},{1.85,.3,3.0,"back",.35},{1.95,.1,2.9,"back",.15},{2.08,.72,.05,0,"h"},{2.35,.72,.05,0,"h"},{2.45}} do table.insert(M.FireworkBattery.R,k) end
for _, k in {{1.7},{2.08,-.72,.05,0,"h"},{2.35,-.72,.05,0,"h"},{2.45}} do table.insert(M.FireworkBattery.L,k) end
M.StormBeacon = {len=2.45,
	spin={from=.4,to=2.2,x=.95,y=3.0,z=.25,r=.42,turns=6,hand="R"},
	R={{.2},{.4,.95,3.0,"back",.25},{2.2,.95,3.0,"back",.25},{2.42,.3,3.3,"back",.1},{2.45}},
	lean={{.2,0},{.5,-.2},{2.1,-.2},{2.45,0}}}
M.Deffender = {len=1.25,
	R={{.05},{.2,.7,3.3,"back",.55},{.28,.7,3.3,"back",.08},{.68,-.1,3.3,"back",.55},{.88,-.1,3.3,"back",.08},{1.05,.4,3.8,"back",.4},{1.14,.4,3.8,"back",.15},{1.25}},
	L={{.3},{.48,-.6,3.3,"back",.55},{.58,-.6,3.3,"back",.08},{.8}},
	lean={{0,0},{.28,-.18},{.42,-.05},{.58,-.18},{.72,-.05},{.88,-.18},{1.2,0}}}
M.Bofors = {len=1.6,
	R={{.02},{.2,1.2,1.7,"back",.9},{.4,1.0,2.6,"back",.9},{.72,.45,4.5,"back",.3},{.9,.45,4.25,"back",-.15},{1.1,.9,3.8,"back",.5},{1.3,.95,3.6,"back",.1},{1.4,.95,3.6,"back",.6},{1.6}},
	L={{.4},{.72,-.35,4.5,"back",.3},{.9,-.35,4.3,"back",-.1},{1.1}},
	lean={{0,0},{.22,-.38},{.6,.02},{.9,-.24},{1.3,0},{1.6,0}}, prop={"clip",.2,.92,"R"}}
M.Rockets = {len=2.5, prop={"rocket",.4,1.6,"R"},
	R={{.15},{.4,1.2,2.2,"back",.9},{.55,.7,3.3,"back",.8},{.79,.7,3.3,"back",.1},{.9,.4,2.6,"back",.9},{.97,0,3.3,"back",.8},{1.21,0,3.3,"back",.1},
		{1.32,-.1,2.6,"back",.9},{1.39,-.6,3.3,"back",.8},{1.63,-.6,3.3,"back",.1},{1.95,1.0,4.0,"back",.6},{2.3,.8,3.0,"back",.2},{2.45}},
	L={{.3},{.55,-.2,3.0,"back",.7},{1.63,-.9,3.1,"back",.3},{2.0}},
	lean={{.2,0},{.42,-.3},{.6,-.05},{.79,-.25},{.97,-.05},{1.21,-.25},{1.39,-.05},{1.63,-.25},{2.0,0},{2.3,-.25},{2.5,0}}}
M.Phalanx = {len=2.3,
	R={{.75},{1.05,.12,.35,-.6,"h"},{1.22,-.12,.35,-.6,"h"},{1.4,.12,.35,-.6,"h"},{1.72,.9,3.4,"back",.8},{2.1,.35,3.6,"back",.7},{2.18,.35,3.42,"back",.5},{2.3}},
	lean={{.7,0},{1,.08},{1.5,.08},{2.18,-.12},{2.3,0}}}
M.Battleship = {len=3.4, ears=true,
	R={{.15},{.3,.6,3.0,"back",.2},{1.05,.9,3.0,"back",.3},{1.35,.5,3.1,"back",.95},{1.45,.5,3.1,"back",.9},{2.02,.35,3.1,"back",.12},{2.4,.9,4.1,"back",.6},{2.85,.9,2.7,"back",.35},{3.15,.9,3.2,"back",.3},{3.4}},
	L={{1.05},{1.35,-.5,3.1,"back",.95},{2.02,-.35,3.1,"back",.12},{2.4}},
	lean={{.2,-.1},{1.35,.05},{2.02,-.42},{2.4,0},{2.85,-.34},{3.3,0}}}
Acts.reloads = M

-- Начало и темп перезарядки внутри цикла: и руки, и звук берут их отсюда
function Acts.reload(d, cycle, hot)
	local a = M[d.model]
	if not a or (d.model=="Pulemet_lvl_1" and not hot) then return end
	local from = d.charge+(d.count or 1)*(d.interval or 0)+(d.model=="IceCannon" and .06 or .15)
	local room = cycle-from-.05
	if room < a.len*.45 then return end
	return from, math.clamp(a.len/room, 1, 1.7), a
end

local function ease(k) return k*k*(3-2*k) end
local function number(list, t)
	if not list then return 0 end
	if t <= list[1][1] then return list[1][2]*math.clamp(t/math.max(.01,list[1][1]),0,1) end
	for i=1,#list-1 do
		local a, b = list[i], list[i+1]
		if t < b[1] then return a[2]+(b[2]-a[2])*ease((t-a[1])/(b[1]-a[1])) end
	end
	return list[#list][2]
end

-- s: age, cycle, hot, kick (отдача 0..1, уже сглаженная: корпус тяжелее ствола), clock, walk (скорость поворота −1..1), fired (сек с последнего выстрела)
-- frames: aim — ствол, turn — площадка (y=0 на палубе), head — голова в прошлом кадре
function Acts.goal(d, s, frames)
	local id, spec = d.model, Acts.spec(d.model)
	local gz, back = Acts.gripZ(id), spec.back
	local aim, turn = frames.aim, frames.turn
	local drop = frames.drop or 0
	local function grip(sx)
		local p = V(sx*.62, spec.y, gz)
		if spec.desk then return turn*(p+V(0,drop,0)) end
		return aim*(p-AXIS)
	end
	local base = {R=grip(1), L=grip(-1)}
	local hands = {R=base.R, L=base.L}
	local breathe = math.sin(s.clock*1.9)
	local lean, twist, roll = -.10+breathe*.012, 0, 0
	local eye = aim*V(0,1.2,-30)
	local from, rate, act = Acts.reload(d, s.cycle or d.reload, s.hot)
	local prop
	local u = from and (s.age-from)*rate or -1
	if act and u > 0 and u < act.len then
		local function spot(k, side)
			if not k[2] then return base[side] end
			if k[5]=="h" then return frames.head*V(k[2],k[3],k[4]) end
			if k[4]=="back" then return turn*V(k[2],k[3]+drop,back+k[5]) end
			return turn*V(k[2],k[3]+drop,k[4])
		end
		for _, side in {"R","L"} do
			local list = act[side]
			if list and u > list[1][1] then
				local pos = spot(list[#list],side)
				for i=1,#list-1 do
					local a, b = list[i], list[i+1]
					if u < b[1] then
						local k = ease((u-a[1])/(b[1]-a[1]))
						pos = spot(a,side):Lerp(spot(b,side),k)+turn.UpVector*(math.sin(k*math.pi)*.10)
						break
					end
				end
				hands[side] = pos
			end
		end
		local ring = act.ring
		if ring and u > ring.from and u < ring.to then
			local k = (u-ring.from)/(ring.to-ring.from)*ring.steps
			local a = (math.floor(k)+ease(math.min(1,(k%1)*1.35)))/ring.steps*ring.turns*2*math.pi/3
			for side, sx in {R=1,L=-1} do
				hands[side] = turn*V(sx*math.cos(a)*ring.r, ring.y+drop+sx*math.sin(a)*ring.r, back+ring.z)
			end
		end
		local spin = act.spin
		if spin and u > spin.from and u < spin.to then
			local k = (u-spin.from)/(spin.to-spin.from)
			local a = k*spin.turns*2*math.pi
			local r = spin.r*math.min(1,k*8,(1-k)*8)
			hands[spin.hand] = turn*V(spin.x, spin.y+drop+math.sin(a)*r, back+spin.z+math.cos(a)*r)
			roll += math.sin(a)*.05
		end
		lean += number(act.lean,u)
		twist += number(act.twist,u)
		local p = act.prop
		if p and u > p[2] and u < p[3] then prop = {kind=p[1], hand=p[4]} end
		local busy = act.R and u < act.len*.92 and math.min(1,(act.len*.92-u)*5,u*5) or 0
		eye = eye:Lerp(hands.R, busy*.85)
	end
	if act and act.ears and s.fired and s.fired < .7 then
		-- Громкие пушки: отпустил рукоятки и зажал уши. Поверх перезарядки, чтобы жест не обрывался
		local k = ease(math.clamp(math.min(s.fired*3.6,(.7-s.fired)*3.6),0,1))
		for side, sx in {R=1,L=-1} do hands[side] = hands[side]:Lerp(frames.head*V(sx*.72,.05,0),k) end
		lean += .14*k
	end
	if id=="Pulemet_lvl_1" and s.age < d.charge+d.count*d.interval+.1 then
		-- Ручка трещотки: левая рука крутит её всю очередь
		local a = s.age*17
		local k = math.min(1,s.age*9,(d.charge+d.count*d.interval+.1-s.age)*9)
		hands.L = base.L:Lerp(turn*V(-1.05,3.3+drop+math.sin(a)*.36,back-.15+math.cos(a)*.36),k)
		roll += math.sin(a)*.035
	end
	if d.charge > 0 and s.age < d.charge then lean -= .10*math.sin(s.age/d.charge*math.pi/2) end
	local kick = math.min(1, s.kick or 0)
	lean += kick*(d.seat and .10 or .22)
	local shake = d.seat and kick*.05*math.sin(s.clock*88) or 0
	local walk = spec.seat and 0 or math.clamp(s.walk or 0,-1,1)
	local floor = .375
	local feet = {}
	for side, sx in {R=1,L=-1} do
		if spec.seat then
			feet[side] = turn*V(sx*.5,1.0+drop,back+.25)
		else
			local ph = s.clock*11+(sx>0 and 0 or math.pi)
			local up = math.max(0,math.sin(ph))*math.abs(walk)*.32
			feet[side] = turn*V(sx*.52+math.cos(ph)*walk*.24, floor+up, Acts.stand(id)+(sx>0 and .38 or -.22))
		end
	end
	local dip = spec.seat and 0 or -.12-math.abs(math.sin(s.clock*11))*math.abs(walk)*.06
	return {hands=hands, feet=feet, off=V(shake,dip-kick*.06,kick*(d.seat and .05 or .26)), lean=lean, twist=twist-walk*.18, roll=roll, look=eye}, prop
end
return Acts
