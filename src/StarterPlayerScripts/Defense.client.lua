local RS=game:GetService("ReplicatedStorage")
local D=require(RS:WaitForChild("DefenseDefs"))
if not D.enabled then return end
local me=game:GetService("Players").LocalPlayer
local UI=require(RS:WaitForChild("DefenseLayout"))
local preview=require(script.Parent.DefensePreview)
local request=RS:WaitForChild("Defense")
local fleet=RS:WaitForChild("AllyBoats")
local gui=Instance.new("ScreenGui")
gui.Name,gui.DisplayOrder,gui.ResetOnSpawn="Defense",32,false
gui.ZIndexBehavior,gui.ScreenInsets=Enum.ZIndexBehavior.Sibling,Enum.ScreenInsets.DeviceSafeInsets
gui.Parent=me:WaitForChild("PlayerGui")
local colors={
	window={"56AAEC","377CCB","1C5493"},sea={"2F99D2","237CBA","165895"},navy={"1F508C","184577"},
	blue={"3E8BD7","2968B3","164982"},chosen={"69B7F4","408DDD","FFDB58"},gold={"FFDC68","F5B636","AC731D"},
	teal={"10494E","27A899","19587D"},green={"68DF75","27BC59","188742"},red={"FF816E","E34537","B33228"},
	deck={"E6A153","D6883F","80421A"},line={"AE612C"},disc={"254976"},wood={"95552C"},
	bed={"13476F"},label={"183D6B"},alert={"FF5940","FF4D37","FFFFFF"}}
local glyph={q_raft="▤",r_hammer="⚒",q_person="♟",q_cannoni="●",q_chest="▣",q_cagei="▥",q_tenti="⌂",
	q_patrol="↻",q_spiti="➤"}
local session,state,root,scroll,scale,busy,noticeUntil
local view={}
local function resize()
	if scale then scale.Scale=UI.scale(gui.AbsoluteSize.X,gui.AbsoluteSize.Y) end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
local function close()
	session=nil
	if root then root:Destroy() root,scale,scroll=nil,nil,nil end
end
local click
local function draw(n,parent)
	if n.art then
		local id=n.art:sub(3)
		if n.art:sub(1,2)=="g_" then return preview(parent,n.x,n.y,n.w,n.h,id) end
		if n.art:sub(1,2)=="b_" then return preview(parent,n.x,n.y,n.w,n.h,id,state.boats[id] or {guns={}}) end
		local portrait=n.art:match("^s%d_%d$")
		local icons=RS:FindFirstChild(portrait and "StarCrewIcons" or "DefenseIcons")
		local icon=icons and icons:FindFirstChild(n.art)
		if icon and icon:IsA("ImageLabel") then
			local image=icon:Clone()
			if portrait then image.ScaleType=Enum.ScaleType.Fit end
			image.Size,image.Position,image.Parent=UDim2.fromOffset(n.w,n.h),UDim2.fromOffset(n.x,n.y),parent
			return image
		end
		n.text,n.color,n.size=glyph[n.art] or (portrait and "♟" or "★"),"FFF1BF",26
	end
	local o=Instance.new(n.action and "TextButton" or n.text and "TextLabel" or n.scroll and "ScrollingFrame" or "Frame")
	o.Position,o.Size=UDim2.fromOffset(n.x,n.y),UDim2.fromOffset(n.w,n.h)
	o.BackgroundTransparency,o.BorderSizePixel=1,0
	local c=colors[n.style]
	if c then
		o.BackgroundTransparency,o.BackgroundColor3=0,Color3.fromHex(c[1])
		Instance.new("UICorner",o).CornerRadius=UDim.new(0,(n.style=="disc" or n.style=="alert") and 40 or 10)
		if c[2] then
			o.BackgroundColor3=Color3.new(1,1,1)
			local gradient=Instance.new("UIGradient",o)
			gradient.Rotation,gradient.Color=90,ColorSequence.new(Color3.fromHex(c[1]),Color3.fromHex(c[2]))
		end
		if n.ring or c[3] then
			local stroke=Instance.new("UIStroke",o)
			stroke.ApplyStrokeMode,stroke.Color,stroke.Thickness=Enum.ApplyStrokeMode.Border,Color3.fromHex(n.ring or c[3]),n.ring and 3 or 2
		end
	end
	if n.action then
		o.Text=""
		o.Activated:Connect(function() click(n.action) end)
	elseif n.text then
		o.Text,o.TextColor3,o.Font=n.text,Color3.fromHex(n.color),Enum.Font.GothamBold
		o.TextScaled,o.TextWrapped=true,true
		local size=Instance.new("UITextSizeConstraint",o)
		size.MinTextSize,size.MaxTextSize=12,n.size
		if n.left then o.TextXAlignment=Enum.TextXAlignment.Left end
	elseif n.scroll then
		scroll=o
		o.Name,o.ScrollBarThickness=n.scroll,4
		o.CanvasSize,o.ScrollingDirection=UDim2.fromOffset(0,n.canvas),Enum.ScrollingDirection.Y
	end
	o.Parent=parent
	for _,child in n.children do draw(child,o) end
	return o
end
local function render()
	if not state or not session then return end
	local last,pos=scroll and scroll.Name,scroll and scroll.CanvasPosition
	if root then root:Destroy() end
	scroll=nil
	root=draw(UI.build(state,view),gui)
	root.AnchorPoint,root.Position=Vector2.new(.5,.5),UDim2.fromScale(.5,.5)
	scale=Instance.new("UIScale",root)
	resize()
	if scroll and scroll.Name==last then scroll.CanvasPosition=pos end
end
local function refresh(cmd,a,b,c)
	if busy or not session then return end
	local token=session
	busy=true
	local ok,nextState=pcall(request.InvokeServer,request,cmd,state and state.revision or 0,a,b or nil,c)
	busy=false
	if token~=session then return end
	if not ok or not nextState then
		if cmd=="state" then close() else view.notice="Обновите выбор" noticeUntil=os.clock()+2 render() end
		return
	end
	nextState.out={}
	for id in nextState.boats do nextState.out[id]=fleet:GetAttribute(id.."Out")==true end
	local old=state
	state=nextState
	if cmd~="state" then
		view.notice=state.ok and "Готово" or "Проверьте запасы и швартовку"
		noticeUntil=os.clock()+2
		if state.ok then
			if cmd=="place" then view.sel=a end
			view.view=nil
		end
	elseif view.notice and os.clock()>noticeUntil then view.notice=nil
	elseif old and old.revision==state.revision and old.day==state.day then
		local function same(x,y)
			for k,v in x do
				if type(v)=="table" then
					if type(y[k])~="table" or not same(v,y[k]) then return false end
				elseif v~=y[k] then return false end
			end
			for k in y do if x[k]==nil then return false end end
			return true
		end
		if same(old.data,state.data) and same(old.boats,state.boats) and same(old.out,state.out)
			and same(old.roster,state.roster) and same(old.inv,state.inv) then return end
	end
	render()
end
local pages={paid=true,store=true,side=true,orders=true,ammo=true,hire=true,guns=true,fleet=true,upgradeInfo=true,queue=true}
click=function(action)
	local k,a,b,c=table.unpack(action)
	if k=="close" then close() return end
	if k=="tab" then view.tab,view.view=a,nil
	elseif k=="back" then view.view=nil
	elseif k=="select" then view.sel,view.view=a,nil
	elseif k=="crewPick" then
		view.view,view.arg="crew",a
		-- После прямого назначения оставить в фокусе именно эту пушку.
		view.sel=a:match("^raft/(g%d+)$") or view.sel
	elseif pages[k] then view.view,view.arg=k,a
	elseif k=="category" then
		view.tab,view.kind,view.id,view.view=2,a,b or (a=="boat" and "OpenBoat" or a=="gun" and "Cannon" or nil),nil
	elseif k=="item" then view.id,view.view=a,nil
	elseif not state.owner then return
	elseif k=="launch" or k=="stars" then fleet:FireServer(k=="launch" and "Вывести" or "Улучшить",a) return
	else refresh(k,a,b,c) return end
	render()
end

-- Сервер открывает окно только после срабатывания подсказки внутри арсенала.
RS:WaitForChild("OpenDefense").OnClientEvent:Connect(function()
	if session or busy then return end
	session,state,view={},nil,{tab=1,kind="gun",id="Cannon"}
	refresh("state")
end)
while gui.Parent do
	task.wait(1)
	if session then refresh("state") end
end
