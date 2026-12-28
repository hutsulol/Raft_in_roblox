-- Верхний слой R15. Входные цели в масштабе оружия, кости и выход в студах аватара.
local Motion = require(script.Parent:WaitForChild("ArmMotion"))
local R = {}
local C, V = CFrame.new, Vector3.new
local function rot(x,y,z)
	return CFrame.fromEulerAnglesYXZ(math.rad(x),math.rad(y),math.rad(z))
end
local function ease(t,a,b)
	local x = math.clamp((t-a)/(b-a),0,1)
	return x*x*(3-2*x)
end
local function beat(t,a,b,c) return ease(t,a,b)-ease(t,b,c) end
local sides = {"Right","Left"}
local function basis(d,x)
	local right = x-d*d:Dot(x)
	if right.Magnitude < .001 then right = d:Cross(math.abs(d.Y)<.8 and Vector3.yAxis or Vector3.zAxis) end
	return CFrame.fromMatrix(Vector3.zero,right.Unit,-d)
end

function R.bind(j,grips)
	local r = {j=j}
	local length = 0
	for _,name in sides do
		local s,e,w = j[name.."Shoulder"],j[name.."Elbow"],j[name.."Wrist"]
		local upper = e[1].Position-s[2].Position
		local tip = w[2]:Inverse()*grips[name]
		local low = w[1]*tip-e[2].Position
		if upper.Magnitude < .01 or low.Magnitude < .01 then return end
		r[name] = {s=s,e=e,w=w,tip=tip,a=upper.Magnitude,rest=basis(upper.Unit,Vector3.xAxis):Inverse()}
		length += upper.Magnitude + low.Magnitude
	end
	r.k = length/(2*(math.sqrt(.5^2+.728^2)+1.02))
	return r
end

function R.read(char,j)
	if not j then
		j = {}
		local map = {LowerTorso="Root",UpperTorso="Waist",Head="Neck"}
		for _,n in sides do
			map[n.."UpperArm"],map[n.."LowerArm"],map[n.."Hand"] = n.."Shoulder",n.."Elbow",n.."Wrist"
		end
		local constraint = {}
		for _,d in char:GetDescendants() do
			local p,c0,c1
			if d:IsA("Motor6D") then p,c0,c1=d.Part1,d.C0,d.C1
			elseif d:IsA("AnimationConstraint") and d.Attachment0 and d.Attachment1 then
				p,c0,c1=d.Attachment1.Parent,d.Attachment0.CFrame,d.Attachment1.CFrame
			end
			local key = p and p.Parent==char and map[p.Name]
			if key and not constraint[key] then
				j[key]={c0,c1}
				constraint[key]=d:IsA("AnimationConstraint")
			end
		end
		for _,key in map do if not j[key] then return end end
	end
	local grips = {}
	for _,n in sides do
		local hand = char:FindFirstChild(n.."Hand")
		if not hand then return end
		local point = hand:FindFirstChild(n.."GripAttachment")
		grips[n] = point and point.Position or Vector3.zero
	end
	return R.bind(j,grips)
end

local function torso(r,f,hips,chest,look)
	local j = r.j
	local lower = j.Root[1]*hips*j.Root[2]:Inverse()
	local upper = lower*j.Waist[1]*chest*j.Waist[2]:Inverse()
	local neck = (upper*j.Neck[1]).Rotation:Inverse()*look*j.Neck[2].Rotation
	f.turn = {Root=hips,Waist=chest,Neck=neck}
	f.parts = {LowerTorso=lower,UpperTorso=upper,Head=upper*j.Neck[1]*neck*j.Neck[2]:Inverse()}
end

-- Кисть сгибается до решения. Вторая сторона треугольника доходит до
-- GripAttachment с учётом этого поворота, а не до центра ладони.
local function chain(b,upper,turn)
	local w = b.w
	local low = w[1]*(turn*b.tip)-b.e[2].Position
	return {bone=b,origin=upper*b.s[1].Position,low=low,b=low.Magnitude,wrist=turn}
end
local function solve(f,name,c,target,pole)
	local l,s = c.bone,c.origin
	local dir = target-s
	local dist = math.clamp(dir.Magnitude,math.abs(l.a-c.b)+.001,l.a+c.b-.001)
	dir = dir.Magnitude>.0001 and dir.Unit or -Vector3.zAxis
	local h = (l.a*l.a+dist*dist-c.b*c.b)/(2*dist)
	local bend = pole-dir*dir:Dot(pole)
	if bend.Magnitude<.001 then bend=dir:Cross(Vector3.zAxis) end
	local elbow = s+dir*h+bend.Unit*math.sqrt(math.max(0,l.a*l.a-h*h))
	local normal = bend.Unit:Cross(dir).Unit
	local up = C(s)*basis((elbow-s).Unit,normal)*l.rest*C(-l.s[2].Position)
	local fore = C(elbow)*basis((s+dir*dist-elbow).Unit,normal)*basis(c.low.Unit,Vector3.xAxis):Inverse()*C(-l.e[2].Position)
	f.parts[name.."UpperArm"],f.parts[name.."LowerArm"] = up,fore
	f.parts[name.."Hand"] = fore*l.w[1]*c.wrist*l.w[2]:Inverse()
	f.turn[name.."Shoulder"] = l.s[1]:Inverse()*f.parts.UpperTorso:Inverse()*up*l.s[2]
	f.turn[name.."Elbow"] = l.e[1]:Inverse()*up:Inverse()*fore*l.e[2]
	f.turn[name.."Wrist"] = c.wrist
end

-- Пересечение двух сфер достижимости. Сдвиг общий для мешей и всех
-- контактов, в том числе для вынутого магазина. Кости не растягиваем.
local function fit(r,f,right,left)
	local a,b = right.origin/r.k-f.right,left.origin/r.k-f.left
	local x,y = (right.b+right.bone.a)/r.k-.012,(left.b+left.bone.a)/r.k-.012
	local v = Vector3.zero
	if a.Magnitude>x then v=a-a.Unit*x end
	if (v-b).Magnitude<=y then return v end
	v = b-b.Unit*y
	if (v-a).Magnitude<=x then return v end
	local d = b-a
	local n = d.Unit
	local h = math.clamp((x*x-y*y+d:Dot(d))/(2*d.Magnitude),0,x)
	local center = a+n*h
	local radial = n*center:Dot(n)-center
	return center+(radial.Magnitude>.0001 and radial.Unit or Vector3.yAxis)*math.sqrt(math.max(0,x*x-h*h))
end
local function hands(r,f,wr,wl,poleR,poleL)
	local right,left = chain(r.Right,f.parts.UpperTorso,wr),chain(r.Left,f.parts.UpperTorso,wl)
	local delta = fit(r,f,right,left)
	if delta.Magnitude>0 then
		f.right,f.left,f.gun=f.right+delta,f.left+delta,f.gun+delta
		for key,cf in f.groups do f.groups[key]=cf+delta end
		if f.loader then f.loader+=delta end
		if f.cases then f.cases+=delta end
		if f.drop then f.drop+=delta end
	end
	solve(f,"Right",right,f.right*r.k,poleR)
	solve(f,"Left",left,f.left*r.k,poleL)
	return f
end

-- Высота рукоятки при прицеливании, вынос, отдача назад, разворот при смене магазина.
R.holds = {
	PM={.82,1.14,.085,24}, Orel={.8,1.14,.15,26}, Piton={.8,1.11,.14,30},
	Uzi={.86,.75,.057,19}, PPSh={1,.61,.065,16}, AK={.9,.61,.09,21},
	M4={.9,.63,.079,17}, Rem={1,.52,.18,22}, SVD={.86,.54,.129,20},
	PKM={.94,.6,.111,14}, RPG={.95,.49,.115,58},
}
function R.sample(r,d,m,a)
	local id,q,hold = d.id,d.timings,R.holds[d.id]
	local short,tube = d.slide or id=="Piton",id=="RPG"
	local length = q.shell and q.enter+(a.count or 0)*q.shell+q.pump or d.reload
	local t = a.reload and math.clamp(a.reload/length,0,1) or 0
	local fire = (a.fire or 10)/math.min(.25,1/d.rate)
	local kick = beat(fire,0,.23,.79)-.1*beat(fire,.72,.92,1.38)
	local push = beat(fire,.02,.44,1.08)
	local chin = beat(fire,.29,.72,1.29)
	local hip = beat(fire,.39,.83,1.52)
	local dry = beat(a.click or 10,0,.045,.15)
	local load = ease(t,0,.135)-ease(t,.86,1)
	local glance = ease(t,.035,.16)-ease(t,.72,.95)
	local shift = beat(t,.055,q.belt or q.back or .39,.83)
	local wind = beat(t,0,.056,.17)
	local lock = beat(t,(q.seat or .75)-.05,q.seat or .75,(q.seat or .75)+.085)
	local inspect = beat(a.inspect or 10,0,.45,1.65)
	local away = math.max(1-ease(a.equip or 1,0,.31),ease(a.away or 0,0,.24))
	local aim = math.max(a.aim or 0,1-ease(a.fire or 10,.2,.47))*(1-load)*(1-inspect)*(1-away)
	local run = ease(a.speed,6,16)*(1-aim)*(1-load)
	local stride = math.sin(a.phase*math.pi*2)*math.min(1,a.speed/5)
	local bob = math.sin(a.phase*math.pi*4)*math.min(1,a.speed/5)
	local sway = .023*math.sin(a.clock*1.7)+.043*bob
	local pitch,yaw = Motion.angles(a.dir or -Vector3.zAxis)
	pitch,yaw = pitch*aim,yaw*aim
	local mass = hold[3]*8
	local shoulder = (short or tube) and 0 or id=="Rem" and 23 or id=="SVD" and 19 or 14
	local turn = (short and -13 or -38)-shoulder*aim+10*load+4*run+4*shift
	local hips = C(V(-.06*shift+.018*stride+.11*aim,-.036*shift,.052*hip*mass)*r.k)*rot(-2+1.6*hip,turn*.19+2*stride,1.8*shift)
	local chest = rot(-5-5*run-4*shift+4*push*mass+pitch*.54,turn*.81+yaw*.73,2*wind-3*shift+2*stride)
	local look = rot(pitch-4-17*glance-7*shift+2.6*chin-9*inspect,yaw-8*glance+14*shift+9*inspect,(short and -8 or 10)*aim+3*glance)
	local x = (short and .32 or tube and 1.14 or .87) - (short and .18 or .17)*aim + .23*away-.11*load+.035*stride
	local y = .37+(hold[1]-.37)*aim+.23*load+.225*inspect-.24*run-.79*away+sway+.055*lock-.048*wind
	local z = -(short and 1.33 or .98)+((short and 1.33 or .98)-hold[2]-(short and .34 or .19))*aim+push*hold[3]+.18*away
	local tilt = -18*(1-aim)+kick*d.kick+dry*1.8-23*run-39*away+27*load+13*inspect+3*lock
	local swivel = 12*(1-aim)+load*(hold[4]-12)+22*inspect+16*run-18*away
	local roll = (id=="Rem" and 52 or id=="PKM" and -9 or short and -38 or -21)*load+inspect*(57-86*ease(a.inspect or 0,.48,1.05))
	if not short and not tube then
		x+=(id=="Uzi" and .32 or id=="Rem" and .29 or .19)*aim+.09*(1-aim)
		z-=(id=="SVD" and .36 or .29)*aim+.14*(1-aim)
		y+=((id=="Rem" or id=="SVD" or id=="Uzi") and .14 or .075)*aim
		swivel+=8*(1-aim)
	end
	if tube then
		y+=.53*(1-aim)-.22*load
		tilt+=15*(1-aim)-16*load
		x-=.47*load
		z-=.34*(1-load)
	end
	local anchor = V(0,.92,0)
	local g = C(anchor+rot(pitch,yaw,0)*(V(x,y,z)-anchor))*rot(pitch,yaw,0)*rot(tilt,swivel,roll)*C(-m.Palm)
	local path = {belt=V(-.74,-.69,-.74)}
	if tube then
		path.reach=V(-1.43,.97,-1.34)
		path.back=C(-1.17,1.42,.51)*rot(75,0,-12)*C(-m.Rocket)
		path.over=C(-1.62,1.78,-.31)*rot(52,12,-9)*C(-m.Rocket)
		path.side=C(-1.36,1.34,-1.38)*rot(30,18,0)*C(-m.Rocket)
	end
	local f = Motion.mechanism(d,m,a,g,t,path)
	torso(r,f,hips,chest,look)
	if short then
		f.left+=g.Rotation*V(-.078,-.034,-.012)*(1-load)
	else
		f.left+=g.Rotation*V(-.032,-.078,0)*(1-load)
	end
	-- В кобуру ведёт одна правая рука. Вторая освобождает цевьё до наклона ствола.
	f.left=f.left:Lerp(V(-1.04,-.55,-1.06),ease(away,0,.93))
	local tug,tap = f.pull or 0,f.tap or 0
	return hands(r,f,rot(18-14*tug+kick*4,-6,9-17*tug),rot(9+15*shift,-12+13*tap,-17-16*load),
		V(.66+.49*tug,-1,.21),V(-.7-.18*tap,-1,-.66+.89*away))
end

R.lengths = {SpearDraw=.30,SpearThrow=.62,SpearStab=.66,SpearHaul=.5,SpearCatch=.34}
function R.spear(r,a)
	local name,t = a.clip,a.time or 0
	local function key(n) return name==n and t or 10 end
	local throw,catch,stab = key("SpearThrow"),key("SpearCatch"),key("SpearStab")
	local hold = name=="SpearDraw" and ease(t,0,.30) or a.aim or 0
	if name=="SpearThrow" then hold=1-ease(t,0,.19) end
	local reach = beat(throw,.016,.155,.62)+beat(catch,0,.103,.34)+beat(stab,.13,.245,.66)
	local follow = beat(throw,.07,.22,.59)+beat(stab,.2,.31,.64)
	local haul = name=="SpearHaul" and math.sin(t*math.pi*4) or 0
	local walk = math.min(1,a.speed/5)*math.sin(a.phase*math.pi*2)
	local run = ease(a.speed,6,16)
	local away = 1-ease(a.equip or 1,0,.3)+ease(a.away or 0,0,.24)
	local pitch = (a.pitch or 0)*math.max(hold,beat(throw,0,.12,.33))
	local palm = V(1.22+.1*walk-.29*reach+.12*hold,.28+.045*walk+.99*hold+.87*reach-.79*away,-.66+.56*hold-.92*reach+.26*haul)
	local left = V(-.68-.23*reach,.18+.66*hold+.12*walk,-1.24-.52*hold+.19*reach-.25*haul)
	local atRest=1-math.max(hold,reach,away)
	if name=="SpearHaul" or name=="SpearThrow" then atRest=0 end
	if name=="SpearCatch" then atRest=ease(t,.035,.34) end
	local gun=C(palm)*rot(36-32*hold-36*reach-21*run+pitch,30*atRest,0)
	left=left:Lerp(gun*V(-.04,-.055,-1.02),atRest)
	local f = {gun=gun,right=palm,left=left,groups={},hide={}}
	torso(r,f,rot(-2-5*beat(throw,.1,.26,.61),-4-6*hold+7*follow,1.2*walk),
		rot(-6-7*run+8*hold-15*follow,-16-26*hold+30*follow,5*hold-6*reach),rot(-3+pitch-8*follow,0,-3*hold))
	hands(r,f,rot(14+21*hold,-12,6+15*reach),rot(13,0,-13),V(.63,-1,.32),V(-.81,-1,-.43))
	f.weapon=C(f.right*r.k)*f.gun.Rotation
	return f
end
return R
