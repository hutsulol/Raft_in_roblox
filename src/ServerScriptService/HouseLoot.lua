local Loot = {}

-- Вал до зарплат из docs/balance-gap.md. Для 3–4 игроков добавляем разницу
-- между соло и дуэтом за каждого следующего сборщика на общем плоту.
local solo = {0,51,51,68,68,98,68,76,76,120,165,239,209,209,276,284,284,314,284,284,284,351,351,381,368,368,368,368,501,531}
local duo = {33,78,78,95,95,125,103,103,103,147,192,266,236,236,303,311,311,341,311,311,311,378,378,408,395,395,395,395,528,558}
local pirate = {
	BastionIsle_SCENE=true, SmugglerIsle_SCENE=true, PirateIsland_SCENE=true, TerraceIsle_SCENE=true,
	ShipIsle_SCENE=true, SmallIsle_SCENE=true, OutpostIsle_SCENE=true, Farmers_Game_Water=true, Island_2=true,
	FangsIsle_SCENE=true, NeckIsle_SCENE=true, JawsIsle_SCENE=true, MangoBowlIsle_SCENE=true, EbbIsle_SCENE=true,
}

Loot.notes = {
	FangsIsle_SCENE="От стены остались два клыка. Под их свист мы подвели шлюпку прямо под нос караулу.",
	NeckIsle_SCENE="Течения сомкнули косу. Сегодня впервые сменили дозор пешком.",
	JawsIsle_SCENE="При отливе из воды показались белые зубы. На карте я так и написал — «Акулья пасть».",
	MangoBowlIsle_SCENE="На пляже манго ещё зелёные. Ищи спелые там, где скалы удерживают дождь.",
	EbbIsle_SCENE="Уходи до прилива. Конец косы уходит под воду первым.",
	StartIsle_SCENE="У станции опять разлив. Не ходи за водой к трубам.",
	BastionIsle_SCENE="На закате смена караула. Пока все смотрят на берег, груз остаётся под краном.",
	SmugglerIsle_SCENE="Последнюю партию спрятали за бочками. Дозорный с берега видит только ворота склада.",
}

Loot.pirate = pirate
local pools = {
	Night    = {material="Plastic", food="Coconut", ammo=.08},
	Wardrobe = {material="Rope", food="Banana", ammo=.12},
	Dresser  = {material="Nail", food="Coconut", ammo=.18},
	Box      = {material="Plastic", food="Pineapple_Bush_Seed", ammo=.14},
	Kitchen  = {material="Plank", food="Banana", ammo=0},
	Arms     = {material="Iron_Ingot", food="Coconut", ammo=.72},
	Shelf    = {material="Rope", food="Pineapple_Bush_Seed", ammo=.06},
	Locker   = {material="Iron_Ore", food="Coconut", ammo=.28},
	Cache    = {material="Plastic", food="Banana", ammo=.1},
}
Loot.values = {Plastic=3, Plank=3, Rope=6, Nail=1, Iron_Ore=3, Iron_Ingot=9}

function Loot.budget(name, day, players)
	local i = math.clamp(math.floor(day),1,30)
	local gross = solo[i] + (duo[i]-solo[i])*math.clamp(players-1,0,3)
	return math.max(3, gross*(pirate[name] and .075 or .06)), gross
end

-- Один бросок на слот. Полный рюкзак не позволяет перебрасывать награду.
function Loot.roll(kind, name, day, players, count, random)
	local pool = pools[kind]
	local draw = random()
	if draw < .2 then return "Empty", 0 end
	local budget = Loot.budget(name,day,players)/count
	local coins = math.min(4,math.ceil(budget/2))
	if draw < .28 then return "Pirate", coins end
	if draw < .284 and kind == "Arms" and pirate[name] and day >= 6 then return "Revolver", 1 end
	if draw < .30 then return "Stone_Axe", 1 end
	if draw < (kind == "Kitchen" and .42 or .33) then return "WaterBottle", 1 end

	local material = pool.material
	if day < 4 and material == "Iron_Ingot" then material = "Iron_Ore" end
	if budget > 7 and Loot.values[material] < 6 then material = "Rope" end
	if budget > 18 then material = "Iron_Ingot" end
	local units = (budget-.08*coins)/Loot.values[material]
	local chance = math.min(kind == "Kitchen" and .4 or .52, units)
	if draw >= 1-chance then
		local amount = math.floor(units/chance+random())
		return material, amount
	end
	if random() < pool.ammo then return "Ammo", math.min(3, math.floor(9/count)) end
	return pool.food, 1
end

-- Патроны попадают только в существующий резерв. Если он полон или ствола
-- нет, остаётся расходник. Выбор зависит от открывающего, а не от хозяина.
function Loot.resolve(id, amount, reserve, hasRevolver)
	if id == "Revolver" and hasRevolver then id, amount = "Ammo", 1 end
	if id == "Ammo" then
		if reserve <= 0 or amount == 0 then return "Nail", 1 end
		return id, math.min(reserve,amount)
	end
	return id, amount
end

function Loot.claim(state, give)
	if state.busy or state.searched then return false end
	state.busy = true
	local ok, granted = pcall(give)
	state.busy = false
	if not ok then error(granted) end
	state.searched = granted == true
	return state.searched
end

function Loot.read(saved)
	local found = {}
	if type(saved)=="string" then
		for id in saved:gmatch("%d+") do found[tonumber(id)] = true end
	end
	return found
end

function Loot.mark(saved, id)
	return if saved then saved..","..id else tostring(id)
end

return Loot
