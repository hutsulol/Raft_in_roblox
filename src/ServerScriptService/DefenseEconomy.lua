-- Номер экземпляра уникален в пределах общего слота. Модели и OwnedBoats.guns —
-- проекции. После миграции по названию больше никогда не выдаём вторую пушку.
local D = if script then require(game:GetService("ReplicatedStorage").DefenseDefs) else require("../ReplicatedStorage/DefenseDefs")
local C=if script then require(script.Parent.StarCrew) else require("./StarCrew")
local E = {crew=C}
local function dict(v)
	return type(v)=="table" and v or {}
end
local function number(v,limit)
	return type(v)=="number" and v>=0 and v<=limit and math.floor(v) or 0
end

local function create(s,id,level)
	s.serial+=1
	local uid="g"..s.serial
	s.items[uid]={id=id,level=level or 0,ammo=0}
	return uid
end

function E.give(s,id,level)
	if D.guns[id] and not D.products[id] then return create(s,id,level) end
end

function E.claim(s,id,verified)
	if not D.enabled or (D.products[id] or 0)<=0 or not verified[id] then return end
	for _,g in s.items do if g.id==id then return end end
	return create(s,id)
end

function E.boat(place)
	if type(place)=="string" then return place:match("^(%w+)/(GunMount2?)$") end
end

function E.at(s,place)
	if not place then return end
	for uid,g in s.items do if g.place==place then return uid,g end end
end

function E.sink(s,boat)
	for _,g in s.items do
		if E.boat(g.place)==boat then g.broken,g.ammo=true,0 end
	end
end

function E.assign(s,place,uid)
	for k,v in s.crew do if v==uid then s.crew[k]=nil end end
	s.crew[place]=uid
end

function E.read(raw,boats,raft,verified)
	raw=dict(raw)
	local s={version=1,orders={},items={},crew={},stock={},queue={},blueprints={},parts={},serial=number(raw.serial,1e9),
		level=number(raw.level,3),x=0,z=0}
	C.read(s,raw)
	s.x,s.z=tonumber(raw.x) or 0,tonumber(raw.z) or 0
	for _,id in D.parts do s.parts[id]=number(dict(raw.parts)[id],1e6) end
	for id,d in D.guns do
		s.stock[id]=number(dict(raw.stock)[id],1e6)
		s.blueprints[id]=d.day==1 or dict(raw.blueprints)[id]==true
	end
	s.lastRoll=number(raw.lastRoll,1e8)
	local used,paid={},{}
	for id,order in dict(raw.orders) do
		if boats[id] and number(order,4)>0 then s.orders[id]=order end
	end
	for uid,item in dict(raw.items) do
		local n=type(uid)=="string" and tonumber(uid:match("^g([1-9]%d*)$"))
		local g=dict(item)
		if not n or n>1e9 or not D.guns[g.id] then continue end
		if D.products[g.id] then
			if not D.enabled or D.products[g.id]<=0 or not verified or not verified[g.id] or paid[g.id] then continue end
			paid[g.id]=true
		end
		s.serial=math.max(n,s.serial)
		local boat,slot=E.boat(g.place)
		local place
		if boat and boats[boat] and D.fits(g.id,boat,slot) and not used[g.place] then
			place=g.place
			used[place]=true
		end
		s.items[uid]={id=g.id,place=place,level=number(g.level,9),broken=g.broken==true,
			ammo=number(g.ammo,D.guns[g.id].rounds*(g.extra and 3 or 2)),extra=g.extra==true or nil,recover=g.recover==true}
	end
	for boat,b in boats do
		if not raw.version then
			for slot,id in b.guns do
				if not D.products[id] and D.fits(id,boat,slot) then s.items[E.give(s,id)].place=boat.."/"..slot end
			end
		end
		if b.hp<=0 then E.sink(s,boat) end
	end
	for _,r in raft do
		local uid=r.uid
		if not raw.version then uid=E.give(s,r.id,r.level) end
		local g=s.items[uid]
		if g and not g.place and not g.broken and g.id==r.id then
			g.place="raft/"..uid
			r.uid=uid
		else r.uid=nil end
	end
	for place,uid in dict(raw.crew) do
		if type(place)~="string" or type(uid)~="string" or #uid>100 then continue end
		local id,role=place:match("^(%w+)/(%w+)$")
		if uid:match("^soldier:") and (not s.soldiers[uid] or place=="master") then continue end
		if place=="master" and s.level>0 or id=="raft" and s.items[role] and s.items[role].place==place
			or boats[id] and (role=="driver" or role=="gunner") then E.assign(s,place,uid) end
	end
	local pending={}
	for _,q in ipairs(dict(raw.queue)) do
		if #s.queue>=3 then break end
		q=dict(q)
		local _,duration,level=D.recipe(q.kind,q.id)
		if not duration or level>s.level or q.kind=="boat" and (boats[q.id] or pending[q.id]) then continue end
		if q.kind=="boat" then pending[q.id]=true end
		table.insert(s.queue,{kind=q.kind,id=q.id,left=math.clamp(tonumber(q.left) or duration,0,duration)})
	end
	return s
end

-- До изменения обеих ячеек проверяется в том числе исходная лодка.
function E.move(s,uid,to,canTouch)
	local g=s.items[uid]
	if not g or g.broken or g.place==to then return false end
	if g.place and not canTouch(g.place) then return false end
	local boat,slot=E.boat(to)
	if to and not (boat and D.fits(g.id,boat,slot) or to=="raft/"..uid) then return false end
	if to and not canTouch(to) then return false end
	local _,prev=E.at(s,to)
	if prev and prev.broken then return false end
	if prev then prev.place=nil end
	if g.place then s.crew[g.place]=nil end
	g.place=to
	return true
end

function E.load(s,g)
	local n=D.guns[g.id].rounds
	local key=D.ammoKey(g.id)
	while not g.broken and g.ammo<=n and s.stock[key]>0 do
		g.ammo+=n
		s.stock[key]-=1
	end
end

-- После каждого ящика сравниваем остатки заново. При равенстве порядок стабилен.
-- Один дополнительный ящик на корпус. При смене вахты целый лишний ящик возвращается на склад.
function E.capacity(s,active)
	local extra={}
	for place in s.crew do
		local boat=place:match("^(%w+)/driver$")
		local d=boat and active(place)
		if d and d.bonus=="crate" then
			for _,slot in {"GunMount","GunMount2"} do
				local uid,g=E.at(s,boat.."/"..slot)
				if uid and not g.broken then extra[uid]=d.value break end
			end
		end
	end
	for uid,g in s.items do
		local n=D.guns[g.id].rounds
		if not extra[uid] and g.ammo>2*n then
			g.ammo-=n
			s.stock[D.ammoKey(g.id)]+=1
		end
		g.extra=extra[uid] and true or nil
	end
end

function E.distribute(s,eligible)
	local recipients={}
	for uid,g in s.items do
		local key=D.ammoKey(g.id)
		if not g.broken and eligible(g) and s.stock[key]>0 then
			recipients[key]=recipients[key] or {}
			table.insert(recipients[key],uid)
		end
	end
	for key,ids in recipients do
		local n=D.guns[key].rounds
		while s.stock[key]>0 do
			local best,fraction
			for _,uid in ids do
				local g=s.items[uid]
				local max=n*(g.extra and 3 or 2)
				local f=g.ammo/max
				if g.ammo+n<=max and (not best or f<fraction or f==fraction and uid<best) then
					best,fraction=uid,f
				end
			end
			if not best then break end
			s.items[best].ammo+=n
			s.stock[key]-=1
		end
	end
end

function E.fire(g)
	if not g or g.broken or g.ammo<=0 then return false end
	g.ammo-=1
	if g.id=="Ballista" then
		if g.recover then g.ammo+=1 end
		g.recover=not g.recover
	end
	return true
end

function E.order(s,kind,id,day,boats,pay)
	if #s.queue>=3 then return false end
	local cost,seconds,level,open=D.recipe(kind,id)
	if not cost or s.level<level or day<open or kind=="gun" and not s.blueprints[id] then return false end
	if kind=="boat" then
		if boats[id] then return false end
		for _,q in s.queue do if q.kind==kind and q.id==id then return false end end
	end
	if not pay(cost) then return false end
	table.insert(s.queue,{kind=kind,id=id,left=seconds})
	return true
end

function E.step(s,dt,master,giveBoat)
	local q=s.queue[1]
	if not master or not q or s.level==0 then return end
	q.left=math.max(0,q.left-dt*(1+.1*master))
	if q.left>0 then return end
	if q.kind=="boat" then
		if not giveBoat(q.id) then return end
	elseif q.kind=="gun" then E.give(s,q.id)
	else s.stock[q.id]+=5 end
	table.remove(s.queue,1)
	return true
end

-- Если чертёж не выпал, на третий день после открытия его изучат в мастерской.
function E.unlock(s,day)
	for id,d in D.guns do if d.day and day>=d.day+3 then s.blueprints[id]=true end end
end

function E.loot(s,day,plan,rng)
	if plan then
		for _,id in D.order do
			local unlock=D.guns[id].day
			if unlock and day>=unlock and not s.blueprints[id] then
				s.blueprints[id]=true
				return id
			end
		end
	end
	-- Из ящика достаём наименее накопленную деталь. При равенстве выбираем случайно.
	local key=D.parts[rng(1,3)]
	for _,k in D.parts do if s.parts[k]<s.parts[key] then key=k end end
	s.parts[key]+=1
	return key
end
return E
