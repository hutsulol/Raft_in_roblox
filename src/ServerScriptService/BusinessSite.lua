local Kit = require(script.Parent.BusinessKit)
local Deck = require(script.Parent.WorkerDeck)
local Site = {}
local C,V = CFrame.new,Vector3.new

local function ground(island)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = {island}
	params.RespectCanCollide = true
	return function(pos)
		local hit = workspace:Raycast(pos+V(0,70,0),V(0,-155,0),params)
		return hit and hit.Position.Y
	end
end

-- Для старых островов без разметки допускаем только проверенную ровную поляну.
local function survey(island, height, water)
	local center = island:GetAttribute("LandCenter") or island:GetPivot().Position
	for i=0,24 do
		local dir = CFrame.Angles(0,i*2.4,0).LookVector
		local p = center + dir*(math.sqrt(i)*13)
		local y = height(p)
		if not y or y < water+.3 then continue end
		local base = CFrame.lookAt(V(p.X,y,p.Z),V(p.X,y,p.Z)+dir)
		local ok = true
		for x=-24,24,4 do
			for z=-16,16,4 do
				local h = height(base*V(x,0,z))
				if not h or math.abs(y-h)>.1 then ok=false break end
			end
			if not ok then break end
		end
		if ok then return base end
	end
end

-- Ищем прямой выход от двора в море. Проверяем всю ширину корпуса.
local function berth(origin, height, water)
	local best,dist,shallow
	for _,angle in {0,25,-25,55,-55,90,-90,135,-135,180} do
		local ray = origin*C(16,0,-13)*CFrame.Angles(0,math.rad(angle),0)
		local edge, shoal = 0,false
		for j=4,200,4 do
			local h = height(ray*V(0,0,-j))
			if h and h>=water-.5 then edge=j shoal=false
			elseif h and h>water-10 and h<water-5.8 and not shoal then
				shoal = ray*V(0,water-ray.Y,-j)
			end
		end
		if edge>155 then continue end
		local dock = ray*C(0,water-ray.Y,-edge-19)
		local clear = true
		for x=-8,8,4 do
			for z=-61,15,4 do
				local h = height(dock*V(x,0,z))
				if h and h>water-1.6 then clear=false break end
			end
			if not clear then break end
		end
		local score = edge+math.abs(angle)*.35
		if shoal and (shoal-dock.Position).Magnitude<19 then shoal=false end
		if clear and (not best or score<dist) then best,dist=dock,score end
		if shoal and (not shallow or (shoal-origin.Position).Magnitude<(shallow-origin.Position).Magnitude) then shallow=shoal end
	end
	return best,shallow
end

function Site.find(island, saved)
	local markers = island:FindFirstChild("Markers")
	local site = markers and markers:FindFirstChild("BusinessSite")
	local layout=require(script.Parent.SiteLayout)
	if layout.DENS_ENABLED and markers and not site and not saved
		and (markers:FindFirstChild("CampSite") or markers:FindFirstChild("DenSite")) then return end
	local anchor = site and site:FindFirstChild("BuildingOrigin")
	local water = workspace:GetAttribute("WaterY") or 0
	local height = ground(island)
	local origin = anchor and anchor.CFrame
	if not origin and saved and type(saved.rel)=="table" and #saved.rel==12 then
		origin = island:GetPivot()*C(table.unpack(saved.rel))
	end
	origin = origin or survey(island,height,water)
	if not origin then return end
	local dock,shallow = berth(origin,height,water)
	if not dock and not saved then return end
	if not shallow and saved and type(saved.shoal)=="table" and #saved.shoal==3 then
		shallow=origin*V(table.unpack(saved.shoal))
	end
	return {modern=layout.DENS_ENABLED,origin=origin, island=island, markers=site, berth=dock, shallow=shallow, posts={}}
end

function Site.obstacles(model,collidersOnly)
	local obstacles = {}
	for _,p in model:GetDescendants() do
		if p:IsA("BasePart") and (p.CanCollide or not collidersOnly and p.Transparency < .95) and not p.Name:match("^Move_") then
			local box = Deck.box(p.CFrame,p.Size,p:IsA("WedgePart"))
			box.name = p.Name
			table.insert(obstacles,box)
		end
	end
	return obstacles
end

function Site.clear(points, obstacles)
	local bounds = {{cf=C(0,2.85,0),size=V(4.2,5.6,4.2)}}
	for _,pair in {{"Source","Intake"},{"Source","Work"},{"Intake","Work"},{"Work","Dispatch"},{"Work","Stock"},{"Dispatch","Stock"},{"Stock","Dock"}} do
		local a,b = points[pair[1]],points[pair[2]]
		local frame = CFrame.lookAt(a,V(b.X,a.Y,b.Z))
		if not Deck.fits(frame,bounds,obstacles,b-a) then return false,pair[1].." → "..pair[2] end
	end
	return true
end

-- Внешние остановки площадки стыкуем с внутренними проходами станка.
local function connect(plot, points, obstacles)
	if not plot.markers then return end
	local routes = plot.markers:FindFirstChild("Routes") or plot.markers
	local board = Deck.box(C(points.Board+V(0,3,0))*plot.origin.Rotation,V(9,6,.45))
	table.insert(obstacles,board)
	for role,key in {Intake="Source",Dispatch="Dock",Work="Rest"} do
		local route = routes:FindFirstChild(role)
		if not route then continue end
		local from = role=="Dispatch" and points.Stock or points[role]
		local limit = 32
		for _,stop in route:GetChildren() do
			if not stop:IsA("BasePart") or not stop.Name:match("^Stop%d+$") then continue end
			local b = stop.CFrame.Position
			local localPos = plot.origin:PointToObjectSpace(b)
			local d = (b-from).Magnitude
			if math.abs(localPos.Y)>.1 or d<5 or d>=limit then continue end
			if role=="Intake" and (localPos.X> -12 or localPos.Z> -8) then continue end
			if role=="Dispatch" and (localPos.X<10 or localPos.Z> -10) then continue end
			if role=="Work" and (math.abs(localPos.X)>3 or localPos.Z> -10) then continue end
			local frame = CFrame.lookAt(from,b)
			local body = {{cf=C(0,2.85,0),size=V(4.2,5.6,4.2)}}
			if role=="Intake" then
				local solo = CFrame.lookAt(points.Work,b)
				if not Deck.fits(solo,body,obstacles,b-points.Work) or not Deck.fits(frame+(points.Work-from),body,obstacles,b-from) then continue end
			end
			if Deck.fits(frame,body,obstacles,b-from) then
				points[key],limit=b,d
			end
		end
	end
end

function Site.model(plot, id, template, level)
	if plot.modern and require(script.Parent.SiteLayout).business[id] then
		local model=require(script.Parent.BusinessLayout).build(plot,id,level or 0)
		plot.obstacles=Site.obstacles(model,true)
		return model
	end
	local model
	if template and template:IsA("Model") then
		model = template:Clone()
		for _,p in model:GetDescendants() do
			if p:IsA("BaseScript") then p:Destroy()
			elseif p:IsA("BasePart") then p.Anchored=true end
		end
		model:PivotTo(plot.origin)
	else model = Kit.build(id,plot.origin) end
	local points = {}
	local defaults = table.clone(Kit.points)
	defaults.Contact = Kit.contact[id]
	for name,pos in defaults do
		local marker = model:FindFirstChild("wp_"..name,true)
		if marker and marker:IsA("Attachment") then points[name]=marker.WorldPosition
		elseif marker and marker:IsA("BasePart") then points[name]=marker.CFrame.Position
		else points[name]=plot.origin*pos end
	end
	local obstacles = Site.obstacles(model)
	local ok,why = Site.clear(points,obstacles)
	if not ok and template then
		warn("[Промыслы] Перекрыт путь "..why.." в "..model.Name)
		model:Destroy()
		return Site.model(plot,id)
	end
	connect(plot,points,obstacles)
	plot.points,plot.obstacles = points,obstacles
	return model
end
return Site
