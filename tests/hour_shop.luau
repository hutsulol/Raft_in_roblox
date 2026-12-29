local Mock = require("./save_mock")
local fs = require("@lune/fs")
local rb = require("@lune/roblox")
local Rules = require("../src/ServerScriptService/HourShopRules")
local Sessions = require("../src/ServerScriptService/PirateSessions")
local D = Mock.run({Color3=rb.Color3},fs.readFile("src/ReplicatedStorage/SurvivorDefs.lua"))
local all = Rules.pool(D.CATALOG,function() return true end)
local reverse = {}
local ids = {}
for id in D.CATALOG do table.insert(ids,id) end
table.sort(ids)
for i=#ids,1,-1 do reverse[ids[i]] = D.CATALOG[ids[i]] end
local other = Rules.pool(reverse,function() return true end)
local sparse = Rules.pool(D.CATALOG,function(id) return id == "pirate" or id == "fisherman" end)
local stars, sparseCount, natural, count, dry, maxDry = {0,0,0,0,0},0,0,0,0,0
local decor, goods = {"a","b","c"},{"x","y","z"}
for h=400000,499999 do
	local a = Rules.offers(h,decor,goods,all)
	local b = Rules.offers(h,decor,goods,other)
	assert(#a==3 and table.concat(a)==table.concat(b))
	assert(a[1]~=a[3] and a[2]~=a[3])
	local def = D.CATALOG[a[3]]
	local success, raw = Rules.resident(h)
	assert(success == (def~=nil))
	if raw then natural += 1 end
	if def then
		local item = Rules.offers(h,decor,goods,sparse)[3]
		assert(item=="pirate" or item=="fisherman")
		if item=="pirate" then sparseCount+=1 end
		stars[def.stars]+=1
		assert(raw or dry==3 or h<400003)
		count+=1
		dry=0
	else
		dry+=1
		maxDry=math.max(maxDry,dry)
		assert(dry<=3)
	end
end
print("100000 ч",natural,count,"★",table.concat(stars,","),"при 2–3★ Билли",sparseCount,"пропусков",maxDry)
assert(math.abs(natural-35000)<650 and math.abs(count-100000*.35/(1-.65^4))<650)
for i, w in {46,29,16,7,2} do assert(math.abs(stars[i]/count-w/100)<.009) end
for i, day in {1,1,5,10,15} do
	local id = ({"mila","fisherman","pirate","volt","rose"})[i]
	assert(D.callReason(id,1,day-1,false,0))
	assert(not D.callReason(id,1,day,false,7))
	assert(D.callReason(id,nil,day,false,0))
	assert(D.callReason(id,1,day,true,1))
	assert(D.callReason(id,1,day,false,8))
end
assert(math.abs(D.bonusAmount(D.forLevel(D.CATALOG.pirate,5),"farmIncome")-.42)<1e-6)
assert(D.bonusAmount(D.CATALOG.pirate,"farmIncome")==.3)

-- В реальной витрине пустой рюкзак не открывает оружие или боезапас.
do
	local env = Mock.environment()
	local models = {}
	for id, name in {fisherman="SurvivorFisherman",pirate="SurvivorPirate"} do
		local m = rb.deserializeModel((fs.readFile("src/ReplicatedStorage/"..name..".rbxmx"):gsub("^.-<roblox","<roblox",1)))[1]
		m.Archivable = true
		models[id] = m
	end
	env._G.SurvivorTemplate=function(id) return models[id] end
	local function find(name)
		if name=="RaftDecor_rug" then return nil end
		return {Archivable=true,IsDescendantOf=function() return true end,IsA=function() return true end}
	end
	local modules = {AssetFind={find=find,findPrefix=find},ItemNamesRu={lookup=function(id) return id end},
		SurvivorDefs=D,WeaponUpgradeConfig=require("../src/ReplicatedStorage/WeaponUpgradeConfig")}
	env.require=function(k) return modules[k] or k end
	env.script.Parent.HourShopRules = Rules
	modules.RewardRollPool=Mock.run(env,fs.readFile("src/ReplicatedStorage/RewardRollPool.lua"))
	local stock = Mock.run(env,fs.readFile("src/ServerScriptService/HourShopStock.lua"))
	local empty, armed = Mock.player(1), Mock.player(2)
	env._G.NeedsReserveAmmo=function(p) return p==armed end
	local seen = {}
	for h=1,500 do
		local a = stock.roll(empty,{found={}},h)
		local b = stock.roll(armed,{found={Cannon=true,MagmaCannon=true}},h)
		assert(a[1]==b[1] and a[3]==b[3] and a[1]~="RaftDecor_rug")
		assert(a[2]=="Log" or a[2]=="Stone_Axe" or a[2]=="Paddle")
		assert(b[2]~="MagmaCannon" and b[2]~=b[3])
		if Rules.resident(h) then assert(models[a[3]]) end
		seen[b[2]]=true
	end
	assert(seen.Cannon and seen.Ammo_case)
end

local key = "player_1"
local function server(db, name, saved)
	local e = Mock.environment(db)
	local obj, h, serial = {}, 500000, 0
	e.game.HttpService.GenerateGUID=function() serial+=1 return name..serial end
	e.script.Parent.PirateSessions = Sessions
	e.script.Parent.HourShopRules = Rules
	e.script.Parent.HourShopStock = {
		roll=function() return {"rug","Log","pirate"} end,
		describe=function(_,profile,id)
			local price = ({rug=80,Log=25,pirate=1000})[id]
			return {id=id,price=price,kind=({rug="decor",Log="material",pirate="resident"})[id]}
		end,
		room=function() return true end,
		give=function(p) p.given=(p.given or 0)+1 return true end,
	}
	e.require=function(k)
		if k=="WeaponUpgradeConfig" then return {KEY_PREFIX="player_",BALANCE_ATTR="Pirate",DAYS_RECORD_ATTR="DaysRecord",Weapons={}} end
		if k=="RewardRollPool" then return {byName=function() return nil end} end
		assert(type(k)=="table")
		return k
	end
	e.workspace={GetServerTimeNow=function() return h*3600 end,GetAttribute=function() end}
	e.Instance={new=function() return obj end}
	e._G.HourShopRun=function(p) return p.run,"run" end
	e._G.RefreshResidents=function() end
	e.game.ReplicatedStorage.SurvivorUnlocked={FireClient=function(_,p) p.pops=(p.pops or 0)+1 end}
	Mock.run(e,Mock.section("PirateCurrency"))
	Mock.run(e,Mock.section("PirateProgression"))
	Mock.run(e,Mock.section("HourShop"))
	local p = Mock.player(1)
	p.attrs.RaftSaveApplied, p.attrs.DecorPacksLoaded = true,true
	p.run={found={},delivered=saved or {}}
	p.FindFirstChildOfClass=function() end
	e.game.Players:add(p)
	local function buy(i,id,price,when)
		e.task.step(1)
		return obj.OnServerInvoke(p,"buy",when or h,i,id,price)
	end
	return {p=p,e=e,buy=buy,advance=function() h+=1 end,rf=obj}
end

local db = Mock.store()
db.values[key]={pirate=6100,upgrades={Cannon=2},dailyItems={hero_rose=true},captains={rose=true},rebirth={balance=15}}
local a,b = server(db,"A"),server(db,"B")
assert(not next(a.e._G.HourShopProfile(a.p).residents))
assert(not a.buy(3,"pirate",-1).ok and not a.buy(2,"pirate",1000).ok)
assert(not a.buy(4,"Log",25).ok and not a.buy(2,"Log",25,499999).ok)
assert(not db.writes[key])
db.writeHook=function()
	db.writeHook=nil
	assert(not a.rf.OnServerInvoke(a.p,"buy",500000,3,"pirate",1000).ok)
	assert(not a.e._G.SpendPirate(a.p,5200))
	assert(b.buy(3,"pirate",1000).ok)
end
assert(not a.buy(3,"pirate",1000).ok)
assert(db.values[key].pirate==5100 and db.values[key].residents.pirate==1)
assert(b.p.pops==1 and not a.p.pops)
assert(not server(db,"C").buy(3,"pirate",1000).ok)
db.writeHook=function() error("Сбой записи") end
local before = a.p.attrs.Pirate
local failed
a.e.task.spawn(function() failed=a.buy(1,"rug",80) end)
a.e.task.step(5)
assert(failed and not failed.ok and before==a.p.attrs.Pirate and not a.p.attrs.Recipe_rug)
db.writeHook=nil
a.e._G.AddPirate(a.p,25)
assert(a.buy(2,"Log",25).ok and a.p.given==1)
assert(not b.buy(2,"Log",25).ok and not b.p.given)
assert(db.values[key].pirate==5100)
a.e._G.HourShopSaved(a.p,a.p.run.delivered)
assert(a.buy(1,"rug",80).ok and a.p.attrs.Recipe_rug)
assert(#db.values[key].hourShop.pending==0)
a.advance()
db.writeHook=function()
	db.writeHook=nil
	db:SetAsync(key,db.values[key])
	a.advance()
end
assert(a.buy(3,"pirate",1000).why==Rules.expired and db.values[key].pirate==5020)
for i=2,5 do
	assert(a.buy(3,"pirate",1000).ok and db.values[key].residents.pirate==i)
	a.advance()
end
assert(not a.buy(3,"pirate",1000).ok and not a.buy(1,"rug",80).ok)
a.e.game.Players:remove(a.p)
b.e.game.Players:remove(b.p)
local data = db.values[key]
assert(data.pirate==1020 and data.rebirth.balance==15 and data.captains.rose and not data.captains.pirate)
assert(data.upgrades.Cannon==2 and data.dailyItems.hero_rose and data.decorPieces.rug)
local c = server(db,"D")
assert(c.e._G.HourShopProfile(c.p).residents.pirate==5 and c.p.attrs.HasResidents)
-- Ответ потерян уже после записи. Повтор с тем же чеком не списывает ещё раз.
do
	local store = Mock.store()
	local s = server(store,"E")
	assert(not s.buy(2,"Log",25).ok and not s.p.given)
	s.e._G.AddPirate(s.p,100)
	local update = store.UpdateAsync
	function store:UpdateAsync(k,change)
		local value = update(self,k,change)
		self.UpdateAsync = update
		error("Потерян ответ")
	end
	local result
	s.e.task.spawn(function() result=s.buy(2,"Log",25) end)
	s.e.task.step(4)
	assert(result.ok and s.p.given==1 and store.values[key].pirate==75)
	assert(#store.values[key].hourShop.pending==1)
	s.e.game.Players:remove(s.p)
	local joined = server(store,"F",s.p.run.delivered)
	joined.e.task.step(5)
	assert(not joined.p.given and not joined.buy(2,"Log",25).ok)
end

-- Сервер успел провести платёж, игрок вышел до выдачи. Чек подхватит продолжение.
do
	local store = Mock.store()
	store.values[key]={pirate=30}
	local first = server(store,"G")
	store.writeHook=function() first.p.Parent=nil end
	first.buy(2,"Log",25)
	assert(not first.p.given and store.values[key].pirate==5)
	store.writeHook=nil
	first.e.game.Players:remove(first.p)
	local nextServer = server(store,"H")
	nextServer.e.task.step(10)
	assert(nextServer.p.given==1 and store.values[key].pirate==5)
end
-- Вызов не должен стать бесплатным капитаном при миграции старого состава.
do
	local e = Mock.environment()
	e.D, e.HttpService, e.Players, e.LOG = D, e.game.HttpService, e.game.Players, ""
	e.crews, e.rf, e.workspace = {}, {}, {GetAttribute=function() end}
	e.changed = {FireClient=function() end}
	e.unlocked = e.changed
	e.script.Parent.WorkerTeam = {start=function() end,refresh=function() end,assigned=function() end,state=function() return {} end}
	e.script.Parent.WorkerRules = {version=1,clean=function() return {} end}
	e.require=function(k) return k end
	local day, saved = 4, {}
	e._G.GetDayCount=function() return day end
	e._G.SurvivorTemplate=function() return true end
	e._G.HourShopProfile=function() return {residents={pirate=3}} end
	e._G.SaveCaptain=function(_,id) saved[id]=true end
	Mock.run(e,Mock.section("SurvivorService","local function saveCrew","--[[ ⚠️ ДОМ МОГ"))
	local p,q = Mock.player(1),Mock.player(2)
	for _, person in {p,q} do
		person.attrs.RaftSaveApplied=true
		e._G.SurvivorCrewRestore(person,{})
		assert(not e.rf.OnServerInvoke(person,"call","pirate").ok)
	end
	day=5
	e.task.step(1)
	for _, person in {p,q} do
		local r = e.rf.OnServerInvoke(person,"call","pirate")
		assert(r.ok and #r.state.survivors==1 and r.state.survivors[1].level==3)
		local crew = e._G.SurvivorCrewExport(person)
		assert(crew.list[1].called and crew.list[1].salary==D.CATALOG.pirate.salary)
		e._G.SurvivorCrewRestore(person,crew)
		e._G.SyncAccountCaptains(person,{rose=true})
		assert(not saved.pirate and e._G.SurvivorOwned(person,"rose"))
		e.task.step(1)
		assert(not e.rf.OnServerInvoke(person,"call","pirate").ok)
		assert(e.rf.OnServerInvoke(person,"fire",crew.list[1].uid).ok)
		assert(not e._G.SurvivorOwned(person,"pirate"))
		e._G.SurvivorCrewRestore(person,{})
		e.task.step(1)
		assert(e.rf.OnServerInvoke(person,"call","pirate").ok)
	end
end
print("OK лавка, конфликт, выход, повтор, баланс и коллекция")
