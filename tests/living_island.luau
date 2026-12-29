-- Сквозная логика смены и настоящий обработчик границы часа без Studio.
local fs,luau,serde=require("@lune/fs"),require("@lune/luau"),require("@lune/serde")
local Island=require("../src/ReplicatedStorage/LivingIsland")
local Shift=require("../src/ServerScriptService/LivingShift")
local Paths=require("../src/ServerScriptService/LivingPaths")
local Brain=require("../src/ServerScriptService/PirateIslandBrain")
local Tactics=require("../src/ServerScriptService/PirateTactics")
local C=require("../src/ReplicatedStorage/PirateIslandDefs").COMBAT
local map={
	rows={},heights={},
	starts={{-19,30,-101},{2,17,-89},{-8,17,-85},{17,17,-85},{13,8,2},{5,17,-99},
		{20,8,-11},{20,8,-8},{18,8,-6},{0,8,-4},{-7,17,-97}},
}
for row=1,214 do
	map.rows[row]=string.rep(".",201)
	map.heights[row]=table.create(201,row<65 and 1700 or 800)
end
-- Проверяем обход непроницаемой стены.
for row=140,150 do map.rows[row]=string.rep(".",100).."#"..string.rep(".",100) end
local nav=Paths.new(map)
local path=nav.route({x=-7,z=0},7,0)
assert(not nav.clear(-7,0,7,0) and #path>=2 and math.abs(path[1][2])>=5)
local x,z=-7,0
for _,p in path do assert(nav.clear(x,z,p[1],p[2])) x,z=p[1],p[2] end
assert(x==7 and z==0)
for row=140,150 do map.rows[row]=string.rep(".",201) end
assert(not Island.restore(nil) and not Island.restore({}) and not Island.restore(false))
assert(not Island.cleared({}))
for _,size in {{844,390},{1280,720},{1920,1080}} do
	local w,h=size[1],size[2]
	local scale,y=Island.layout(w,h,122)
	assert(y-scale*128>=134 and y+scale*128<h and scale*490<w)
end
local function simulate(size)
	local state=Shift.new(map,nav,Brain,Tactics,C,false)
	local players={}
	for id=1,size do players[id]={id=id,x=12+id,y=8,z=12,hp=1} end
	local function open() return true end
	local function hidden() return false end
	for _=1,180 do state:step(.2,{},false,open) end
	assert(state.shipped>=1 and not state.free)
	state:step(.2,players,false,hidden,{x=13,z=2,y=8,range=55})
	assert(state.people[7].clip=="Flinch" and state.people[5].noise)
	local shots=0
	for _=1,40 do
		state:step(.2,players,false,open)
		for i=1,6 do if state.people[i].order.fire then shots+=1 end end
	end
	assert(shots>0 and state.people[7].clip=="Cower")
	-- Уход и гибель дают пустую выборку целей. Отряд должен забыть последнюю цель.
	for _=1,140 do state:step(.2,{},false,open) end
	assert(not state.people[5].detected and not state.scared and not state.free)
	local roster={}
	for i=1,6 do roster[i]={Health=100} end
	local freed=0
	for i=1,6 do
		roster[i].Health=0
		state.people[i].dead=true
		assert(Island.cleared(roster)==(i==6))
		if Island.cleared(roster) and not state.free then freed+=1 end
		state:step(.2,{},false,open)
	end
	assert(state.free and freed==1 and state.people[7].clip=="MechanicJoyB")
	local victory=state.victory
	for _=1,240 do state:step(.2,{},false,open) end
	assert(state.victory==victory and state.people[8].uniform)
	local saved=serde.decode("json",serde.encode("json",Island.save(state.free)))
	assert(#saved.workers==4 and saved.guard==8)
	local restored=Shift.new(map,nav,Brain,Tactics,C,Island.restore(saved))
	for _=1,100 do restored:step(.2,players,true,open) end
	assert(restored.people[saved.guard].clip=="Sit" and not restored.victory)
	for i=1,6 do assert(restored.people[i].dead) end
	local guard=restored.people[8]
	for _=1,50 do
		restored:step(.2,{},false,open)
		if guard.climb then break end
	end
	assert(guard.climb)
	local visitor={{id=77,x=-19,y=17,z=-109,hp=1}}
	for _=1,25 do
		local y=guard.y
		restored:step(.2,visitor,false,open)
		assert(guard.clip~="Salute" and math.abs(guard.y-y)<.75)
	end
	restored:step(.2,visitor,false,open)
	if guard.clip~="Salute" then restored:step(.2,visitor,false,open) end
	assert(guard.top and guard.clip=="Salute")

	-- Модели острова уже нет. При повышенном Rebirth_trade ставка каменоломни та же.
	local tick,total,screen,notices=nil,0,Island.counter(0,Island.RATE,4.59),0
	local services={
		Players={GetPlayers=function() return table.clone(players) end,PlayerRemoving={Connect=function() end}},
		ReplicatedStorage={LivingIsland=Island,WaitForChild=function() error("нет нефти") end,
			FindFirstChild=function() return {FireClient=function(_,p,amount)
				assert(p.paid==amount) notices+=1
			end} end},
		Lighting={ClockTime=10.4},
		Workspace={FindFirstChild=function() return nil end,GetAttribute=function(_,k)
			return k=="FangsFreed" and Island.restore(saved)
		end},
		RunService={Heartbeat={Connect=function(_,f) tick=f end}},
	}
	for i,p in players do
		p.UserId,p.Parent,p.Name=i,true,"Матрос"..i
		p.GetAttribute=function() return 2 end
	end
	local globals={AddPirate=function(p,n) total+=n p.paid=n end}
	local env={game={GetService=function(_,k) return services[k] end},script={Parent={}},
		_G=globals,require=function(m) return m end,print=function() end}
	luau.load(fs.readFile("src/ServerScriptService/PassiveIncome.server.lua"),{environment=env})()
	tick()
	assert(total==0)
	services.Lighting.ClockTime=11
	tick() tick()
	assert(total==screen and notices==size and screen==Island.RATE)
	globals.SkipIncomeHour()
	assert(total==screen*2 and notices==size)
	for _,p in players do assert(p.paid==screen/size) end
end
for _,size in {1,2,3,4} do simulate(size) end
print("OK Два клыка — смена, тревога, уход, залп, сохранение, расчёт на 1–4 игроков")
