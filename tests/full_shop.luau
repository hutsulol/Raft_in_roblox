local C = require("../src/ReplicatedStorage/ShopConfig")
local Rules = require("../src/ReplicatedStorage/ShopRules")
local Layout = require("../src/ReplicatedStorage/ShopLayout")
local Mock = require("./save_mock")
local Sessions = require("../src/ServerScriptService/PirateSessions")

local midnight = 20000*86400
local data = {pirate=6000}
local cards = {{id="Log",amount=3},{id="Pirate",amount=10}}
for i=1,5 do
	local token = "pack"..i
	assert(Rules.pack(data,midnight-1,token,cards))
	assert(Rules.pack(data,midnight-1,token,{}))
	assert(not Rules.pack(data,midnight-1,"another",cards))
	assert(not Rules.open(data,"forged"))
	assert(Rules.open(data,token) and Rules.open(data,token))
end
assert(data.pirate==1050 and data.shop.cards.Log==15 and not Rules.pack(data,midnight-1,"six",cards))
assert(Rules.pack(data,midnight,"six",cards) and data.pirate==50)
assert(Rules.remaining(data.shop,C.pack,midnight)==4)
assert(Rules.open(data,"six") and not Rules.pack(data,midnight,"seven",cards))
assert(data.pirate==60 and data.shop.cards.Log==18)
assert(Rules.free(data,midnight,"a") and Rules.free(data,midnight,"a"))
assert(not Rules.free(data,midnight+17999,"b") and data.pirate==85)
assert(Rules.free(data,midnight+18000,"b") and data.pirate==110)
assert(Rules.activate(data,midnight) and Rules.activate(data,midnight+86400*40))
assert(data.shop.freeAdUntil == midnight+30*86400)
local product = table.clone(C.products.storm)
assert(not Rules.receipt(data,midnight,product,"test"))
product.productId,product.image = 1,2
local monday = 4*86400
assert(Rules.receipt(data,monday,product,"a"))
assert(Rules.receipt(data,monday,product,"a"))
assert(not Rules.receipt(data,monday+7*86400-1,product,"b"))
assert(Rules.receipt(data,monday+7*86400,product,"b"))
assert(data.pirate==3110 and data.shop.cards.StormMusket==2)

-- Перебираем каждый билет точно, включая границы и отдельный шанс последней позиции.
for _, last in {false,true} do
	local actual, sum = {},0
	for ticket=1,9800 do
		local j = 0
		local drawn = Rules.draw(function(a,b)
			if b == 9800 then j += 1 return ticket end
			if a == 2 then return 3 end
			return b
		end)
		assert(#drawn==3 and j==3)
		local card = drawn[last and 3 or 1]
		actual[card.id] = (actual[card.id] or 0)+1
	end
	for _, group in C.groups do
		local n = #group.items
		local chance = Rules.odds(group,last)*n
		sum += chance
		assert(math.abs(chance*98-(actual[group.items[n][1]] or 0))<1e-8)
	end
	assert(math.abs(sum-100)<1e-8 and (actual.Pirate or 0)==(last and 980 or 0))
end
assert(#Rules.draw(function(a) return a end)==2)
assert(math.abs(Rules.odds(C.groups[1],false)-7000/98/13)<1e-8)

-- Реальные обработчики магазина и общая очередь PirateProgression на копиях одного ключа.
local db,key = Mock.store(),"player_1"
db.values[key]={pirate=3000,upgrades={Cannon=2}}
local serverId = 0
local function server(restricted,configured)
	serverId += 1
	local name,count = serverId,0
	local env = Mock.environment(db)
	env.game.HttpService.GenerateGUID = function() count += 1 return name.."."..count end
	local market = {PromptProductPurchaseFinished=Mock.signal()}
	env.game.MarketplaceService = market
	env.game.PolicyService = {GetPolicyInfoForPlayerAsync=function()
		if restricted=="error" then error("Сбой") end
		return {ArePaidRandomItemsRestricted=restricted}
	end}
	env.script.Parent.PirateSessions = Sessions
	local config = table.clone(C)
	config.images, config.products = table.clone(C.images),table.clone(C.products)
	if configured then
		for k in config.images do config.images[k]=1 end
		config.products.storm=product
	end
	local function module(k)
		if k=="WeaponUpgradeConfig" then return {KEY_PREFIX="player_",BALANCE_ATTR="Pirate",DAYS_RECORD_ATTR="DaysRecord",Weapons={}} end
		if k=="ShopConfig" then return config end
		if k=="ShopRules" then return Rules end
		return k
	end
	config.ready = function(item)
		if item==C.pack then return configured end
		return C.ready(item)
	end
	env.require = module
	local remote,handlers = {},{}
	env.Instance={new=function(class)
		if class=="RemoteFunction" then return remote end
		return {FireClient=function() end}
	end}
	env.Random={new=function() return {NextInteger=function(_,a) return a end} end}
	env._G.RegisterProductHandler = function(id,fn) handlers[id]=fn end
	Mock.run(env,Mock.section("PirateCurrency"))
	Mock.run(env,Mock.section("PirateProgression"))
	Mock.run(env,Mock.section("Shop"))
	local p = Mock.player(1)
	p.attrs.RaftSaveApplied = true
	env.game.Players:add(p)
	local function request(...)
		env.task.step(1)
		return remote.OnServerInvoke(p,...)
	end
	return request,p,handlers,env
end
for _, policy in {true,"error"} do
	local call = server(policy,true)
	assert(not call("state").packAllowed and not call("odds").quote and not call("pack","fake").ok)
end
local off,_,empty = server(false,false)
assert(not off("state").packAllowed and not next(empty))
assert(not off("prompt","storm").ok and not off("pack","x").ok)
local call,p,handlers,env = server(false,true)
assert(call("state").packAllowed and not call("pack","x").ok)
local denied = assert(call("odds").quote)
local policy = env.game.PolicyService
local checkPolicy = policy.GetPolicyInfoForPlayerAsync
policy.GetPolicyInfoForPlayerAsync = function() return {ArePaidRandomItemsRestricted=true} end
assert(not call("pack",denied).ok and db.values[key].pirate==3000)
policy.GetPolicyInfoForPlayerAsync = checkPolicy
call,p,handlers,env = server(false,true)
assert(call("state").packAllowed)
local quote = assert(call("odds").quote)
local pack = call("pack",quote)
assert(pack.ok and p.attrs.Pirate==2000 and not call("pack",quote).ok)
local again,q,second = server(false,true)
assert(again("state").pending.token==pack.pending.token)
assert(again("open",pack.pending.token).ok)
assert(call("open",pack.pending.token).ok and db.values[key].shop.cards.Log==2)
assert(again("free",9000).ok and not call("free").ok)
local receipt = {ProductId=1,PurchaseId="purchase"}
local update = db.UpdateAsync
function db:UpdateAsync(k,change)
	local value = update(self,k,change)
	self.UpdateAsync = update
	error("Ответ потерян после записи")
end
local accepted
env.task.spawn(function() accepted=handlers[1](p,receipt) end)
env.task.step(5)
assert(accepted and second[1](q,receipt))
assert(db.values[key].pirate==3525 and db.values[key].shop.cards.Log==2)
assert(db.values[key].upgrades.Cannon==2 and db.values[key].shop.cards.StormMusket==1)
env.game.Players:remove(p)
assert(db.values[key].pirate==3525)

for _, size in {{1120,620},{844,390},{667,375}} do
	for tab=1,3 do
		local shop = {preview=true,packAllowed=true,balance=12450,now=1,nextFree=0,freeAdUntil=0,
			left=5,cards={Log=1},sold={}}
		local root = Layout.build(size[1],size[2],tab,shop)
		local actions = {}
		local function check(node)
			assert(node.w>0 and node.h>0)
			if node.action then
				assert(node.w>=44 and node.h>=44,node.action)
				actions[node.action] = true
			end
			for _, child in node.children do check(child) end
		end
		check(root)
		assert(actions.close and actions.tab1 and actions.tab2 and actions.tab3)
		if tab==1 then
			assert(actions.event and actions.hour3 and actions.free and actions.storm)
			shop.packAllowed = false
			actions = {}
			check(Layout.build(size[1],size[2],tab,shop))
			assert(not actions.event and actions.hour3)
			shop.packAllowed = true
		end
		if tab==2 then assert(actions.stack and actions.bag) end
		if tab==3 then assert(actions.freeAd) end
		shop.preview = false
		actions = {}
		check(Layout.build(size[1],size[2],tab,shop))
		assert(not actions.event and not actions.storm and not actions.freeAd and not actions.stack)
	end
end
print("OK Магазин: лимиты и UTC, 19 600 билетов, повторы, сохранение, политика, макеты")
