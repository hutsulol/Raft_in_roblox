-- Смена на Двух клыках. Один и тот же такт для сервера, симуляции и съёмки.
local Shift = {}
local function distance(s,x,z)
	return math.sqrt((s.x-x)^2+(s.z-z)^2)
end

local function face(s,x,z)
	if distance(s,x,z)>.01 then s.yaw=math.atan2(s.x-x,s.z-z) end
end

function Shift.new(map,nav,brain,tactics,combat,freed)
	local state={nav=nav,people={},time=0,free=freed,stage=1,work=0,cart=15,shipped=0}
	local people=state.people
	for i=1,10 do
		local x,y,z=table.unpack(map.starts[i])
		if freed and i==8 then x,y,z=table.unpack(map.starts[11]) end
		people[i]={x=x,y=y,z=z,id=i,name=tostring(i),home={x=x,y=y,z=z},yaw=math.pi,
			walked=0,index=1,track=0,checked={},ranged=true,officer=i==6,skilled=i<=2,
			dead=freed and i<=6,uniform=freed and i==8,clip="LoaderIdle",start=0}
	end
	local function move(s,x,z,speed)
		if distance(s,x,z)<.04 then return true end
		if s.tx~=x or s.tz~=z or not s.path then
			s.tx,s.tz,s.path=x,z,nav.route(s,x,z)
		end
		local p=s.path[1]
		if not p then return false end
		local d=distance(s,p[1],p[2])
		local step=math.min(d,speed*state.dt)
		if d<.001 then table.remove(s.path,1) return false end
		local u,v=s.x+(p[1]-s.x)*step/d,s.z+(p[2]-s.z)*step/d
		if not nav.clear(s.x,s.z,u,v) then
			-- На самой границе ячейки возвращаемся к её центру, откуда построен путь.
			u,v=math.round(s.x),math.round(s.z)
			s.path=nil
		end
		if s.id<=6 then
			for i=1,6 do
				local other=people[i]
				if other~=s and not other.dead and math.abs(other.y-s.y)<5 and distance(other,u,v)<3.2
					and distance(other,u,v)<distance(other,s.x,s.z) then
					-- Пропускаем встречного с отходом вбок.
					local dx,dz=s.x-other.x,s.z-other.z
					local factor=math.min(step,1)/math.max(.01,math.sqrt(dx*dx+dz*dz))
					local valid=false
					for _,side in {1,-1,0} do
						local m,n=s.x+factor*(dx*.38-dz*side),s.z+factor*(dz*.38+dx*side)
						if nav.clear(s.x,s.z,m,n) and distance(other,m,n)>=3 then
							u,v,valid=m,n,true
							break
						end
					end
					if not valid then return false end
					s.path=nil
					break
				end
			end
		end
		face(s,u,v)
		s.walked+=distance(s,u,v)
		s.x,s.y,s.z,s.moving=u,nav.height(u,v),v,true
		if step==d and s.path then table.remove(s.path,1) end
		return distance(s,x,z)<.04
	end
	local function loop(s,points,speed)
		local point=points[s.index] or points[1]
		if move(s,point[1],point[2],speed) then
			s.pause=s.pause or state.time+(point[3] or 0)
			if state.time>=s.pause then
				s.index,s.pause=s.index%#points+1,nil
			else
				s.yaw+=state.dt*.55
				return point[4]
			end
		end
	end
	local west={{3,-83,2,"Всё тихо?"},{33,-85},{42,-38},{40,16,2},{-38,16},{-45,-37},{-26,-75},{-16,-85,1}}
	local east={{8,-82,2,"Пока тихо."},{-22,-83},{-41,-40},{-37,11},{34,11,2},{46,-34},{32,-76},{17,-85,2}}
	local patrol={{13,2,2,"За работу!"},{-9,1,1},{-8,-6,2,"Живее!"},{11,-2},{23,-5,1}}
	local function duty(s,night)
		local i=s.id
		if i==1 then s.yaw=math.pi+.9*math.sin(state.time*.49)
		elseif i==2 then
			loop(s,night and {{7,-92,6},{3,-88,5}} or {{2,-89,5},{8,-89,4}},3)
		elseif i==5 then s.say=loop(s,patrol,3.8)
		elseif i==6 then
			if night then
				if move(s,10,-99,4) then s.action="Sit" end
			else loop(s,{{5,-99,4},{2,-97,3},{6,-95,2}},3.1) end
		else
			local relieved=night and math.floor(state.time/38)%2==i-3
			if relieved then
				if move(s,5,-98,6) then s.action="Sleep" end
			else s.say=loop(s,i==3 and west or east,i==3 and 5.2 or 5.6) end
		end
		if (i==3 or i==4) and s.say then
			local other=people[7-i]
			if other.dead or distance(s,other.x,other.z)>12 then s.say=nil else face(s,other.x,other.z) end
		end
		if s.say then s.action="Point" end
	end
	local function guard(s,night,players)
		local t=state.time
		if not s.uniform then
			if move(s,-7,-97,8) then
				face(s,-7,-100)
				s.action="Lift"
				s.armAt=s.armAt or t+1.6
				if t>=s.armAt then s.uniform=true end
			end
			return
		end
		-- Не прерываем подъём и спуск приветствием посреди лестницы.
		if not s.climb and t>=(s.saluteAt or 0) then
			for _,p in players do
				if distance(s,p.x,p.z)<17 then
					s.saluteAt,s.salute=t+26,t+1.4
					face(s,p.x,p.z)
					break
				end
			end
		end
		if t<(s.salute or 0) then s.action="Salute" return end
		local climb=s.climb
		if climb then
			s.path=nil
			-- Подход с наружной стороны лестницы, переход через край только над настилом.
			local u=math.min(1,(t-climb)/5)
			if s.down then u=1-u end
			s.y=17+13*math.min(1,u/.73)
			s.z=-109+7.6*math.max(0,(u-.73)/.27)
			s.yaw=math.pi
			s.action=u<.73 and "Climb" or "Walk"
			s.walked+=state.dt*4
			if t>=climb+5 then
				s.climb=nil
				if s.down then s.down,s.round=nil,true else s.top=t+15 end
			end
		elseif s.top then
			s.yaw=math.pi+.65*math.sin(t)
			if t>s.top then s.top,s.down,s.climb=nil,true,t end
		elseif night then
			if move(s,10,-99,5) then s.action="Sit" end
		elseif s.round then
			loop(s,west,6.3)
			if s.index==#west then s.round=false s.index=1 end
		elseif move(s,-19,-109,6) then s.climb=t s.path=nil end
	end
	local hides={{25,-14},{23,-9},{12,-9},{-12,-7}}
	local function work(night,players)
		local t,free=state.time,state.free
		local speed=free and 6.4 or 4
		local miner,loader,pusher,porter=people[7],people[8],people[9],people[10]
		if free then guard(loader,night,players) end
		local stage=state.stage
		local carrier=free and miner or loader
		if not free or stage==1 or stage>=4 then
			if move(miner,20,-11,speed) then
				face(miner,20,-15)
				miner.action="Hammer"
				if stage==1 then
					state.work+=state.dt*(free and 1.4 or 1)
					if state.work>=3.8 then state.stage,state.work=2,0 end
				end
			end
		end
		if stage==2 then
			if move(carrier,20,-8,speed) then
				face(carrier,20,-11)
				carrier.action="Lift"
				if state.work>=.82 then carrier.held="Stone" end
				state.work+=state.dt
				if state.work>=1.8 then state.stage,state.work=3,0 end
			end
		elseif stage==3 then
			carrier.action="Carry"
			carrier.held="Stone"
			if move(carrier,15,-8,speed) then
				face(carrier,15,-6)
				state.stage=4
			end
		elseif not free then
			if move(loader,20,-8,speed) then loader.action="Lean" end
		end
		-- Тележка остаётся на рельсах, пока рабочий прячется и возвращается к рукояткам.
		local back=math.abs(pusher.z+6)>.04 or math.abs(pusher.x-state.cart-3)>.05
		local dest=back and state.cart+3 or (stage==4 or stage==5) and 6 or 18
		if move(pusher,dest,-6,speed*.8) and not back then
			if stage==4 then state.stage=5
			elseif stage==5 then
				state.work+=state.dt
				pusher.action="Push"
				if state.work>=1.8 then state.stage,state.work,state.sacks=6,0,(state.sacks or 0)+1 end
			elseif stage==6 then state.stage=1 end
		end
		if not back then
			pusher.yaw=math.pi/2
			pusher.action=pusher.action or "Cart"
			state.cart=pusher.x-3
		end
		if porter.loaded then
			porter.action,porter.held="Carry","Sack"
			if move(porter,-4,57,speed) then
				porter.loaded=nil
				state.shipped+=1
			end
		elseif move(porter,0,-6,speed) then
			face(porter,0,-10)
			porter.action="LoaderCheck"
			if (state.sacks or 0)>0 then
				porter.loaded=true
				state.sacks-=1
			end
		end
		if free and t%26<2 and stage==1 then
			pusher.say="И камни стали легче!"
			pusher.action="WipeBrow"
		end
	end

	-- При уходе плота не оставляем «замороженную» тревогу до следующего визита.
	function state:standDown()
		self.danger,self.scared=nil,nil
		for i=1,6 do
			local s=people[i]
			s.detected,s.target,s.noise,s.message,s.seen=false,nil,nil,nil,nil
			s.focus,s.cover,s.route,s.squad,s.path=nil,nil,nil,nil,nil
			s.visible,s.order={},{}
		end
	end

	function state:step(dt,players,night,los,noise)
		self.dt,self.time=dt,self.time+dt
		local now=self.time
		local crew={}
		for i,s in people do
			s.action,s.moving,s.say,s.held=nil,false,nil,nil
			if i>6 or s.dead then continue end
			table.insert(crew,s)
			if noise and distance(s,noise.x,noise.z)<=noise.range then
				s.noise={x=noise.x,y=noise.y,z=noise.z,t=now}
				self.danger=now+4
			end
			for _,p in players do
				local d=distance(s,p.x,p.z)
				local dot=(s.x-p.x)*math.sin(s.yaw)+(s.z-p.z)*math.cos(s.yaw)
				if d<=(night and 48 or combat.aggro) and (d<16 or dot>d*.32) and los(s,p) then
					s.detected=true
				end
			end
		end
		if #crew==0 and not self.free then
			self.free,self.victory,self.work=true,now,0
			self.stage=self.cart<14.95 and 6 or 1
			self.danger=nil
		end
		local function safe(s,p)
			return nav.clear(s.x,s.z,p.x,p.z)
		end
		brain.step({safe=safe,los=los,random=math.random,tactics=tactics},now,crew,players,{},combat)
		for _,s in crew do
			if s.detected then self.danger=now+2 end
			if s.detected or (s.noise and now-s.noise.t<combat.hearCheck) then
				local o=s.order
				if o.move and s.id~=1 then move(s,o.move.x,o.move.z,o.speed) end
				if o.path and s.id~=1 then
					local path=nav.route(s,o.path.x,o.path.z)
					s.route={goal=o.path,at=1}
					for _,p in path do table.insert(s.route,{x=p[1],z=p[2],y=nav.height(p[1],p[2])}) end
				end
				if s.target then face(s,s.target.x,s.target.z) s.action="Aim" end
				if o.fire then s.shot=now end
				if o.caller or (s.target and not s.warned) then
					s.warned,s.callUntil=true,now+1.6
				end
				if now<(s.callUntil or 0) then s.say="Тревога!" end
			else s.warned=false duty(s,night) end
		end
		if self.victory and now-self.victory<4.6 then
			local elapsed=now-self.victory
			for i=7,10 do
				local s=people[i]
				s.action=elapsed<2 and (i%2==0 and "LoaderJoyA" or "MechanicJoyB") or elapsed<3.4 and "Thanks" or "Wave"
				s.yaw=math.pi
				if i==8 then s.say="Спасибо!" end
			end
		elseif now<(self.danger or 0) then
			self.scared=self.scared or now
			for i=7,10 do
				local s,p=people[i],hides[i-6]
				if now-self.scared<.64 then s.action="Flinch"
				elseif move(s,p[1],p[2],9) then s.action="Cower" else s.action="Run" end
			end
		else
			self.scared=nil
			work(night,players)
		end
		for i,s in people do
			local clip=s.action or (s.moving and "Walk" or "LoaderIdle")
			if clip~=s.clip then s.clip,s.start=clip,now end
		end
	end
	function state:snapshot()
		local frame={time=self.time,free=self.free,stage=self.stage,cart=self.cart,shipped=self.shipped,work=self.work,sacks=self.sacks or 0}
		for i,s in people do
			frame[i]={s.x,s.y,s.z,s.yaw,s.walked,s.clip,self.time-s.start,s.uniform or false,
				s.dead or false,s.held or false,s.say or false,self.time-(s.shot or -10)}
		end
		return frame
	end
	return state
end
return Shift
