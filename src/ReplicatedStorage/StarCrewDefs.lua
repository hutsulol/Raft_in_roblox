-- Имена файлов совпадают с таблицей CREW_STARS. Числа источников — настройка до публикации.
local S={
	order={},byId={},
	-- Точность, множитель цикла, здоровье. Сравнение в tests/star_balance.
	ranks={{.60,1,100},{.61,.99,125},{.62,.98,155},{.63,.965,190},{.64,.95,230}},
	heavy={Big_Magma_Cannon=true,Battleship=true},
	hire={120,220,350},cityAfter=8,rare=.03,waterChance=.10,auraRadius=42,
	quests={order_boat={id="s5_1",goal=4},order_search={id="s5_2",goal=4}},
}
local function row(id,name,stars,bonus,value,short)
	local d={id=id,name=name,stars=stars,portrait=id,model="Crew_"..id:upper(),
		bonus=bonus,value=value,short=short}
	local rank=S.ranks[stars]
	d.accuracy,d.reload,d.health=rank[1],rank[2],rank[3]
	if bonus=="health" then d.health=math.round(d.health*(1+value)) end
	S.byId[id]=d
	table.insert(S.order,id)
end
row("s1_1","Лёха",1,"accel",.05,"Разгон +5%")
row("s1_2","Бакс",1,"repair",.10,"Ремонт +10%")
row("s1_3","Кеп",1,"sight",.10,"Обзор +10%")
row("s1_4","Рыжий",1,"reload",.05,"Зарядка +5%")
row("s1_5","Сонар",1,"fog",true,"Видит в тумане")
row("s1_6","Марко",1,"health",.15,"Здоровье +15%")
row("s2_1","Гром",2,"boats",.08,"По катерам +8%")
row("s2_2","Песок",2,"range",.06,"Дальность +6%")
row("s2_3","Берет",2,"heat",true,"Позже перегрев")
row("s3_1","Скорпион",3,"dodge",.10,"Уход от 10% атак")
row("s3_2","Медведь",3,"crate",1,"+1 ящик на борт")
row("s3_3","Фокс",3,"first",true,"1-й выстрел точен")
row("s4_1","Тень",4,"night",.10,"Ночью +10% дальн.")
row("s4_2","Барс",4,"heavyReload",.15,"Тяж. зарядка +15%")
row("s5_1","Адмирал",5,"aura",.08,"Катера +8% темп")
row("s5_2","Полковник",5,"heavyDamage",.15,"Тяж. урон +15%")

function S.price(id,day)
	local d=S.byId[id]
	if d and (d.stars==1 or day>S.cityAfter) then return S.hire[d.stars] end
end

function S.gun(base,d,night,aura)
	if not d and not aura then return base end
	local g=table.clone(base)
	local heavy=S.heavy[g.model]
	local k=d and d.bonus
	local rate=(k=="reload" or heavy and k=="heavyReload") and d.value or 0
	g.reload=base.reload*(d and d.reload or 1)/(1+rate)/(1+(aura or 0))
	if heavy and k=="heavyDamage" then g.crewDamage=1+d.value end
	if k=="range" or night and k=="night" then g.range*=1+d.value end
	if k=="heat" and base.heat then g.longBurst=true end
	return g
end

-- Решение принимается один раз на действительно выпущенный снаряд, после оплаты.
function S.aim(d,boat,first)
	if d and d.bonus=="first" and first then return 1 end
	local chance=d and d.accuracy or S.ranks[1][1]
	return chance*(d and d.bonus=="boats" and boat and 1+d.value or 1)
end

function S.pilot(d)
	local k=d.bonus
	return k=="accel" or k=="repair" or k=="sight" or k=="fog" or k=="dodge" or k=="crate"
end

function S.sight(weapons,pilot,shooter,fog)
	local sight=0
	for _,t in weapons do
		local range=t.gun.range
		if shooter and (shooter.bonus=="range" or shooter.bonus=="night") then range*=1+shooter.value end
		sight=math.max(sight,range)
	end
	if pilot.bonus~="fog" then sight=math.min(sight,fog) end
	return pilot.bonus=="sight" and sight*(1+pilot.value) or sight
end

function S.score(d,helm,gun,onBoat)
	local k=d.bonus
	if helm then return S.pilot(d) and d.stars or k=="aura" and 1 or 0 end
	local stat=S.gun(gun,d,true,onBoat and k=="aura" and d.value or nil)
	-- Сравнение на полном ящике по одной цели. Третья очередь Берета горячая.
	local cycle=stat.reload-(stat.longBurst and stat.heat/3 or 0)
	local chance=S.aim(d,true,false)
	if k=="first" and gun.rounds then chance+=(1-chance)/(gun.rounds*gun.count) end
	return chance*(stat.crewDamage or 1)*stat.range/cycle
end
return S
