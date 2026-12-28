-- Решения в горизонтальной плоскости. Рулит и ограничивает проход тот же PatrolLogic.Boat.
local A = {}
local function flat(p)
	return Vector3.new(p.X,0,p.Z)
end

function A.read(defs, owned, watch, guns)
	local boats, order = {}, {}
	for _, id in defs.order do
		local item, d = owned[id], defs.byId[id]
		local old
		if not item then
			for alias, spec in defs.legacy do
				if spec[1]==id and owned[alias] then item,old=owned[alias],spec break end
			end
		end
		if item then
			if type(item) ~= "table" then item = {stars=item} end
			local stars = tonumber(item.stars) or 1
			local hp = tonumber(item.hp) or d.hull
			if stars ~= stars then stars = 1 end
			if hp ~= hp then hp = d.hull end
			if old and tonumber(item.hp) then hp=hp*d.hull/old[3] end
			local mounts={}
			for i=1,d.mounts do
				local key=defs.slots[i]
				local gun=old and old[2] or (type(item.guns)=="table" and item.guns[key])
				if gun and guns.byId[gun] and not guns.byId[gun].receiptOnly and defs.fits(guns.byId[gun]) then mounts[key]=gun end
			end
			boats[id] = {guns=mounts, stars=math.clamp(math.floor(stars),1,5), hp=math.clamp(hp,0,d.hull),
				sunk=tonumber(item.sunk)}
		end
	end
	local function add(id)
		if boats[id] and not table.find(order,id) then table.insert(order,id) end
	end
	if type(watch.order) == "table" then for _, id in watch.order do add(defs.legacy[id] and defs.legacy[id][1] or id) end end
	for _, id in defs.order do add(id) end
	return boats, {order=order, day=tonumber(watch.day), spent=tonumber(watch.spent) or 0}
end

function A.request(defs, action, id, captain, near, driver, gunner)
	if action=="Ход" then
		return driver and typeof(id)=="Vector3" and id.Y==0 and math.abs(id.X)<=1 and math.abs(id.Z)<=1
	end
	if action=="Огонь" then return gunner and typeof(id)=="Vector3" and id.Magnitude<1e6 end
	if action=="Руль" or action=="Турель" then return near and defs.byId[id]~=nil end
	if not captain or not near then return false end
	if table.find(defs.commands,action) then return id==nil end
	local slot=table.find(defs.slots,action)
	if slot then return defs.byId[id]~=nil and slot<=defs.byId[id].mounts end
	return (action=="Купить" or action=="Улучшить" or action=="Вывести") and defs.byId[id]~=nil
end

function A.hit(item, damage, day)
	if item.hp<=0 then return end
	item.hp=math.max(0,item.hp-damage)
	if item.hp==0 then item.sunk=day end
end

function A.repair(item, def, day, light, docked, pay)
	if item.hp==0 then
		item.sunk=item.sunk or day
		if light and day>item.sunk and pay(true) then item.hp,item.sunk=def.hull,nil end
	elseif docked and item.hp<def.hull and pay(false) then
		item.hp=math.min(def.hull,item.hp+math.ceil(def.hull*.35))
	end
end

function A.retreat(item,d)
	return item.hp>0 and item.hp<=d.hull*.3
end

-- Лимит общий для двух катеров, ручной стрельбы и всех смен вахты за ночь.
function A.cap(total,stars,perStar)
	return total*math.min(.35,.25*(1+(stars-1)*perStar))
end

function A.damage(watch, day, total, stars, perStar, base)
	if watch.day~=day then watch.day,watch.spent=day,0 end
	local shot=base*(1+(stars-1)*perStar)
	return math.max(0,math.min(shot,A.cap(total,stars,perStar)-watch.spent))
end

function A.target(id, pos, center, enemies, aim, sight)
	local best,score=nil,math.huge
	for _,e in enemies do
		local dist=(pos-e.pos).Magnitude
		if sight and dist>sight then continue end
		local toRaft=(center-e.pos).Magnitude
		local rank=dist
		if aim then rank=(aim-e.pos).Magnitude
		elseif id=="Patrol" then rank=toRaft
		elseif id=="rope" then rank=dist*.12-e.speed+(e.slow and 80 or 0)
		elseif id=="burst" or id=="storm" then rank=dist*.18+e.hp*.25
		elseif id=="lob" then rank=-e.hp+dist*.1
		else rank=toRaft*.65+dist*.35 end
		if rank<score and (not aim or rank<=20) then best,score=e,rank end
	end
	return best
end

-- В локальных осях установки: перед носом максимальная высота борта 2,57.
-- На корме оставляем проход сбоку от моторов, груза и стоек ограждения.
function A.clearShot(stern,yaw,x,y,vx,vy,vz,gravity,duration)
	local lateral=math.deg(math.atan2(-vx,-vz))
	local function allowed(angle)
		if stern then return angle>=-65 and angle<=-42 end
		return math.abs(angle)<=80
	end
	if not allowed(yaw) or not allowed(lateral) or y<2.66 then return false end
	local speed=math.sqrt(vx*vx+vz*vz)
	if speed<.001 then return false end
	local t=math.min(duration,math.max(0,9-x)/speed)
	-- На выпуклой вверх дуге минимум на одном из концов.
	return y+t*(vy-.5*gravity*t)>=2.66
end

function A.segment(a,b,center,radius)
	local ab=flat(b-a)
	local t=math.clamp(flat(center-a):Dot(ab)/math.max(.00001,ab:Dot(ab)),0,1)
	return flat(a+ab*t-center).Magnitude < radius-.001
end

function A.clear(b,a,p)
	if b.blocked and b.blocked(a,p) then return false end
	if A.segment(a,p,b.lastCtr,b.raftRad+b.halfHull) then return false end
	for _,island in b.islands do
		if A.segment(a,p,island.center,island.radius+b.halfHull) then return false end
	end
	for _,other in b.neighbours do
		if A.segment(a,p,other.originCF.Position,b.halfHull+other.halfHull) then return false end
	end
	return true
end

function A.course(b,dt,center,front,radius,islands,nearby,night,enemy,command,recall,driver)
	local pos=flat(b.originCF.Position)
	local motion=b.lastCtr and center-b.lastCtr or Vector3.zero
	b.lastCtr,b.hullPos,b.raftRad,b.islands,b.neighbours=center,pos,radius,islands,nearby
	local dist=radius+b.halfHull
	local offset=pos-center
	local radial=if offset.Magnitude>.01 then offset.Unit else front
	local tangent=Vector3.new(-radial.Z,0,radial.X)
	local goal,speed
	local retreat=A.retreat(b.item,b.def)
	-- Без оружия продолжаем обход. При аварии всё равно уходим от угрозы.
	if not retreat and b.turrets and #b.turrets==0 then enemy=nil end
	if driver and not retreat and offset.Magnitude < dist+175 then
		b.heading=CFrame.Angles(0,-driver.X*dt*1.35,0):VectorToWorldSpace(b.heading)
		speed=driver.Z*b.def.speed
		motion=Vector3.zero
	else
		local orbit=dist+(night and 14 or 27)
		goal=center+radial*orbit+tangent*12
		speed=night and 12 or 8
		if offset.Magnitude>dist+165 or retreat or command=="К борту" or command=="Ко мне" then
			local side=front:Cross(Vector3.yAxis)*b.side
			if retreat then
				local threat=enemy and flat(enemy.pos-center) or front
				side=threat.Magnitude>.01 and -threat.Unit or -front
			elseif command=="Ко мне" and recall and (recall-center).Magnitude>1 then
				side=(recall-center).Unit
			end
			goal=center+side*(dist+2)
			speed=b.def.speed
		elseif enemy and enemy.pos then
			local threat=flat(enemy.pos-center)
			local delta=flat(pos-enemy.pos)
			if b.id=="Patrol" and threat.Magnitude>1 then
				goal=center+threat.Unit*(dist+3)
			elseif delta.Magnitude>1 then
				local range=(b.distance or 42)*(command=="В атаку" and .78 or 1)
				local across=Vector3.new(-delta.Z,0,delta.X).Unit*b.side
				goal=flat(enemy.pos)+delta.Unit*range+across*18
			end
			speed=b.def.speed*.8
		end
		local want=goal-pos
		if A.segment(pos,goal,center,dist+1) and offset.Magnitude<dist+12 then
			want=tangent*b.side+radial*.27
		end
		if enemy and b.id=="Patrol" and not retreat and want.Magnitude<1 then
			b:steer(flat(enemy.pos-pos),dt)
		else
			b:steer(want,dt)
		end
		-- На полном газу радиус разворота превышал дистанцию швартовки.
		local alignment=if want.Magnitude>.01 then math.max(0,b.heading:Dot(want.Unit)) else 0
		-- Скорость растёт с выравниванием курса. Рулевой быстрее выходит на тот же предел.
		local throttle=math.min(1,alignment^2*(1+(b.accel or 0)))
		speed=math.min(speed,(goal-pos).Magnitude*1.25)*throttle
		if (goal-pos).Magnitude<1 then speed=0 end
	end
	local dest=b:advance(speed,dt)+motion
	-- Проверяем весь путь после сноса плотом и коррекции движка. В теснине ищем
	-- свободный курс, при телепорте плота выбираем новое место на окружности.
	if motion.Magnitude<20 and A.clear(b,pos,dest) then return dest end
	for i=0,15 do
		local dir=CFrame.Angles(0,i*math.pi/8,0):VectorToWorldSpace(radial)
		local trial=pos+dir*b.def.speed*dt
		if motion.Magnitude<20 and A.clear(b,pos,trial) then return trial end
	end
	return nil
end

return A
