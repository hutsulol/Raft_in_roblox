-- Оба переключателя читаются при запуске сервера. Старые корпуса остаются в проекте.
local D = {
	enabled = false,
	low = true, -- обычные пушки стоят прямо на настиле, подставка только у пулемётов
	RAFT_AMMO = false,
	paid = {"Bofors","Rockets","Phalanx","Battleship"},
	products = {Bofors=0,Rockets=0,Phalanx=0,Battleship=0},
	supply = {Bofors="Pulemet_lvl_2",Phalanx="Pulemet_lvl_2",Rockets="Mortar",Battleship="Big_Magma_Cannon"},
	deck = 1.48,
	order = {"Cannon","Pulemet_lvl_1","Deffender","Ballista","MagmaCannon","Mortar","IceCannon",
		"Pulemet_lvl_2","Big_Magma_Cannon","FireworkBattery","StormBeacon"},
	parts = {"Barrel","Carriage","Mechanism"},
	names = {Barrel="Ствол",Carriage="Лафет",Mechanism="Механизм",Water="Пресная вода"},
	levels = {
		{Plank=6,Iron_Ingot=1},
		{Plank=10,Iron_Ingot=3,Plastic=4},
		{Dry_Brick=8,Plank=12,Iron_Ingot=5},
	},
	boats = {
		OpenBoat={level=1,day=2,cost={Plank=10,Rope=3,Iron_Ingot=2}},
		RIB={level=2,day=6,cost={Plank=10,Plastic=12,Iron_Ingot=4}},
		Launch={level=2,day=9,cost={Plank=16,Rope=6,Iron_Ingot=5}},
		Cutter={level=3,day=15,cost={Plank=22,Rope=8,Iron_Ingot=7}},
		Patrol={level=3,day=20,cost={Plank=28,Plastic=12,Iron_Ingot=10}},
	},
	guns = {},
}

local function recipe(id,day,level,n,cost,rounds,ammo)
	-- Первый комплект всегда полный, затем дополнительные детали в том же порядке.
	for i=1,n do
		local key=D.parts[(i-1)%3+1]
		cost[key]=(cost[key] or 0)+1
	end
	D.guns[id]={day=day,level=level,cost=cost,rounds=rounds,ammo=ammo}
end
recipe("Cannon",1,1,3,{Plank=12,Iron_Ingot=4},14,{Stone=3,Plank=1})
recipe("Pulemet_lvl_1",1,1,3,{Plank=8,Iron_Ingot=6},17,{Iron_Ingot=1,Plank=1})
recipe("Deffender",6,1,3,{Plank=10,Iron_Ingot=5,Plastic=6},22,{Log=2,Plastic=1})
recipe("Ballista",8,2,5,{Plank=16,Rope=8,Iron_Ingot=3},14,{Plank=3,Rope=2})
recipe("MagmaCannon",10,2,4,{Dry_Brick=10,Iron_Ingot=6},13,{Stone=3,Iron_Ore=1})
recipe("Mortar",12,2,5,{Dry_Brick=14,Iron_Ingot=8},12,{Clay=3,Iron_Ore=1})
recipe("IceCannon",14,2,5,{Plastic=12,Iron_Ingot=8},27,{Water=2,Sand=1})
recipe("Pulemet_lvl_2",18,3,7,{Iron_Ingot=16,Plank=8},8,{Iron_Ingot=2,Plank=1})
recipe("Big_Magma_Cannon",22,3,8,{Dry_Brick=20,Iron_Ingot=18},10,{Stone=4,Iron_Ore=2})
recipe("FireworkBattery",nil,3,7,{},11,{Plastic=2,Rope=1,Iron_Ore=1})
recipe("StormBeacon",nil,3,7,{},11,{Iron_Ingot=1,Plastic=1})

for id,key in D.supply do
	local free=D.guns[key]
	recipe(id,nil,3,7,{},free.rounds,free.ammo)
end

function D.ammoKey(id)
	return D.supply[id] or id
end

-- Ближайшая из четырёх сторон прямоугольника настила в системе координат плота.
function D.side(x,z,b)
	local distance={z-b.z1,b.x2-x,b.z2-z,x-b.x1}
	local best=1
	for i=2,4 do if distance[i]<distance[best] then best=i end end
	return best
end

function D.pedestal(id)
	return not id or id=="Pulemet_lvl_1" or id=="Pulemet_lvl_2"
end

function D.fits(id,boat,slot)
	local b=D.boats[boat]
	return b and D.guns[id] and id~="Battleship" and (slot=="GunMount" or slot=="GunMount2" and boat=="Patrol")
		and (id~="Big_Magma_Cannon" or slot=="GunMount" and (boat=="Patrol" or boat=="Launch" or boat=="Cutter"))
end

function D.marker(cf,id)
	if not D.enabled or D.pedestal(id) then return cf end
	return cf + cf.UpVector*(D.deck-cf.Y)
end

function D.recipe(kind,id)
	local g=D.guns[id]
	if kind=="gun" and g and g.day then return g.cost,60*g.level,g.level,g.day end
	if kind=="boat" and D.boats[id] then
		local b=D.boats[id]
		return b.cost,90*b.level,b.level,b.day
	end
	if kind=="ammo" and g and not D.supply[id] then
		local cost={}
		for k,n in g.ammo do cost[k]=n*5 end
		return cost,25,1,1
	end
end

function D.repair(id,part)
	local g=D.guns[id]
	if not g.day then return g.cost end
	local cost={[part]=1}
	for k,n in g.cost do
		if not table.find(D.parts,k) then cost[k]=math.ceil(n/3) end
	end
	return cost
end

return D
