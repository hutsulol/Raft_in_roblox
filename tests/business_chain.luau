local Chain = require("../src/ServerScriptService/BusinessChain")
local Rules = require("../src/ServerScriptService/WorkerRules")
local levels = require("../src/ReplicatedStorage/BuildingLevels")
local clock = require("../src/ReplicatedStorage/OceanClock")
local serde = require("@lune/serde")
local function reload(s)
	return Chain.restore(serde.decode("json",serde.encode("json",s)))
end
assert(not Chain.restore(nil) and not Chain.restore({}) and not Chain.restore({key="a",id="bad"}))
for d,limit in {[6]=3,[12]=3,[13]=4,[20]=4,[21]=6,[30]=6} do assert(Chain.limit(d)==limit) end
local site = {cleared=true,near=true,captain=true,island="JawsIsle_SCENE"}
local function price(id,a,d,n,c) return Chain.price(levels,site,id,a,d,n,c) end
assert(price("smoked","buy",8,0,450)==450 and not price("smoked","buy",7,0,1000))
assert(not price("smoked","buy",8,3,1000) and not price("smoked","buy",8,2,449))
assert(not price("salt","buy",20,0,800) and not price("none","buy",20,0,5000))
for _,k in {"cleared","near","captain"} do
	site[k]=false
	assert(not price("plank","buy",20,0,300))
	site[k]=true
end
site.state=Chain.restore({key="test",id="plank"})
assert(not price("plank","buy",8,0,300))
for lv=0,3 do
	site.state.level=lv
	assert(price("plank","upgrade",8,3,1600)==levels.Costs[lv])
	assert(not price("smoked","upgrade",8,3,1600) and not price("plank","upgrade",8,3,399))
end
local w = {uid="a",trade="loader"}
local guest = {uid="b",trade="mechanic"}
local resident = {uid="c",def="rose",salary=40}
local teams = {{owner=11,list={w},residents={resident}},{owner=22,list={guest}}}
local sites = {Work={post="Мастер",cap=1},Intake={post="Приёмщик",cap=1},Dispatch={post="Отгрузка",cap=1},farm={}}
local function assign(i,uid,id)
	local t = teams[i]
	local ok = Rules.assign(uid=="c" and t.residents or t.list,t.owner,sites,uid,id)
	Rules.reconcile(sites,teams,true)
	return ok
end
Rules.reconcile(sites,teams,true)
assert(assign(1,"a","Work") and not assign(2,"b","Work") and not assign(1,"b","Intake"))
assert(assign(2,"b","Intake") and not assign(1,"c","Intake") and not assign(1,"c","farm"))
assert(assign(1,"c","Dispatch") and #sites.Dispatch.jobs==1)
assert(assign(1,"a",nil) and assign(2,"b","Work") and #sites.Intake.jobs==0)
assert(teams[1].free==1 and teams[2].free==0)
local jobs = {Work={},Intake={},Dispatch={}}
for _,id in Chain.order do
	local s = Chain.restore({key="test",owner=11,id=id,nextSale=1})
	assert(Chain.rate(s,{Intake={}},levels)==0 and Chain.rate(s,{Work={}},levels)==8)
	assert(Chain.rate(s,{Work={},Dispatch={}},levels)==9 and Chain.rate(s,jobs,levels)==10)
	local far = reload(s)
	local sold,booked,received = 0,0,0
	local function book(value)
		booked+=value
		return true
	end
	for day=1,10 do
		local prev = nil
		for i=1,(clock.duration-Chain.loading)*5 do
			local phase = Chain.phase(s,jobs,false)
			assert(phase.role and jobs[phase.role] and phase.object)
			if phase.object=="raw" and prev~="raw" then received+=1 end
			if i%13==0 or prev~=phase.object then s=reload(s) end
			prev=phase.object
			Chain.advance(s,jobs,levels,.2,clock.duration)
			assert(s.made==sold+#s.stock and sold==s.sold)
			assert(s.received==s.sold+#s.stock+(s.progress>0 and 1 or 0))
		end
		Chain.advance(far,jobs,levels,clock.duration-Chain.loading,clock.duration)
		assert(Chain.phase(s,jobs,true).object=="shipment")
		assert(Chain.sell(s,day,10000,function() return false end)==0)
		local n = Chain.sell(s,day,10000,book)
		sold+=n
		s=reload(s)
		assert(Chain.sell(s,day,10000,book)==0 and n==10 and far.made==s.made)
		assert(Chain.sell(far,day,10000,function() return true end)==n)
		assert(s.remainder==far.remainder and s.nextSale==day+1 and s.made==received)
	end
	assert(sold==100 and booked*1000+s.remainder==Chain.defs[id].day*850*10)
	assert(Chain.help(s,11,true) and not Chain.help(s,11,true))
	Chain.advance(s,jobs,levels,460,500)
	assert(#s.stock==11)
	local n,pay = Chain.sell(s,11,45,book)
	assert(pay<=45 and #s.stock==11-n)
	Chain.advance(s,jobs,levels,2000,500)
	assert(#s.stock==Chain.capacity)
	s=reload(s)
	local p=s.progress
	Chain.advance(s,{},levels,500,500)
	assert(s.progress==p)
	print(id,received,sold,booked-pay)
end
print("OK 10 суток, смена состава, слоты, сохранение, стоимость, оплата, остаток")
