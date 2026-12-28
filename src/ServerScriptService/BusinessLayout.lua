-- Привязка старых профессий и фаз выработки к разметке пяти промыслов.
local Layout=require(script.Parent.SiteLayout)
local defs=require(script.Parent.BusinessDefs)
local Placer=require(script.Parent.SitePlacer)
local Chain=require(script.Parent.BusinessChain)
local Factory={}
local V,C=Vector3.new,CFrame.new

-- Консервативный проход для рабочего с грузом. Стойки коптильни стоят прямо
-- на диагоналях к складу, у канатной станок проходит перед колоннами.
local offset={
	smoked={unhook=-4.5,receive=9,store=9,supply=9,clean=9,pack=-9,stack=-9,ship=-9},
	rope={tie=8,turn=13,twist=-13,coil=-10,["return"]=12},
	juice={assist=3,press=-3},
}
local lane={smoked=-5.4,rope=-7,stone=-6.8,juice=-6.8,salt=-5.5}

function Factory.build(plot,id,level,storage)
	local def=defs["Biz_"..Layout.business[id].."_L"..level]
	local marks={}
	for name,mark in def.marks do
		local x,y,z=table.unpack(mark.p)
		local key=name:match("^wp_(%w+)_1$")
		if key then
			if z==-4.35 then z=lane[id] end
			if math.abs(x)>=14 and z<=-10 then x=math.sign(x)*13 end
			x=offset[id] and offset[id][key] or x
		end
		marks[name]=plot.origin*V(x,y,z)
	end
	plot.factory=Factory
	plot.blueprint,plot.marks=def,marks
	plot.points={Intake=plot.origin*V(8,0,-12),Dispatch=plot.origin*V(-8,0,-12),
		Work=plot.origin*V(0,0,lane[id]),Contact=marks.Hand_Feed,Board=plot.origin*V(0,0,-19),
		Source=marks.wp_receive_1,Stock=marks.wp_stack_1,Dock=marks.wp_ship_1,Cash=marks.PlateAnchor}
	return Placer.build(def,plot.origin,storage)
end

local function key(step)
	return step.marker:match("^wp_(%w+)_1$")
end
local clips={receive="Lift",store="Lower",supply="Lower",pack="Lift",stack="Lower",ship="LoadBoat",
	assist="PressRight",turn="Crank",["return"]="LoaderIdle",unhook="Unhook",press="PressLeft",pour="Bottle",
	tie="Comb",twist="Twist",coil="Coil"}

-- Доли цикла задаёт экономика. Внутри доли длительность остановки даёт JSON,
-- к ней добавляется путь от предыдущей точки и возврат на свой пост.
local function sequence(plot,role,steps,u,buyer)
	local home=plot.points[role]
	local prev=home
	local segments,total={},0
	local function add(dest,step,seconds,index)
		if step and step.walkBackward then
			total+=seconds
			table.insert(segments,{a=prev,b=dest,finish=total,duration=seconds,back=step})
			prev=dest
			return
		end
		local length=(dest-prev).Magnitude
		if length>.01 then
			total+=length/8
			table.insert(segments,{a=prev,b=dest,finish=total,duration=length/8,carry=step})
		end
		if step then
			total+=seconds
			table.insert(segments,{a=dest,step=step,finish=total,duration=seconds,index=index})
		end
		prev=dest
	end
	for i,step in steps do
		if (not step.when or buyer) and (step.who~="Intake" or i<=3) then
			if buyer and key(step)~="stack" and key(step)~="ship" then continue end
			add(plot.marks[step.marker],step,step.seconds,i)
		end
	end
	add(home)
	for _,s in segments do
		if total*u>s.finish then continue end
		local t=math.clamp(1-(s.finish-total*u)/s.duration,0,1)
		if s.b then
			local delta=s.b-s.a
			if s.back then
				return {pos=s.a:Lerp(s.b,t),face=-delta,delta=delta,u=t,clip="DrawStrand",step=s.back}
			end
			local k=s.carry and key(s.carry)
			local prop=(k=="store" or k=="supply") and "raw" or k=="stack" and "box" or k=="ship" and "shipment" or nil
			return {pos=s.a:Lerp(s.b,t),face=delta,delta=delta,u=t,clip=prop and "Carry" or "Walk",prop=prop}
		end
		local step=s.step
		local contact=plot.marks[step.hand]
		local face=plot.origin:VectorToWorldSpace(V(table.unpack(plot.blueprint.marks[step.marker].face)))
		local clip=clips[key(step)] or Chain.defs[plot.state.id].clips[s.index]
		return {pos=s.a,face=face,clip=clip,contact=contact,step=step,u=t}
	end
end

function Factory.task(plot,role,view)
	local phase=view.phase
	local p=plot.state.progress
	local action
	if view.staff.Work and not view.danger then
		local steps=plot.blueprint.steps
		if role==phase.role then
			if phase.object=="raw" then action=sequence(plot,role,steps.Intake,p*4)
			elseif phase.object=="box" then action=sequence(plot,role,steps.Dispatch,(p-.75)*4)
			elseif phase.object=="shipment" then action=sequence(plot,role,steps.Dispatch,view.ship,true)
			elseif phase.object=="machine" then action=sequence(plot,role,steps.Work,(p-.25)*2) end
		elseif role=="Intake" and phase.object=="machine" then
			local work=sequence(plot,"Work",steps.Work,(p-.25)*2)
			if work and work.step and work.step.parallel then
				local target=plot.marks[work.step.parallel]
				local home=plot.points.Intake
				local t=math.min(1,work.u*4,(1-work.u)*4)
				local pos=home:Lerp(target,t)
				local back=plot.marks.wp_return_1
				if back and work.u>.75 then
					local u=(work.u-.75)*4
					pos=u<.3 and target:Lerp(back,u/.3) or back:Lerp(home,(u-.3)/.7)
				end
				for _,step in steps.Intake do
					if step.marker==work.step.parallel then
						action={pos=pos,face=-plot.origin.LookVector,clip=t<1 and "Walk" or clips[key(step)],
							step=step,u=work.u,contact=plot.marks[step.hand]}
					end
				end
			end
		end
	end
	return action or {pos=plot.points[role],face=-plot.origin.LookVector,clip=view.danger and "Cower" or "LoaderIdle"}
end

function Factory.animate(plot,view)
	local active={}
	for _,actor in view.actors do
		local a=actor.action
		local step=a and a.step
		if step then
			if step.move then active[step.move]=a.u end
			for _,name in step.alsoMove or {} do active[name]=a.u end
		end
	end
	for _,m in view.moving do
		local name=m.part.Name:match("^(Move_%w-)__")
		local move=plot.blueprint.moves[name]
		if not move then continue end
		local t=active[name] or 0
		local pulse=name=="Move_Shuttle" and t or math.sin(t*math.pi)^2
		local pivot=plot.origin*C(table.unpack(move.pivot))
		local axis=V(table.unpack(move.axis))
		local delta
		if move.mode=="reel" then
			local d=move.amount*pulse
			m.part.Size=m.size*V(1,1-d/move.restLength,1)
			delta=C(axis*d*.5)
		elseif move.mode=="slide" then delta=C(axis*move.amount*pulse)
		else
			local angle=move.amount*(move.mode=="spin" and t or math.sin(t*math.pi*2))
			delta=C(axis*(move.travel or 0)*pulse)*CFrame.fromAxisAngle(axis,math.rad(angle))
		end
		m.part.CFrame=pivot*delta*pivot:ToObjectSpace(m.cf)
	end
end
return Factory
