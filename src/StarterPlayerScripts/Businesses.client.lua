local RS = game:GetService("ReplicatedStorage")
if require(RS:WaitForChild("BuildInfo")).isLobby() then return end
local remote = RS:WaitForChild("BusinessRF")
local team = RS:WaitForChild("SurvivorsRF")
local board = RS:WaitForChild("BusinessBoard")
local gui = Instance.new("ScreenGui")
gui.Name,gui.DisplayOrder,gui.ResetOnSpawn,gui.Enabled = "Businesses",35,false,false
gui.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
local rgb,at = Color3.fromRGB,UDim2.fromOffset
local navy,blue,cream,gold,teal = rgb(24,44,63),rgb(42,72,93),rgb(252,239,201),rgb(251,189,72),rgb(42,126,122)
local function panel(parent,class,x,y,w,h,color)
	local frame = Instance.new(class)
	frame.Size,frame.Position,frame.BackgroundColor3,frame.BorderSizePixel = at(w,h),at(x,y),color,0
	Instance.new("UICorner",frame).CornerRadius = UDim.new(0,12)
	frame.Parent = parent
	return frame
end
local function label(parent,x,y,w,h,text,size)
	local l = Instance.new("TextLabel")
	l.Position,l.Size,l.BackgroundTransparency = at(x,y),at(w,h),1
	l.Font,l.TextSize,l.TextColor3 = Enum.Font.GothamBold,size,cream
	l.Text,l.TextXAlignment,l.TextWrapped = text,Enum.TextXAlignment.Left,true
	l.Parent = parent
	return l
end
local function button(parent,x,y,w,text,fn,primary)
	local b = panel(parent,"TextButton",x,y,w,42,primary and gold or teal)
	b.Font,b.TextSize,b.TextWrapped,b.TextColor3,b.Text = Enum.Font.GothamBold,16,true,primary and navy or cream,text
	b.Activated:Connect(fn)
end
local win = panel(gui,"Frame",0,0,706,536,navy)
win.AnchorPoint,win.Position = Vector2.new(.5,.5),UDim2.fromScale(.5,.5)
local scale = Instance.new("UIScale",win)
local title = label(win,22,10,590,46,"Дела",24)
local status = label(win,24,478,659,48,"",16)
status.TextColor3=gold
button(win,633,12,52,"×",function() gui.Enabled=false end)
local list = panel(win,"ScrollingFrame",16,69,674,405,navy)
list.ScrollBarThickness,list.AutomaticCanvasSize,list.CanvasSize = 6,Enum.AutomaticSize.Y,UDim2.new()
local layout = Instance.new("UIListLayout",list)
layout.SortOrder,layout.Padding = Enum.SortOrder.LayoutOrder,UDim.new(0,9)
local selected,post,busy
local refresh
local function draw(data)
	for _,child in list:GetChildren() do if child~=layout then child:Destroy() end end
	title.Text = ("Дела   %d / %d    ·    День %d"):format(data.count,data.limit,data.day)
	local n = 0
	local function row(h,first)
		n+=1
		local f = panel(list,"Frame",0,0,662,h,blue)
		f.LayoutOrder = first and -1 or n
		return f
	end
	if post then
		local crew = team:InvokeServer("state")
		local head = row(62)
		label(head,14,0,482,62,post.title,19)
		button(head,514,10,134,"Назад",function() post=nil refresh() end)
		local function member(w,kind,job)
			local f = row(66)
			label(f,16,2,474,60,w.name.."   ·   "..(w.title or "Житель").."\n"..job,16)
			local here = (w.site or w.buildingId)==post.id
			button(f,509,12,140,here and "Отозвать" or "Назначить",function()
				if busy then return end
				local result = team:InvokeServer(kind,w.uid,if here then nil else post.id)
				status.Text = result.why or "Назначение изменено"
				if result.ok then post=nil end
				refresh("state")
			end,true)
		end
		local names = {}
		for _,b in crew.workers.sites do names[b.id]=b.name end
		for _,w in crew.workers.list do member(w,"worker",names[w.site] or "Свободен") end
		for _,w in crew.survivors do member(w,"assign",w.job) end
		if n==1 then label(row(80),16,0,620,80,"Освободи рабочего с катера или пригласи жителя в команду.",17) end
		return
	end
	for _,r in data.list do
		if r.offers then
			for _,offer in r.offers do
				local f = row(110,true)
				label(f,16,6,475,36,offer.name.."   ·   день "..offer.from,20)
				label(f,16,42,472,56,("%s → %s   ·   %.1f мон./сут до зарплат\nМастер · Приёмщик · Отгрузка"):format(offer.raw,offer.goods,offer.day),16)
				button(f,489,35,158,"Купить · "..offer.cost,function() refresh("buy",r.key,offer.id) end,true)
			end
			continue
		end
		local f = row(r.near and 216 or 164,r.key==selected)
		label(f,16,6,633,34,("%s  ·  ур. %d     %s"):format(r.name,r.level,r.place),20)
		label(f,16,44,630,56,("%s → %s    ·    %s\n%d ящ.    ·    %.1f мон./сут    ·    Скупщик в 12:00, день %d"):format(
			r.raw,r.goods,r.phase,r.stock,r.income,r.nextSale),16)
		for i,job in r.posts do
			button(f,14+(i-1)*214,108,205,job.label.."\n"..(job.name or "+ Назначить"),function()
				post={id=job.id,title=r.name.." · "..job.label}
				refresh()
			end)
		end
		if r.near then
			if r.cost then button(f,14,162,205,"Улучшить · "..r.cost,function() refresh("upgrade",r.key,r.id) end,true) end
			if r.help then button(f,228,162,258,r.help,function() refresh("help",r.key,r.id) end) end
		end
	end
	if n==0 then label(row(100),18,0,620,100,"Зачисти остров и подойди к доске на ровной площадке.",18) end
end

refresh = function(verb,key,id)
	if busy then return end
	busy = true
	local ok,err = pcall(function()
		local data,msg = remote:InvokeServer(verb or "state",key,id)
		if not data then status.Text="Подожди загрузки и попробуй снова" return end
		if msg or not verb then
			status.Text=msg or ("Скупщик платит 85%% · До %d мон. на плот в сутки · Остаток ждёт следующего судна"):format(data.budget)
		end
		draw(data)
	end)
	if not ok then warn(err) status.Text="Не удалось обновить список" end
	busy = false
end

local function show(key)
	if _G.CloseSurvivors then _G.CloseSurvivors() end
	local size = workspace.CurrentCamera.ViewportSize
	scale.Scale = math.min(1,(size.X-26)/706,(size.Y-80)/536)
	selected,post,gui.Enabled = key,nil,true
	list.CanvasPosition=Vector2.zero
	refresh()
end
_G.OpenBusinesses = show
board.OnClientEvent:Connect(show)
task.spawn(function()
	while true do
		task.wait(4)
		if gui.Enabled and not post then refresh("state") end
	end
end)
