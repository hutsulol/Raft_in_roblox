-- Состояние хранится в Defense того же снимка, что и назначения. Клиент его не записывает.
local S=if script then require(game:GetService("ReplicatedStorage").StarCrewDefs) else require("../ReplicatedStorage/StarCrewDefs")
local C={defs=S}
local D=if script then require(game:GetService("ReplicatedStorage").DefenseDefs) else require("../ReplicatedStorage/DefenseDefs")
local function dict(v) return type(v)=="table" and v or {} end
local function int(v,limit,fallback)
	return type(v)=="number" and v>=0 and v<=limit and math.floor(v) or fallback
end
function C.read(s,raw)
	s.soldiers,s.tasks,s.nextSoldier={}, {},int(raw.nextSoldier,1e9,0)
	local unique={}
	for uid,r in dict(raw.soldiers) do
		local n=type(uid)=="string" and tonumber(uid:match("^soldier:([1-9]%d*)$"))
		local d=S.byId[dict(r).id]
		if not n or n>1e9 or not d or unique[d.id] then continue end
		if d.stars==5 then unique[d.id]=true end
		s.nextSoldier=math.max(s.nextSoldier,n)
		s.soldiers[uid]={id=d.id,hp=int(r.hp,d.health,d.health)}
	end
	for key,q in S.quests do s.tasks[key]=int(dict(raw.tasks)[key],q.goal,0) end
end
local function add(s,id)
	local d=S.byId[id]
	if not d then return end
	if d.stars==5 then
		for _,v in s.soldiers do if v.id==id then return end end
	end
	s.nextSoldier+=1
	local uid="soldier:"..s.nextSoldier
	s.soldiers[uid]={id=id,hp=d.health}
	return uid
end
function C.hire(s,id,day,pay)
	local price=S.price(id,day)
	if price and pay(price) then return add(s,id) end
end
function C.reward(s,source,rng)
	local q=S.quests[source]
	if q then
		if s.tasks[source]>=q.goal then return end
		s.tasks[source]+=1
		if s.tasks[source]==q.goal then return add(s,q.id) end
	end
	local stars
	if source=="water" then stars=1
	elseif source=="camp" or source=="big" then
		stars=source=="big" and rng()<S.rare and 4 or rng(2,3)
	elseif (q or source=="quest") and rng()<S.rare then stars=4
	else return end
	local pool={}
	for _,id in S.order do if S.byId[id].stars==stars then table.insert(pool,id) end end
	return add(s,pool[rng(#pool)])
end
function C.roster(s,list)
	for uid,r in s.soldiers do
		local d=S.byId[r.id]
		list[uid]={soldier=r.id,name=d.name,level=d.stars,portrait=d.portrait,model=d.model,
			short=d.short,hp=r.hp,down=r.hp==0}
	end
end
function C.active(s,place)
	local r=s.soldiers[s.crew[place]]
	return r and r.hp>0 and S.byId[r.id] or nil
end
function C.hit(s,place,amount)
	local r=s.soldiers[s.crew[place]]
	if r and r.hp>0 and amount>0 then
		r.hp=math.max(0,r.hp-math.ceil(amount))
		return r.hp==0
	end
end
function C.revive(s,uid,fraction)
	local r=s.soldiers[uid]
	if not r or r.hp~=0 then return false end
	r.hp=math.ceil(S.byId[r.id].health*fraction)
	return true
end
function C.best(free,roster,place,gun)
	local best,score
	if gun then
		gun=table.clone(gun)
		gun.rounds=D.guns[gun.model].rounds
	end
	local helm=place:match("/driver$")~=nil
	for uid in free do
		local who=roster[uid]
		local d=S.byId[who.soldier]
		if who.down or d and place=="master" then continue end
		local value=d and S.score(d,helm,gun,not place:match("^raft/")) or -1
		if not best or value>score or value==score and uid>best then best,score=uid,value end
	end
	return best
end
return C
