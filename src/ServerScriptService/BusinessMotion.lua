-- Из одной доли партии восстанавливаются исполнитель, груз и обе стороны передачи.
local M = {}
-- Длину и хват рассчитываем один раз по ударному ключу. В движении инструмент жёсткий.
function M.grip(arm,contact)
	local hand = arm*Vector3.new(0,-.8,0)
	local length = (contact-hand).Magnitude
	if length<.1 then return CFrame.new(0,-.8,-.4),.8 end
	local axis = CFrame.lookAt(hand,contact)
	return arm:ToObjectSpace(axis*CFrame.new(0,0,-length*.5)),length
end

local function norm(t,a,b) return math.clamp((t-a)/(b-a),0,1) end
local function still(point,clip,face,prop)
	return {pos=point,clip=clip,face=face,prop=prop}
end
local function walk(a,b,t,clip,prop,back)
	local v = b-a
	return {pos=a:Lerp(b,t),clip=clip or "Walk",face=back and -v or v,prop=prop,delta=v,u=t}
end

local function intake(p,jobs,id,u)
	local start = jobs.Intake and p.Intake or p.Work
	local finish = jobs.Intake and p.Intake or p.Work
	local load = ({plank="CarryLog",salt="CarrySack"})[id] or "CarryBasket"
	if u<.35 then return walk(start,p.Source,u/.35) end
	if u<.46 then return still(p.Source,"Lift",p.Intake-p.Source,"raw") end
	if u<.9 then return walk(p.Source,finish,norm(u,.46,.9),load,"raw") end
	return still(finish,"Lower",p.Contact-p.Work,"raw")
end

local function dispatch(p,jobs,u)
	local start = jobs.Dispatch and p.Dispatch or p.Work
	if u<.12 then return still(start,"Lift",p.Contact-p.Work,"box") end
	if u<.53 then return walk(start,p.Stock,norm(u,.12,.53),"Carry","box") end
	if u<.65 then return still(p.Stock,"Lower",p.Stock-start,"box") end
	return walk(p.Stock,start,norm(u,.65,1))
end

function M.task(plot,role,view,now)
	if plot.factory then return plot.factory.task(plot,role,view) end
	local s,p,phase,staff = plot.state,plot.points,view.phase,view.staff
	local f = s.progress
	local stand = p[role]
	local inside = -plot.origin.LookVector
	if not staff.Work then return still(stand,"LoaderIdle",inside) end
	if view.danger then return still(stand,"Cower",inside) end
	if s.id=="pearl" and plot.shallow and role=="Intake" then
		local depth = phase.object=="raw" and math.sin(f*4*math.pi)^2 or 0
		local surface = plot.shallow-Vector3.yAxis*(2.5+3.1*depth)
		return still(surface,depth>.2 and "Dive" or "HaulShells",p.Work-surface)
	end
	local sale = plot.saleAt and now-plot.saleAt
	if sale and sale<3 then return still(stand,role=="Work" and "MechanicJoyA" or "LoaderJoyB",-inside) end
	if phase.object=="shipment" then
		local u = view.ship
		if role==phase.role then
			if u<.24 then return walk(stand,p.Stock,u/.24,"PushCart") end
			if u<.32 then return still(p.Stock,"Lift",p.Dock-p.Stock,"shipment") end
			if u<.55 then return walk(p.Stock,p.Dock,norm(u,.32,.55),"Carry","shipment") end
			if u<.67 then return still(p.Dock,"LoadBoat",p.Dock-p.Stock) end
			if u<.79 then return walk(p.Dock,p.Stock,norm(u,.67,.79)) end
			return walk(p.Stock,stand,norm(u,.79,1))
		end
		if role=="Work" and p.Rest then
			if u<.35 then return walk(stand,p.Rest,u/.35) end
			if u>.65 then return walk(p.Rest,stand,norm(u,.65,1)) end
			stand=p.Rest
		end
		return still(stand,role=="Work" and "Count" or "Talk",p.Dock-stand)
	end
	if phase.object=="machine" then
		local u = (f-.25)*2
		if s.id=="rope" and role=="Intake" and u>=.25 and u<.75 then
			local far = stand:Lerp(p.Source,.68)
			if u<.6 then return walk(stand,far,norm(u,.25,.6),"DrawStrand",nil,true) end
			return walk(far,stand,norm(u,.6,.75))
		elseif s.id=="juice" and role=="Intake" and u>=.25 and u<.75 then
			return still(stand,u<.5 and "PressRight" or "PressLeft",p.Work-stand)
		end
	end
	if s.id=="plank" and phase.object=="raw" and staff.Intake and (role=="Work" or role=="Intake") then
		local a = intake(p,staff,s.id,f*4)
		if role=="Work" then
			a.pos+=p.Work-p.Intake
			a.prop=nil
		elseif a.prop then a.prop="timber" end
		a.face=inside
		return a
	end
	if phase.role==role then
		if phase.object=="raw" then return intake(p,staff,s.id,f*4) end
		if phase.object=="box" then return dispatch(p,staff,(f-.75)*4) end
		return still(stand,phase.clip,inside)
	end
	if role=="Work" and phase.object=="raw" then
		return still(stand,f>.2 and "Lift" or "MechanicCheck",p.Intake-stand)
	end
	if role=="Intake" and phase.step==1 and f<.31 and (s.id=="salt" or s.id=="juice") then
		return still(stand,"Pour",inside)
	end
	if role=="Work" and phase.object=="box" then
		return still(stand,f<.81 and "Lower" or "WipeBrow",p.Dispatch-stand)
	end
	if view.wave and now<view.wave then return still(stand,"Wave",-inside) end
	local offset = role=="Intake" and 0 or 3
	local rest = {"Talk","WipeBrow","Stretch","Drink","LoaderCheck","Sit","Stack","LoaderIdle"}
	local clip = rest[1+(math.floor(now/4)+offset)%#rest]
	return still(stand,clip,role=="Work" and inside or p.Work-stand)
end
return M
