local Mock = require("./save_mock")
local raft = require("./raft_mock")
local fs = require("@lune/fs")
local D = require("../src/ReplicatedStorage/RebirthDefs")
local ledger = require("../src/ServerScriptService/RebirthLedger")
local L = ledger(D)

local run = L.new("days")
local captain = L.member(run,"1")
local expected = {[1]=0,[2]=0,[3]=1,[5]=1,[8]=3,[10]=5,[15]=20,[20]=30,[25]=55,[30]=70,[31]=93}
for day=1,35 do
	if day > 1 then
		assert(L.dawn(run,day-1,{["1"]=true}))
		assert(not L.dawn(run,day-1,{["1"]=true}))
	end
	if expected[day] then
		for level=0,10 do
			local p = D.result(captain,level,true)
			assert(p.total == math.round(expected[day]*(1+level*.25)) + (day>=3 and 3 or 0))
		end
	end
end
assert(run.finale and D.result(captain,0,false).total == 93)
local skip = L.new("admin")
local guest = L.member(skip,"2")
L.dawn(skip,5,{["2"]=true})
L.dawn(skip,10,{["2"]=true},false)
L.dawn(skip,6,{["2"]=true})
assert(guest.days == 3 and D.result(guest,0,false).total == 3)
for _,n in {-1,1.1,0/0,math.huge,"1",4} do assert(not L.choose(skip,n,3)) end
for _,n in {-1,1.1,0/0,math.huge,"1",4} do assert(not L.choose(L.new("x"),n,3)) end
local account = L.account({unlocked=99})
assert(account.unlocked==10 and account.balance==0)
assert(not L.buy(account,"stock",0) and not L.buy(account,"bad",0))
account.balance=1000
for _,u in D.up do
	for i,cost in u.cost do
		local previous = account.balance
		assert(L.buy(account,u.id,i-1) and account.balance==previous-cost)
		assert(not L.buy(account,u.id,i-1))
	end
	assert(not L.buy(account,u.id,#u.cost))
end
assert(account.balance==1000-406)
for i=1,50 do
	run.id = tostring(i)
	L.close(run)
	L.pay(account,run,"1")
	local b = account.balance
	L.pay(account,run,"1")
	assert(account.balance == b and account.unlocked == 10)
end
assert(#account.paid == 32)
print("OK формула, нет капитана / ушёл, границы шторма, цены, повтор")

-- Настоящие очередь аккаунта и сервис, раздельные базы плота и игрока.
local serial = 0
local function server(db, ocean, clock)
	local e = Mock.environment(db)
	e._G.__studio = true
	local game, api = e.game, e._G
	local players = game.Players
	local remote = {OnServerEvent=Mock.signal()}
	function remote:FireClient(p,mode,data)
		p.mode=mode
		if mode=="deadline" then p.state.deadline=data else p.state=data end
	end
	function remote:FireAllClients(mode,data) for _,p in players:GetPlayers() do self:FireClient(p,mode,data) end end
	e.Instance = {new=function() return remote end}
	local ws = raft.node("Workspace","World")
	e.workspace = ws
	function ws:GetServerTimeNow() return (clock or 100) + e.task.now end
	function game.HttpService:GenerateGUID() serial+=1 return "guid"..serial end
	game.TeleportService = {TeleportInitFailed=Mock.signal()}
	e.script.Parent.PirateSessions = require("../src/ServerScriptService/PirateSessions")
	local config = require("../src/ReplicatedStorage/WeaponUpgradeConfig")
	local modules = {WeaponUpgradeConfig=config,RebirthLedger=ledger,RebirthDefs=D,
		RaftSaveGuard=require("../src/ServerScriptService/RaftSaveGuard")}
	e.require = function(k)
		if k == e.script.Parent.PirateSessions then return k end
		return assert(modules[k])
	end
	Mock.run(e,Mock.section("PirateCurrency"))
	Mock.run(e,Mock.section("PirateProgression"))
	e.service = Mock.run(e,fs.readFile("src/ServerScriptService/RebirthService.lua"))
	game.ReplicatedStorage.DayCount = raft.node("IntValue","DayCount")
	api.SetDayCount = function(n) e.day=n end
	api.GetDayCount = function() return e.day or 1 end
	api.IsRaftOwner = function(p) return p.UserId == 1 end
	api.TeleportPlayersToLobby = function(ps) ps[1].left=true return true end
	api.AddResourceToInventory = function(p,k,n) p.bag[k]=(p.bag[k] or 0)+n end
	api.GrantStartWorkers = function(p,n) p.workers=(p.workers or 0)+n end
	function e:join(id, name, saved)
		local p = Mock.player(id)
		p.bag,p.attrs.RaftSaveApplied={},true
		players:add(p)
		e.task.spawn(e.service.join,ocean,p,name,not saved,id==1,saved)
		return p
	end
	function e:send(p,...)
		e.task.step(.25)
		e.task.spawn(remote.OnServerEvent.fire,remote.OnServerEvent,p,...)
	end
	function e:dawn(n)
		e.day = n+1
		api.RebirthDawn(n)
	end
	return e
end

do
	local db, ocean = Mock.store(), Mock.store()
	db.values.player_1 = {pirate=18,upgrades={},class={selected="test"},rebirth={
		balance=10,unlocked=3,levels={cash=1,stock=1,worker=2,hull=2,wind=1,trade=1,dmg=1,hook=1}}}
	local e = server(db,ocean)
	local api = e._G
	local p = e:join(1,"trip")
	assert(p.bag.Log==25 and p.bag.Leaves==20 and p.bag.Plastic==15 and p.workers==2)
	assert(p.attrs.Pirate==93 and api.RebirthDamage(p)==1.04)
	local coins,caught=0,0
	for i=1,100 do
		coins+=api.RebirthExtra(p,"trade",3)
		caught+=api.RebirthExtra(p,"hook",1)
	end
	assert(coins==12 and caught==5)
	e:send(p,"buy","stock",0)
	assert(p.bag.Log==25)
	e:send(p,"buy","stock",1)
	assert(p.bag.Log==50 and p.state.balance==4)
	e:send(p,"storm",4)
	e:send(p,"storm",3)
	e:send(p,"storm",0)
	assert(api.RebirthEnemy()==1 and ocean.values.reb_trip.storm==3)
	assert(api.RebirthWind()==.3 and not api.RebirthWind())
	api.AddPirate(p,7)
	e.game.Players:remove(p)
	assert(db.values.player_1.pirate==100)
	local back = e:join(1,"trip")
	assert(not back.bag.Log and not back.workers and back.attrs.Pirate==100)
	for i=1,7 do e:dawn(i) end
	assert(api.RebirthEnemy()==1.45)
	db.values.player_2 = {rebirth={levels={hull=5}}}
	local q = e:join(2,"trip")
	assert(e.workspace.attrs.RebirthHull==1.3 and api.RebirthDamage(q)==1)
	e:send(q,"storm",1)
	e:send(back,"buy","dmg",1)
	assert(db.values.player_1.rebirth.balance==4 and ocean.values.reb_trip.storm==3)
	for i=8,10 do e:dawn(i) end
	e:send(q,"restart")
	assert(not ocean.values.reb_trip.closed)
	assert(api.RebirthOffer(60))
	e:dawn(11)
	assert(api.RebirthRevive() and not api.RebirthWind())
	assert(not ocean.values.reb_trip.pending and #db.values.player_1.rebirth.paid==0)
	assert(api.RebirthOffer(60))
	e.game.Players:remove(q)
	assert(#db.values.player_2.rebirth.paid==0)
	e.game.Players:remove(back)
	local a,b=db.values.player_1,db.values.player_2
	assert(a.pirate==100 and a.class.selected=="test" and a.rebirth.balance==4+21+3)
	assert(b.rebirth.balance==16+3 and b.rebirth.paid[1].result.days==4)
	assert(ocean.values.reb_trip.closed)
	e.game.close()
	assert(db.values.player_1.rebirth.balance==28)
end
print("OK дуэт, выход, повторное крушение, вторая жизнь, максимум, разовый старт")

do
	local db, ocean = Mock.store(), Mock.store()
	db.values.player_1={pirate=10,rebirth={levels={cash=2}}}
	local first=server(db,ocean)
	local p=first:join(1,"short")
	assert(p.attrs.Pirate==160)
	first._G.RebirthFinish()
	local second=server(db,ocean)
	assert(second:join(1,"next").attrs.Pirate==160)
	for i=1,9 do second:dawn(i) end
	local p2=second.game.Players.list[1]
	second:send(p2,"restart")
	assert(p2.mode=="confirm")
	second:send(p2,"confirm","wrong")
	assert(not ocean.values.reb_next.closed)
	second:send(p2,"confirm",p2.state.confirm)
	assert(ocean.values.reb_next.closed and p2.state.result.total==8)
	second:send(p2,"buy","stock",0)
	assert(p2.state.balance==5 and not p2.bag.Log)
	local third=server(db,ocean)
	assert(third:join(1,"long").attrs.Pirate==310)
end
print("OK быстрый рестарт, подтверждение, магазин после конца")

-- Обрыв перед фиксацией, после неё и после записи счёта без ответа.
for stop=1,4 do
	local db,ocean = Mock.store(),Mock.store()
	local e = server(db,ocean)
	local p = e:join(1,"lost")
	for i=1,30 do e:dawn(i) end
	assert(p.state.offer)
	assert(e._G.RebirthOffer(30))
	local update=db.UpdateAsync
	if stop==2 then db.writeHook=function() error("нет записи") end end
	if stop==3 then
		db.UpdateAsync=function(self,k,f) update(self,k,f) error("ответ потерян") end
	end
	if stop>1 then e.task.spawn(e._G.RebirthFinish) e.task.step(5) end
	db.UpdateAsync,db.writeHook=update,nil
	local recovered=server(db,ocean,200)
	local q=recovered:join(1,"new")
	assert(q.state.balance==96 and q.state.unlocked==1 and #db.values.player_1.rebirth.paid==1)
	assert(ocean.values.reb_lost.closed)
	assert(recovered.service.inspect(ocean,{runId="lost"},"player_1"))
end
print("OK восстановление после падения на выборе, после закрытия, до ответа и после начисления")

do
	local db,ocean=Mock.store(),Mock.store()
	db.fail.player_1=true
	local e=server(db,ocean)
	local p=e:join(1,"unread")
	e.task.step(15)
	assert(not e._G.UpdateRebirth(p,function() error("трансформация запрещена") end))
	e.game.Players:remove(p)
	assert(not db.writes.player_1)
	ocean.fail.reb_bad=true
	assert(not pcall(e.service.inspect,ocean,{runId="bad"},"player_1"))
	assert(not ocean.writes.reb_bad)
end

do
	local db,ocean=Mock.store(),Mock.store()
	local e=server(db,ocean)
	local p=e:join(1,"save")
	e:dawn(1) e:dawn(2)
	e._G.RebirthOffer(30)
	e.game.close()
	assert(db.values.player_1.rebirth.balance==4)
	ocean.values.player_1={runId="save",inventory={Log=42},raft={}}
	ocean.values.player_1_s2={runId="else",inventory={Log=27},raft={}}
	ocean.values.player_1_s3={runId="save",inventory={Log=10},raft={}}
	for _,slot in {1,3} do
		local new=server(db,ocean)
		local world=raft.server(ocean,false,nil,new.service)
		local a=world:join(1,slot)
		world.task.step(5)
		assert(a.attrs.RaftSaveApplied and a.inv.Log==0 and world.sessions[a].runId~="save")
		assert(ocean.values.player_1_s2.inventory.Log==27 and not ocean.writes.player_1_s2)
	end
end
print("OK остановка, закрытые слоты, сбой чтения")

do
	local db,ocean=Mock.store(),Mock.store()
	db.values.player_1={pirate=5,rebirth={levels={cash=1,wind=1,stock=1},unlocked=5}}
	-- База приняла запись, клиент хранилища не получил подтверждение.
	for _,store in {db,ocean} do
		local update = store.UpdateAsync
		store.UpdateAsync=function(self,k,f)
			update(self,k,f)
			self.UpdateAsync=update
			error("ответ потерян")
		end
	end
	local first=server(db,ocean)
	local p=first:join(1,"keep")
	first.task.step(5)
	assert(p.attrs.Pirate==80 and p.bag.Log==25 and ocean.values.reb_keep.rev==1)
	first:send(p,"storm",5)
	assert(first._G.RebirthWind()==D.wind)
	first._G.RebirthTestNights(9)
	local guest=first:join(2,"keep")
	first:dawn(10)
	local nextServer=server(db,ocean)
	local saved={runId="keep",daysSurvived=6}
	assert(not nextServer.service.inspect(ocean,saved,"player_1"))
	local q=nextServer:join(1,"keep",saved)
	assert(q.attrs.Pirate==80 and not q.bag.Log and not nextServer._G.RebirthWind())
	assert(not q.state.buy and not q.state.choose and q.state.storm==5)
	nextServer:dawn(6)
	nextServer._G.RebirthTestNights(30)
	assert(q.state.offer and nextServer.day==31 and q.state.unlocked==6 and q.state.balance==0)
	nextServer:send(q,"finish")
	assert(q.state.result.total==212 and q.state.unlocked==6)
	assert(db.values.player_2.rebirth.paid[1].result.total==0)
end

do
	local db,ocean=Mock.store(),Mock.store()
	local e=server(db,ocean)
	local a,b=e:join(1,"shop"),e:join(2,"shop")
	e._G.RebirthTestNights(9)
	e._G.RebirthFinish()
	for _=1,17 do
		e:send(a,"shop")
		e.task.step(10)
	end
	assert(b.left and not a.left)
	e:send(a,"shop")
	e.task.step(11)
	assert(a.left)
end
print("OK потеря ответов, продолжение раннего слота, финал, отдельные таймеры")

-- Полные обработчики крушения и жизней. Проверяем и старый таймер после возрождения.
for _,wreck in {true,false} do
	local db,ocean=Mock.store(),Mock.store()
	db.values.player_1={rebirth={levels={hull=5,wind=1}}}
	local e=server(db,ocean)
	local api, game = e._G,e.game
	local p=e:join(1,"over")
	local remotes={}
	function game.ReplicatedStorage:FindFirstChild(name)
		local r={OnServerEvent=Mock.signal()}
		function r:FireAllClients(d) self.last=d end
		remotes[name]=r
		return r
	end
	game.Workspace=e.workspace
	game.Players.RespawnTime=5
	game.MarketplaceService={PromptProductPurchaseFinished=Mock.signal()}
	raft.node("Model","Raft",e.workspace)
	e.require=function(k) assert(k=="DeathOnce") return require("../src/ServerScriptService/DeathOnce") end
	Mock.run(e,Mock.section("RaftHealth"))
	Mock.run(e,Mock.section("DeathPenalty"))
	api.RebirthTestNights(9)
	if wreck then
		assert(api.GetRaftHP()==13)
		api.DamageRaft(999)
		assert(math.abs(api.GetRaftHP()-3.9)<1e-6 and not ocean.values.reb_over.pending)
		api.DamageRaft(999)
		assert(api.GetRaftHP()>0)
		e.task.step(21)
		api.DamageRaft(999)
		assert(remotes.RaftDestroyed.last==60 and ocean.values.reb_over.pending)
		remotes.RaftGameOverAction.OnServerEvent:fire(p,"revive")
		assert(api.GetRaftHP()==13)
		e.task.step(21)
		api.DamageRaft(999)
		e.task.step(40)
	else
		api.SetTeamLives(0)
		api.TeamLivesRestored()
		assert(remotes.DeathScene.last.scene=="death" and ocean.values.reb_over.pending)
		remotes.DeathSceneAction.OnServerEvent:fire(p,"buy",remotes.DeathScene.last.generation)
		assert(api.GetTeamLives()==1 and not ocean.values.reb_over.pending)
		e.task.step(10)
		api.SetTeamLives(0)
		api.TeamLivesRestored()
		e.task.step(21)
	end
	assert(ocean.values.reb_over.pending and #db.values.player_1.rebirth.paid==0)
	e.task.step(wreck and 20 or 9)
	assert(p.state.result.total==8 and p.state.balance==8 and #db.values.player_1.rebirth.paid==1)
end
print("OK реальные таймеры плота и жизней, спасение 30%, защита и повтор гибели")
