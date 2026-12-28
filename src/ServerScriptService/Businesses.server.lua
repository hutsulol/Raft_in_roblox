local Players, RS = game:GetService("Players"),game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
if require(RS:WaitForChild("BuildInfo")).isLobby() then return end
local Chain = require(script.Parent.BusinessChain)
local Site = require(script.Parent.BusinessSite)
local Kit = require(script.Parent.BusinessKit)
local Scene = require(script.Parent.BusinessScene)
local Sites = require(script.Parent.WorkerSites)
local Team = require(script.Parent.WorkerTeam)
local Residents = require(RS.SurvivorDefs)
local Levels = require(RS.BuildingLevels)
local Clock = require(RS.OceanClock)
local noon = Clock.secondsAt(12)
local remote = Instance.new("RemoteFunction")
remote.Name,remote.Parent = "BusinessRF",RS
local open = Instance.new("RemoteEvent")
open.Name,open.Parent = "BusinessBoard",RS
local plots, checked = {},setmetatable({},{__mode="k"})
local function day()
	return _G.GetDayCount and _G.GetDayCount() or 1
end
local function clock()
	return _G.GetDayClock and _G.GetDayClock() or 0
end
local function count()
	local n = 0
	for _,p in plots do if p.state then n+=1 end end
	return n
end
local function distance(player,pos)
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	local root = ch and ch:FindFirstChild("HumanoidRootPart")
	if not root or not hum or hum.Health<=0 or ch:GetAttribute("RescueState") then return math.huge end
	return (root.Position-pos).Magnitude
end
local function jobs(plot)
	local result = {}
	for role,site in plot.posts do
		local job = site.jobs[1]
		if not job then continue end
		local w = job.worker
		local def = Residents.CATALOG[w.def]
		result[role] = {worker=w, owner=job.owner, name=def and def.name or w.name,
			wage=def and Residents.wagePerHour(w.salary)*24 or 0}
	end
	return result
end
local function current(plot)
	local s = plot.state
	local staff = jobs(plot)
	local boxes,value = Chain.rate(s,staff,Levels)
	local phase = Chain.phase(s,staff,plot.loading)
	return staff,phase,boxes*value/1000
end
local function level(plot)
	if plot.factory and plot.model:GetAttribute("Level")~=nil then
		-- Рабочие места привязаны к корневой модели. Меняем только её содержимое.
		Scene.clear(plot)
		local replacement=Site.model(plot,plot.state.id,nil,plot.state.level)
		plot.model:ClearAllChildren()
		plot.model.Name=replacement.Name
		for _,p in replacement:GetChildren() do p.Parent=plot.model end
		replacement:Destroy()
	end
	plot.model:SetAttribute("Level",plot.state.level)
	Levels.apply(plot.model,plot.state.level)
end

local function build(plot,s,model)
	local def = Chain.defs[s.id]
	plot.state,plot.model = s,model
	if plot.modern then
		plot.island:SetAttribute("BusinessBuilt",true)
		local preview=plot.island:FindFirstChild("GuardedBusiness")
		if preview then preview:Destroy() end
	end
	plot.island:SetAttribute("KeepAlive",true)
	level(plot)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.Parent = workspace
	for _,role in Chain.posts do
		local title = (plot.island:GetAttribute("MapName") or "Остров").." · "..def.name.." · "..Chain.labels[role]
		plot.posts[role] = Sites.register(model,plot.island,"business",nil,"biz-"..s.key.."-"..role,function()
			local _,phase,income = current(plot)
			return income/24,0,("%s · %.1f мон./сут"):format(phase.name,income)
		end,title)
	end
	plot.last = clock()
	plot.board.CFrame = CFrame.new(plot.points.Board+Vector3.yAxis*3)*plot.origin.Rotation
end

local function mount(island,saved)
	local plot = Site.find(island,saved)
	if not plot then return end
	plot.key = game:GetService("HttpService"):GenerateGUID(false)
	plots[island] = plot
	local board = Instance.new("Part")
	board.Name,board.Anchored,board.Size = "BusinessBoard",true,Vector3.new(9,6,.45)
	board.CFrame = plot.origin*CFrame.new(Kit.points.Board+Vector3.yAxis*3)
	board.Material,board.Color = Enum.Material.Wood,Color3.fromRGB(84,55,42)
	local face = Instance.new("SurfaceGui")
	face.CanvasSize,face.Parent = Vector2.new(600,400),board
	local label = Instance.new("TextLabel")
	label.Size,label.BackgroundTransparency,label.TextWrapped = UDim2.fromScale(1,1),1,true
	label.TextColor3,label.Font,label.TextSize = Color3.fromRGB(255,230,174),Enum.Font.GothamBold,32
	label.Parent = face
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText,prompt.ObjectText = "Дела","Промысел"
	prompt.MaxActivationDistance,prompt.RequiresLineOfSight = 14,false
	prompt.Triggered:Connect(function(player) open:FireClient(player,plot.key) end)
	prompt.Parent,board.Parent = board,workspace
	plot.board,plot.label = board,label
	island.Destroying:Once(function()
		plots[island] = nil
		Scene.clear(plot)
		board:Destroy()
		if plot.model then plot.model:Destroy() end
	end)
	if saved then
		local s = Chain.restore(saved)
		if not s then return end
		build(plot,s,Site.model(plot,s.id,RS:FindFirstChild("Biz_"..s.id),s.level))
	end
	return plot
end

_G.BusinessExport = function(island)
	local plot = plots[island]
	if not plot or not plot.state then return end
	local copy = Chain.restore(plot.state)
	copy.rel = {island:GetPivot():ToObjectSpace(plot.origin):GetComponents()}
	if plot.shallow then
		local point=plot.origin:PointToObjectSpace(plot.shallow)
		copy.shoal={point.X,point.Y,point.Z}
	end
	return copy
end
_G.BusinessRestore = function(island,saved)
	if plots[island] then return plots[island].state ~= nil end
	checked[island] = true
	return mount(island,saved) ~= nil
end

local function offers(plot)
	local list = {}
	for _,id in Chain.order do
		local def = Chain.defs[id]
		if Chain.allowed(def,plot.island:GetAttribute("DenBusinessIsland") or plot.island.Name,plot.shallow) then
			table.insert(list,{id=id,name=def.name,cost=def.cost,from=def.from,day=def.day*Chain.buyerPercent/100,raw=def.raw,goods=def.goods})
		end
	end
	table.sort(list,function(a,b) return a.from<b.from end)
	return list
end

local function summary(player)
	local list = {}
	for island,plot in plots do
		local s = plot.state
		local near = distance(player,plot.board.Position)<=18
		if not s and not near then continue end
		local row = {key=plot.key,place=island:GetAttribute("MapName") or "Остров",near=near}
		if s then
			local staff,phase,income = current(plot)
			local def = Chain.defs[s.id]
			row.id,row.name,row.level,row.cost = s.id,def.name,s.level+1,Levels.Costs[s.level]
			row.stock,row.nextSale,row.income,row.phase = #s.stock,math.max(day()+(clock()>=noon and 1 or 0),s.nextSale),income,phase.name
			row.raw,row.goods,row.posts = def.raw,def.goods,{}
			if def.items or def.press then row.help = def.press and "Крутить пресс" or "Принести · "..def.raw end
			for _,role in Chain.posts do
				local job = staff[role]
				table.insert(row.posts,{id=plot.posts[role].id,label=Chain.labels[role],name=job and job.name})
			end
		else row.offers=offers(plot) end
		table.insert(list,row)
	end
	table.sort(list,function(a,b) return a.key<b.key end)
	return {list=list,day=day(),count=count(),limit=Chain.limit(day()),budget=Chain.budget(day())}
end

local function help(player,plot)
	local s = plot.state
	local def = Chain.defs[s.id]
	if not (def.items or def.press) then return "Здесь помощь не требуется" end
	local item
	if def.items then
		local inv = _G.GetInventory and _G.GetInventory(player)
		for _,k in def.items do if inv and (inv[k] or 0)>=1 then item=k break end end
		if not item or not _G.RemoveResourceFromInventory then return "Нужно сырьё · "..def.raw end
	end
	local today,old = day(),s.helpDay
	if not Chain.help(s,today,jobs(plot).Work) then return "Нужны мастер, место и одна помощь в сутки" end
	if item then
		if _G.RemoveResourceFromInventory(player,item,1)~=1 then
			s.helpDay,s.boost=old,0
			return "Не хватает сырья"
		end
		if _G.SendInventory then _G.SendInventory(player) end
	end
	return "Работа ускорена на одну партию"
end

local function action(player,plot,verb,id)
	if distance(player,plot.board.Position)>18 or not plot.island:GetAttribute("Cleared") then return "Подойди к доске" end
	if verb=="help" and plot.state then return help(player,plot) end
	local request = {state=plot.state,near=true,cleared=true,captain=_G.IsRaftOwner and _G.IsRaftOwner(player),
		island=plot.island:GetAttribute("DenBusinessIsland") or plot.island.Name,shallow=plot.shallow}
	local cost,why = Chain.price(Levels,request,id,verb,day(),count(),player:GetAttribute("Pirate") or 0)
	if not cost then return why end
	local model
	if verb=="buy" then model=Site.model(plot,id,RS:FindFirstChild("Biz_"..id)) end
	if not _G.SpendPirate or not _G.SpendPirate(player,cost) then
		if model then model:Destroy() end
		return "Не хватает монет"
	end
	if model then
		build(plot,Chain.restore({id=id,key=plot.key,owner=player.UserId,nextSale=day()+(clock()>=noon and 1 or 0)}),model)
	else
		plot.state.level+=1
		level(plot)
	end
	return "Готово"
end

local lastCall = setmetatable({},{__mode="k"})
remote.OnServerInvoke = function(player,verb,key,id)
	if not player:GetAttribute("RaftSaveApplied") or not _G.RaftEconomyReady or not _G.RaftEconomyReady() then return end
	if os.clock()<(lastCall[player] or 0) then return end
	lastCall[player] = os.clock()+.18
	if verb=="state" then return summary(player) end
	if type(key)~="string" or type(id)~="string" then return end
	for _,plot in plots do
		if plot.key==key then
			local message = action(player,plot,verb,id)
			return summary(player),message
		end
	end
end

-- Одна очередь на плот. Места в трюме резервируем до начала погрузки.
local function manifest(sell)
	local queue,today = {},day()
	for _,plot in plots do
		if plot.state and plot.state.nextSale<=today then table.insert(queue,plot) end
	end
	table.sort(queue,function(a,b) return a.state.key<b.state.key end)
	local budget = Chain.budget(today)
	for i=1,#queue do
		local plot = queue[(today+i-2)%#queue+1]
		local s = plot.state
		local owner = Players:GetPlayerByUserId(s.owner)
		if not owner then
			for _,p in Players:GetPlayers() do if _G.IsRaftOwner(p) then owner=p break end end
		end
		plot.reserved = 0
		if not owner or not owner:GetAttribute("RaftSaveApplied") or not jobs(plot).Work then
			if sell then s.nextSale=today+1 end
			continue
		end
		if not sell then
			local n,pay = Chain.quote(s,budget)
			plot.reserved = n
			budget-=pay
			continue
		end
		local n,pay = Chain.sell(s,today,budget,function(amount) return _G.PassiveIncomeAdd(owner,amount,0) end)
		budget-=pay
		if n>0 then
			plot.saleAt,plot.paid,plot.sold = os.clock(),pay,n
		end
	end
end

_G.BusinessNoon = function()
	if not _G.PassiveIncomeAdd or not _G.AddPirate or not Team.refresh then return end
	Team.refresh()
	manifest(true)
end

local function update(plot,now,t)
	local s = plot.state
	if not s then
		if not plot.menu then
			local lines = {"ПРОМЫСЛЫ  ·  цена / выручка в сутки"}
			for _,offer in offers(plot) do table.insert(lines,("%s   %d / %.1f"):format(offer.name,offer.cost,offer.day)) end
			table.insert(lines,"До зарплат · полная смена\nПриёмщик · Мастер · Отгрузка")
			plot.menu = table.concat(lines,"\n")
			plot.label.Text = plot.menu
		end
		return
	end
	local staff = jobs(plot)
	local last = plot.last
	plot.last = t
	local dt = t-last
	if dt<0 and last>Clock.duration-30 and t<30 then dt+=Clock.duration end
	local start = noon-Chain.loading
	plot.loading = t>=start and t<noon and (plot.reserved or 0)>0 and s.nextSale<=day() and staff.Work~=nil
	if dt>0 and dt<30 then
		local pause = math.max(0,math.min(t,noon)-math.max(last,start))
		Chain.advance(s,staff,Levels,dt-pause,Clock.duration)
	end
	local _,phase,income = current(plot)
	local def = Chain.defs[s.id]
	local paid = plot.saleAt and now-plot.saleAt<7 and ("Продано %d · +%d мон."):format(plot.sold,plot.paid)
	local text = ("%s · ур. %d\n%s → %s\n%s\nЯщиков %d · %.1f мон./сут\nСкупщик в 12:00"):format(
		def.name,s.level+1,def.raw,def.goods,paid or phase.name,#s.stock,income)
	if plot.label.Text~=text then plot.label.Text=text end
	local closest = math.huge
	for _,player in Players:GetPlayers() do closest=math.min(closest,distance(player,plot.origin.Position)) end
	if closest<180 then Scene.sync(plot,staff,phase,now,(t-start)/Chain.loading,closest)
	elseif plot.view then Scene.clear(plot) end
end

task.spawn(function()
	while true do
		task.wait(2)
		if not (_G.ListMapIslands and _G.RaftEconomyReady and _G.RaftEconomyReady()) then continue end
		for _,island in _G.ListMapIslands() do
			if island:GetAttribute("Cleared") and not checked[island] then
				checked[island]=true
				mount(island)
			end
		end
	end
end)
local nextThink,nextFrame = 0,0
Run.Heartbeat:Connect(function()
	local now = os.clock()
	local think = now>=nextThink
	if now<nextFrame and not think then return end
	nextFrame=now+1/30
	if think then nextThink=now+.2 end
	local t = clock()
	local online = #Players:GetPlayers()>0
	if think and online and t>=noon-Chain.loading and t<noon then manifest(false) end
	for _,plot in plots do
		if think then
			if online then update(plot,now,t)
			else
				plot.last = t
				if plot.view then Scene.clear(plot) end
			end
		end
		if plot.view then Scene.frame(plot,now) end
	end
end)
