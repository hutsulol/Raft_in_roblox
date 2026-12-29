-- Реальные обработчики покупки, часов, LOD и выгрузки со службами-заглушками.
local fs,luau,rb=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local raft=require("./raft_mock")
do
	local db,e=raft.seeded()
	local original={id="smoked",stock={10200}}
	db.values[raft.key].world={islands={{name="JawsIsle_SCENE",cf=raft.cf,business=original}}}
	e._G.SpawnIsland=function() return false,"Нет острова" end
	local owner=e:join(1)
	e.task.step(5)
	e:manual(owner)
	assert(not owner.reply and db.values[raft.key].world.islands[1].business.stock[1]==10200)
end
local Chain=require("../src/ServerScriptService/BusinessChain")
local C,V=rb.CFrame.new,rb.Vector3.new
local function run(saved)
	local api,remotes,posts={}, {}, {}
	local now,today=0,10
	local root={Position=V(0,3,-15)}
	local char={FindFirstChild=function() return root end,FindFirstChildOfClass=function() return {Health=100} end,GetAttribute=function() end}
	local p={UserId=12,Pirate=2000,RaftSaveApplied=true,Character=char,GetAttribute=function(self,k) return self[k] end}
	local q=table.clone(p)
	q.UserId=18
	local players={GetPlayers=function() return {p,q} end,GetPlayerByUserId=function(_,id) return id==12 and p or q end}
	local rs={BuildInfo={isLobby=function() return false end},BuildingLevels=table.clone(require("../src/ReplicatedStorage/BuildingLevels")),
		OceanClock=require("../src/ReplicatedStorage/OceanClock"),SurvivorDefs={CATALOG={}},
		WaitForChild=function(self,k) return self[k] end,FindFirstChild=function() end}
	local function obj()
		return {SetAttribute=function(self,k,v) self[k]=v end,GetAttribute=p.GetAttribute,
			Destroy=function(self) self.dead=true end,Triggered={Connect=function() end}}
	end
	local isle=obj()
	isle.Name,isle.Cleared,isle.GetPivot="JawsIsle_SCENE",true,function() return C() end
	local delete,beat
	isle.Destroying={Once=function(_,fn) delete=fn end}
	local frameCount,cleared=0,0
	local scene={sync=function(plot) plot.view=true end,frame=function() frameCount+=1 end,
		clear=function(plot) plot.view=nil cleared+=1 end}
	local server={BusinessChain=Chain,BusinessKit={points={Board=V(0,0,-15)}},BusinessScene=scene,
		BusinessSite={find=function() return {origin=C(),island=isle,posts={}} end,
			model=function(plot) plot.points={Board=V(0,0,-15)} return obj() end},
		WorkerTeam={refresh=function() end},WorkerSites={register=function(_,_,_,_,key)
			local post = {id=key,jobs={}}
			posts[key]=post
			return post
		end}}
	rs.BuildingLevels.apply=function() end
	local services={Players=players,ReplicatedStorage=rs,HttpService={GenerateGUID=function() return "1234" end},
		RunService={Heartbeat={Connect=function(_,fn) beat=fn end}}}
	local env=table.clone(rb)
	env.script,env._G,env.workspace={Parent=server},api,{}
	env.require=function(module) return module end
	env.game={GetService=function(_,k) return services[k] end}
	env.Instance={new=function(k) local item=obj()
		if k=="Part" then item.Position=root.Position end
		remotes[k]=item return item end}
	env.os={clock=function() return now end}
	local scan
	env.task={spawn=function(fn) scan=coroutine.create(fn) end,wait=coroutine.yield}
	api.GetDayCount=function() return today end
	api.GetDayClock=function() return now end
	api.IsRaftOwner=function(player) return player==p end
	api.RaftEconomyReady=function() return true end
	api.ListMapIslands=function() return {isle} end
	api.SpendPirate=function(player,cost) assert(player==p) p.Pirate-=cost return true end
	local paid,calls=0,0
	api.AddPirate=function() error("Мимо пула") end
	api.PassiveIncomeAdd=function(owner,n,oil)
		assert(owner==p and oil==0)
		paid+=n calls+=1
		return true
	end
	luau.load(fs.readFile("src/ServerScriptService/Businesses.server.lua"),{environment=env,injectGlobals=true})()
	if saved then assert(api.BusinessRestore(isle,saved)) end
	assert(coroutine.resume(scan))
	assert(coroutine.resume(scan))
	local function invoke(player,action)
		now+=.3
		return remotes.RemoteFunction.OnServerInvoke(player,action,"1234","smoked")
	end
	if not saved then
		invoke(q,"buy")
		assert(not api.BusinessExport(isle))
		invoke(p,"buy")
		invoke(p,"buy")
		assert(p.Pirate==1550 and isle.KeepAlive)
		invoke(p,"upgrade")
		assert(p.Pirate==1150)
	end
	local post=posts["biz-1234-Work"]
	post.jobs[1]={owner=q.UserId,worker={uid="guest",name="Ян",trade="loader"}}
	if not saved then
		for i=2,148 do
			now=i
			if i==45 then root.Position=V(275,5,0) end
			if i==135 then root.Position=V(0,3,-15) end
			beat()
		end
		assert(cleared==1 and frameCount==57)
		local copy=api.BusinessExport(isle)
		assert(copy.level==1 and #copy.stock==2 and copy.nextSale==10 and copy.progress>0)
		now=160
		beat()
		assert(#api.BusinessExport(isle).stock==2 and calls==0)
		delete()
		assert(not api.BusinessExport(isle))
		return copy
	end
	assert(api.BusinessExport(isle).progress==saved.progress)
	now=190
	assert(invoke(p,"state").list[1].nextSale==11)
	api.BusinessNoon()
	api.BusinessNoon()
	assert(paid==30 and calls==1)
	local copy=api.BusinessExport(isle)
	assert(#copy.stock==0 and copy.remainder==600 and copy.nextSale==11)
end
run(run())
print("OK доска, гость, общий склад, выгрузка, повторный полдень")
