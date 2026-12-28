-- Координаты от основания. Открытый фасад смотрит на −Z, рабочая полоса перед прилавком.
local Kit = {}
local V,C,A = Vector3.new,CFrame.new,CFrame.Angles
local rgb = Color3.fromRGB
local oak, pine, dark = rgb(130,84,54),rgb(188,135,81),rgb(73,51,43)
local cream, stone, iron = rgb(243,220,172),rgb(121,113,102),rgb(62,71,73)
local red, sea, green = rgb(167,57,41),rgb(43,106,112),rgb(59,103,78)
local metal, wood, brick = Enum.Material.Metal,Enum.Material.Wood,Enum.Material.Slate
local round, ball = Enum.PartType.Cylinder,Enum.PartType.Ball
Kit.points = {Source=V(-17,0,-10),Intake=V(-6,0,-6),Work=V(0,0,-6),Dispatch=V(6,0,-6),
	Stock=V(16,0,-6),Dock=V(16,0,-13),Cash=V(21,3,-10),Board=V(0,0,-15)}
Kit.contact = {smoked=V(-1,3,-2.36),salt=V(-.52,3.54,-2.56),plank=V(-1,3.9,-1.96),
	rope=V(-1,4.35,-1.98),juice=V(0,4.4,-2.45),stone=V(-.96,4.43,-2.72),
	tool=V(-.44,3.72,-2.25),pearl=V(-.68,3.24,-2.62)}

-- Один и тот же груз на площадке, в руках и на лотке станка.
function Kit.raw(id)
	if id=="plank" then return V(3.9,.92,.92),oak,round end
	if id=="stone" then return V(1.63,1.31,1.4),stone end
	if id=="salt" then return V(1.64,1.28,1.47),cream,ball end
	return V(1.65,1.18,1.45),pine
end
function Kit.contents(id,add)
	if id=="plank" or id=="stone" or id=="salt" then return end
	for i=-1,1 do
		local x=i*.49
		if id=="smoked" then
			add(C(x,.68,0),V(.42,.44,1.23),sea,ball)
			add(C(x,.7,.58)*A(.36,0,0),V(.39,.48,.15),green)
		elseif id=="juice" then
			for j=-1,1 do add(C(x,.66+(j==0 and .17 or 0),j*.43),V(.49,.58,.46),rgb(250,158+i*20,42),ball) end
		elseif id=="tool" then
			add(C(x,.73,0)*A(.32*i,i*.36,0),V(.29,.34,1.4),iron)
			add(C(x,.82,.22)*A(0,0,i*.7),V(.41,.59,.79),i==0 and red or stone,round)
		elseif id=="rope" then
			add(C(x,.73,0)*A(0,1.57,.14*i),V(1.83,.48,.48),cream,round)
		else
			add(C(x,.76,0)*A(i*.33,0,0),V(.47,.57,.97),stone,ball)
		end
	end
end

function Kit.build(id,origin)
	local model = Instance.new("Model")
	model.Name = "Biz_"..id
	local accent = ({salt=red,plank=green,smoked=sea,juice=red,stone=iron,tool=dark,rope=oak,pearl=sea})[id]
	local function part(name,pos,size,color,mat,rot,solid,shape,mask)
		local p = Instance.new("Part")
		p.Name,p.Size,p.CFrame = name,size,origin*C(pos)*(rot or CFrame.identity)
		p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery = true,solid==true,false,solid==true
		p.Material,p.Color = mat or wood,color
		if shape then p.Shape = shape end
		if mask then p:SetAttribute("LevelMask",mask) end
		p.Parent = model
		return p
	end
	for k,point in Kit.points do
		part("wp_"..k,point,V(.1,.1,.1),dark).Transparency = 1
	end
	part("wp_Contact",Kit.contact[id],V(.1,.1,.1),dark).Transparency = 1
	for _,x in {-19,-9,9,19} do
		for _,z in {0,12} do
			part("Foot",V(x,1,z),V(1.7,2.1,1.7),stone,brick,nil,true)
			part("Post",V(x,6,z),V(1.1,8,1.1),dark,wood,nil,true)
			for _,y in {2.3,9.3} do part("Band",V(x,y,z),V(1.2,.35,1.2),iron,metal) end
			for _,s in {-1,1} do
				if math.abs(x+s*2)<20 then part("Brace",V(x+s*1.35,8.55,z),V(.54,3.8,.57),oak,wood,A(0,0,-s*.78)) end
			end
		end
		part("Tie",V(x,10,6),V(1,1,14),dark)
	end
	for _,z in {0,12} do part("Beam",V(0,10,z),V(40,.88,1.2),oak) end
	for _,side in {-1,1} do
		local tilt = A(side*.45,0,0)
		for j=-10,10 do
			local tint = j==-7 and side==-1 and oak or accent:Lerp(dark,(j*7%5)*.045)
			local pos = V(j*2,12.12,6+side*3.82)
			part("Roof",pos,V(2,.32,8.53),tint,metal,tilt,true)
			part("Rib",pos+V(-.94,.19,0),V(.14,.16,8.55),tint:Lerp(cream,.1),metal,tilt)
		end
	end
	for j=-3,3 do part("Ridge",V(j*6,14.04,6),V(6,.65,.82),dark,wood,nil,false,round) end
	-- Задняя стенка с настоящим проёмом, ставнями и подоконником.
	part("Base",V(-14,1.72,12),V(9,3.5,1.2),stone,brick,nil,true)
	for j=-4,4 do
		local h = math.abs(j)<2 and 2 or 6
		part("Siding",V(-14+j,9.5-h/2,12),V(1,h,1),sea:Lerp(dark,(j%3)*.09),wood,nil,true)
	end
	for _,i in {-1,0,1} do
		part("Sash",V(-14+1.5*i,5.5,11.46),V(.19,4,.2),cream)
		part("Sill",V(-14,5.5+2*i,11.46),V(3.55,.18,i==-1 and .85 or .23),cream)
	end
	for j=0,6 do part("Shutter",V(-16.65,3.85+j*.55,11.3),V(1.65,.53,.27),green) end
	for i=0,5 do part("Chip",V(-10.8+i%3*.38,7+i*.24,11.46),V(.42,.24,.1),pine,wood,A(0,0,i*.7)) end
	for _,x in {-18,10} do
		part("Chain",V(x,8.58,-.8),V(.12,2,.12),iron,metal)
		local lamp = part("Lamp",V(x,7.44,-.8),V(.76,1.1,.76),cream,Enum.Material.Neon)
		local light = Instance.new("PointLight")
		light.Color,light.Range,light.Brightness,light.Parent = cream,19,1.6,lamp
		for _,y in {6.86,8} do part("Cap",V(x,y,-.8),V(1,.17,1),iron,metal) end
	end
	for j=0,8 do
		part("Awning",V(-15+j*1.4,9,-1.7),V(1.4,.18,3.5),j%2==0 and cream or red,wood,A(-.38,0,0))
	end
	for i=1,5 do
		local x,z = i<=3 and -17+(i-1)*2.5 or 12+(i-4)*2.5,i<=3 and 3.5 or 9
		part("Barrel",V(x,1.5,z),V(3,2.25,2.25),oak,wood,A(0,0,1.57),true,round)
		for _,y in {.36,2.48} do part("Hoop",V(x,y,z),V(.26,2.33,2.33),iron,metal,A(0,0,1.57),false,round) end
	end
	for _,x in {-3.7,3.7} do
		for _,z in {-2.6,-.6} do part("Leg",V(x,1.15,z),V(.56,2.35,.56),dark,wood,nil,true) end
	end
	part("Bench",V(0,2.44,-1.6),V(8.8,.42,3.1),oak,wood,nil,true)
	for _,s in {-1,1} do
		part("Tray",V(s*5.65,2.47,-2.12),V(2.5,.36,1.7),pine,wood,nil,true)
		part("Stand",V(s*6.4,1.14,-2.45),V(.5,2.3,.5),oak,wood,nil,true)
	end
	part("Cash",V(21,1.3,-10),V(2.4,2.65,2.2),dark,wood,nil,true)
	for _,x in {20.25,21.75} do part("Lock",V(x,1.35,-10),V(.28,2.71,2.28),pine,metal) end
	-- Защищённая площадка для сырья и три видимых улучшения.
	part("Supply",V(-17,1.1,-3.5),V(5,2.2,2.2),oak,wood,nil,true)
	if id~="plank" then
		local size,color,shape=Kit.raw(id)
		for _,x in {-18,-16} do
			local pos=V(x,2.2+size.Y*.5,-3.5)
			part("Raw",pos,size,color,wood,nil,false,shape)
			Kit.contents(id,function(cf,sz,tint,form)
				part("Raw",pos+cf.Position,sz,tint,metal,cf.Rotation,false,form)
			end)
		end
	end
	for j=-2,2 do
		part("Slat",V(-17+j,1.1,-4.64),V(.91,2.18,.16),pine)
		part("Canopy",V(14+j*2,9,-1.7),V(2,.23,3.6),j%2==0 and cream or accent,wood,A(-.4,0,0),false,nil,12)
		part("Reserve",V(12+j,1.1,4),V(.94,2.2,2),pine,wood,nil,false,nil,14)
	end
	part("Mast",V(8,15,6),V(.36,9,.36),dark,wood,nil,false,nil,8)
	part("Pennant",V(10.5,18,6),V(5,2.6,.18),red,wood,nil,false,nil,8)
	part("Stripe",V(10.5,18,5.88),V(5,.42,.09),cream,wood,nil,false,nil,8)
	local signColor = ({smoked=red,plank=green,salt=sea,stone=dark,tool=red,rope=oak,juice=green,pearl=sea})[id]
	part("Sign",V(0,10.45,-1.05),V(11,3.8,.55),signColor)
	for _,y in {8.56,12.34} do part("Trim",V(0,y,-1.11),V(11.45,.24,.68),pine) end
	local function icon(x,y,w,h,angle,shape)
		part("Emblem",V(x,10.45+y,-1.43),V(w,h,.18),cream,wood,A(0,0,angle or 0),false,shape)
	end
	if id=="smoked" then
		icon(0,0,5,2,0,ball)
		icon(2.6,0,1.3,1.3,.78)
		part("Eye",V(-1.35,10.7,-1.56),V(.42,.42,.13),dark,wood,nil,false,ball)
	elseif id=="plank" then
		for i=-1,1 do icon(0,i*.8,6,.49,.11) end
	elseif id=="tool" then
		icon(0,0,4,.52,.65)
		icon(1.43,1,1.94,.88,-.92)
	elseif id=="juice" then
		icon(0,-.27,2.1,2.2,-.25,ball)
		icon(-.68,1.05,1.48,.61,-.45,ball)
	elseif id=="rope" then
		for i=0,11 do icon(1.32*math.cos(i*.524),1.32*math.sin(i*.524),.41,.84,i*.524) end
	else
		for _,x in {-1.65,0,1.65} do icon(x,x==0 and .5 or -.46,1.42,1.42,id=="salt" and .78 or 0,id=="pearl" and ball or nil) end
	end
	local function pan(x,mask)
		part("Pan",V(x,3,-1.5),V(.8,3,3),iron,metal,A(0,0,math.pi/2),false,round,mask)
		part("Brine",V(x,3.43,-1.5),V(.1,2.7,2.7),sea,metal,A(0,0,math.pi/2),false,round,mask)
		part("Embers",V(x,1.95,-1.5),V(.65,2,2),red,Enum.Material.Neon,A(0,0,math.pi/2),false,round,mask)
	end
	if id=="smoked" then
		for _,x in {-3,3} do part("Rack",V(x,4.7,-1.6),V(.36,4.1,.36),dark) end
		part("Rail",V(0,6.65,-1.6),V(6.6,.32,.32),iron,metal)
		for j=-2,2 do
			part("Hook",V(j*1.13,6.12,-1.6),V(.1,1,.1),iron,metal)
			part("Move_Fish",V(j*1.13,4.94,-1.6),V(.8,1.86,.52),sea,wood,nil,false,ball)
			part("Move_Tail",V(j*1.13,5.83,-1.6),V(.62,.56,.17),sea,wood,A(0,0,.79))
		end
		part("Coals",V(0,2.82,-1.5),V(5.2,.34,1.7),red,Enum.Material.Neon)
		part("Flue",V(-5,9,4),V(2.2,18,2.2),stone,brick,nil,true)
		part("Crown",V(-5,17.8,4),V(2.8,.68,2.8),dark,brick)
	elseif id=="salt" then
		pan(0)
		pan(3.15,14)
		part("Move_Heap",V(0,3.48,-1.5),V(2.45,1.75,2.45),cream,Enum.Material.Sand,nil,false,ball)
		for i=1,3 do part("Sack",V(-8+i*1.6,1.2,4),V(1.65,2.5,1.65),cream,Enum.Material.Fabric,nil,true,ball) end
	elseif id=="plank" then
		for _,x in {-3.5,3.5} do part("Frame",V(x,4.55,-1),V(.56,4.2,.8),dark) end
		part("Move_Saw",V(0,3.94,-1.85),V(6,.69,.14),iron,metal)
		for i=-5,5 do part("Move_Tooth",V(i*.52,3.57,-1.85),V(.34,.34,.15),iron,metal,A(0,0,.78)) end
		part("Move_Board",V(0,2.84,-2),V(5,.33,1.32),pine)
		for i=0,2 do part("Log",V(-17,2.75+i*.95,-3.5),V(5,1,1),dark,wood,nil,false,round) end
	elseif id=="rope" then
		part("Axle",V(-4,3.6,-1.6),V(2,1.2,1.2),dark,wood,nil,false,round)
		for j=0,3 do part("Move_Wheel",V(-4,4.36,-1.9),V(.4,3.4,.31),pine,wood,A(j*.785,0,0)) end
		for j=0,2 do part("Move_Strand",V(0,4.35+j*.13,-1.9),V(7.5,.15,.15),cream,wood,nil,false,round) end
		for i=0,2 do part("Coil",V(3,2.82+i*.32,-1),V(.31,1.65,1.65),pine,wood,A(0,0,1.57),false,round) end
	elseif id=="juice" then
		part("Drum",V(0,3.49,-1.25),V(1.68,3.7,3.7),pine,wood,A(0,0,1.57),false,round)
		part("Spindle",V(0,5.25,-1.25),V(.58,4.55,.58),iron,metal)
		part("Move_Press",V(0,5.48,-1.25),V(10,.47,.47),dark)
		local juice = rgb(255,157,31)
		for i=-2,2 do
			part("Mango",V(i*.61,4.41,-1.7),V(.69,.85,.67),juice,wood,A(0,0,i*.5),false,ball)
			local x = i*.76
			part("Bottle",V(x,1.11,-2.61),V(.66,2.22,.66),green,Enum.Material.SmoothPlastic).Transparency=.62
			part("Move_Fill",V(x,.85,-2.61),V(.54,1.7,.54),juice)
		end
		part("Move_Juice",V(0,2.18,-3.22),V(.19,1.34,.19),juice)
	elseif id=="stone" then
		part("Crane",V(6,9,1),V(1.25,18,1.25),dark,wood,nil,true)
		part("Jib",V(1.6,16.9,1),V(12,1,1),pine)
		part("Stay",V(3.2,15,1),V(7,.5,.5),oak,wood,A(0,0,.58))
		part("Pulley",V(0,8,1),V(.38,15.9,.38),iron,metal)
		part("Hoist",V(0,8.15,-.4),V(.58,.58,3.4),dark)
		part("Move_Cable",V(0,6.1,-1.72),V(.14,4.1,.14),dark)
		part("Move_Block",V(0,3.58,-1.72),V(3.9,1.86,2.4),stone,brick)
	elseif id=="tool" then
		part("Chimney",V(-4,9,1),V(2.85,18,2.6),stone,brick,nil,true)
		for j=0,4 do part("Cap",V(-4,15+j*.73,1),V(3.15,.42,2.9),dark,brick) end
		pan(-2.6)
		part("Anvil",V(.72,3,-1.9),V(2.75,.7,1.7),iron,metal)
		part("Move_Ingot",V(.43,3.54,-2.1),V(1.95,.36,.52),red,Enum.Material.Neon)
		part("Move_Bellows",V(3,3.4,-1.6),V(1.52,1.45,2),oak,wood,nil,false,ball)
	elseif id=="pearl" then
		for _,x in {-3,3} do
			part("Hook",V(x,4.35,-1.25),V(.25,3.4,.25),dark)
			for j=0,3 do part("Shell",V(x,3+j*.75,-1.38),V(.95,.74,.5),stone,brick,nil,false,ball) end
		end
		part("Line",V(0,6,-1.25),V(6.6,.15,.15),cream)
		part("Half",V(0,2.88,-1.66),V(3.5,.56,2.42),stone,brick,nil,false,ball)
		part("Move_Shell",V(0,3.23,-1.66),V(3.45,.52,2.38),cream,brick,nil,false,ball)
		part("Move_Pearl",V(0,3.58,-1.66),V(.91,.91,.91),cream,Enum.Material.SmoothPlastic,nil,false,ball)
	end
	return model
end
return Kit
