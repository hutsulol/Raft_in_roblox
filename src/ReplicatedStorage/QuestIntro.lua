-- Compact upper-left quest announcement; tint is confined to its own card.
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Names = require(script.Parent:WaitForChild("ResourceNamesRu"))
local Intro = {}
local INK, GOLD = Color3.fromRGB(16, 23, 34), Color3.fromRGB(255, 210, 58)
local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local function round(o, radius)
	make("UICorner", {CornerRadius = UDim.new(0, radius)}, o)
end
local function text(parent, value, size, color)
	local o = make("TextLabel", {BackgroundTransparency = 1, Text = value,
		Font = Enum.Font.GothamBlack, TextSize = size, TextColor3 = color or Color3.new(1,1,1),
		Size = UDim2.fromScale(1,1)}, parent)
	make("UIStroke", {Color = Color3.new(), Thickness = size >= 24 and 2 or 1, Transparency = 0}, o)
	return o
end
local function upper(value)
	local chars = {}
	for _, c in utf8.codes(value) do
		if c >= 1072 and c <= 1103 then c -= 32 elseif c == 1105 then c = 1025 end
		table.insert(chars, utf8.char(c))
	end
	return string.upper(table.concat(chars))
end

function Intro.play(player, quest, finished)
	local stopped, closing = false, false
	local placement = require(script.Parent:WaitForChild("QuestHudPlacement"))
	local connections, tweens = {}, {}
	local playerGui = player:WaitForChild("PlayerGui")
	-- Both touch devices and crowded desktop windows use the same two-line toast.
	local phone = placement.useCompactIntro(playerGui,quest)
	local gui = make("ScreenGui", {Name = "QuestIntroduction", IgnoreGuiInset = false,
		ResetOnSpawn = false, DisplayOrder = 140}, playerGui)
	gui:SetAttribute("MobileQuestIntro",phone)
	gui:SetAttribute("MobileQuestToast",phone)
	print(string.format("[QuestIntro] mode=%s touch=%s keyboard=%s mouse=%s",
		phone and "compact-hotbar" or "desktop-left", tostring(UserInputService.TouchEnabled),
		tostring(UserInputService.KeyboardEnabled),tostring(UserInputService.MouseEnabled)))
	local backdrop
	local function tw(o, duration, props, style)
		local t = TweenService:Create(o, TweenInfo.new(duration, style or Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out), props)
		table.insert(tweens, t); t:Play()
	end
	local function later(delay, fn)
		task.delay(delay, function() if not stopped and not closing then fn() end end)
	end
	-- Browser reference: 340px composition, 26px title, 15px goals,
	-- 52x46 icon and 69px offset to reward text; no reward plate.
	local card = make("Frame", {Name="Announcement", BackgroundTransparency=1,
		Position=UDim2.fromOffset(18,20), Size=UDim2.new(1,-36,0,220)},gui)
	make("UISizeConstraint",{MaxSize=Vector2.new(340,400)},card)
	local panel = make("Frame", {Name="TitleTreatment", BackgroundTransparency=1,
		Position=UDim2.fromOffset(8,5),Size=UDim2.new(1,-16,1,-13)},card)
	local chapter=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,23)},panel)
	local star=text(chapter,"★",22,GOLD);star.Size=UDim2.fromOffset(21,23)
	local caption=text(chapter,"НОВОЕ ЗАДАНИЕ",13,GOLD)
	caption.Position=UDim2.fromOffset(29,0);caption.Size=UDim2.new(1,-29,0,23)
	caption.TextXAlignment=Enum.TextXAlignment.Left
	local titleGroup=make("Frame",{BackgroundTransparency=1,Position=UDim2.fromOffset(0,33),
		Size=UDim2.new(1,0,0,32)},panel)
	local heading=text(titleGroup,quest.title or quest.id,26)
	heading.TextXAlignment=Enum.TextXAlignment.Left
	heading.TextWrapped=true
	heading.AutomaticSize=Enum.AutomaticSize.Y
	local titleScale=make("UIScale",{Scale=0.96},titleGroup)
	local goals=make("Frame",{BackgroundTransparency=1,Position=UDim2.fromOffset(0,72),
		Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y},panel)
	local layout=make("UIListLayout",{Padding=UDim.new(0,3),SortOrder=Enum.SortOrder.LayoutOrder},goals)
	for i,obj in ipairs(quest.objectives or {}) do
		local row=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,23),
			AutomaticSize=Enum.AutomaticSize.Y,LayoutOrder=i},goals)
		local diamond=make("Frame",{Position=UDim2.fromOffset(1,8),Size=UDim2.fromOffset(8,8),
			Rotation=45,BackgroundColor3=GOLD,BorderSizePixel=0},row)
		make("UIStroke",{Color=Color3.new(),Thickness=1},diamond)
		local goal=text(row,obj.label or obj.eventType or "",15)
		goal.Position=UDim2.fromOffset(17,0);goal.Size=UDim2.new(1,-17,0,23)
		goal.TextWrapped=true;goal.AutomaticSize=Enum.AutomaticSize.Y
		goal.TextXAlignment=Enum.TextXAlignment.Left;goal.TextYAlignment=Enum.TextYAlignment.Top
		goal.LineHeight=1.5
	end
	local reward=make("Frame",{Name="Reward",BackgroundTransparency=1,
		Position=UDim2.fromOffset(0,135),Size=UDim2.new(1,0,0,52)},panel)
	local rw=quest.reward or {}
	local art=make("Frame",{BackgroundTransparency=1,Size=UDim2.fromOffset(59,48)},reward)
	local icon=make("ImageLabel",{BackgroundTransparency=1,AnchorPoint=Vector2.new(0.5,0.5),
		Position=UDim2.fromOffset(26,23),Size=UDim2.fromOffset(52,46),Image=rw.icon or "",
		Rotation=-18},art)
	local itemScale=make("UIScale",{Scale=0.4},icon)
	local quantity=text(art,"×"..tostring(rw.count or 0),18,GOLD)
	quantity.AnchorPoint=Vector2.new(1,1);quantity.Position=UDim2.new(1,2,1,2)
	quantity.Size=UDim2.fromOffset(40,24);quantity.TextXAlignment=Enum.TextXAlignment.Right
	quantity.ZIndex=3
	local rewardCaption=text(reward,"НАГРАДА",11,Color3.fromRGB(232,240,248))
	rewardCaption.Position=UDim2.fromOffset(69,0);rewardCaption.Size=UDim2.new(1,-69,0,18)
	rewardCaption.TextXAlignment=Enum.TextXAlignment.Left
	local rewardName=rw.label or (rw.name and Names(rw.name)) or "Награда"
	local value=text(reward,rewardName,17,GOLD)
	value.Position=UDim2.fromOffset(69,18);value.Size=UDim2.new(1,-69,0,25)
	value.TextXAlignment=Enum.TextXAlignment.Left
	if phone then
		-- Center the visible contents, rather than a fixed-width box with empty space.
		make("UIListLayout",{FillDirection=Enum.FillDirection.Horizontal,
			HorizontalAlignment=Enum.HorizontalAlignment.Center,VerticalAlignment=Enum.VerticalAlignment.Center,
			SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,8)},chapter)
		star.LayoutOrder=1
		caption.LayoutOrder=2;caption.Size=UDim2.fromOffset(0,23)
		caption.AutomaticSize=Enum.AutomaticSize.X
		caption.TextXAlignment=Enum.TextXAlignment.Center
		titleGroup.AnchorPoint=Vector2.new(0.5,0)
		titleGroup.Position=UDim2.new(0.5,0,0,33)
		heading.Text=upper(quest.title or quest.id)
		heading.TextXAlignment=Enum.TextXAlignment.Center
		heading.TextSize=30
		for _,row in ipairs(goals:GetChildren()) do
			if row:IsA("Frame") then
				for _,child in ipairs(row:GetChildren()) do
					if child:IsA("TextLabel") then
						child.Position=UDim2.fromOffset(0,0)
						child.Size=UDim2.new(1,0,0,23)
						child.TextXAlignment=Enum.TextXAlignment.Center
					elseif child:IsA("Frame") then child.Visible=false end
				end
			end
		end
		reward.AnchorPoint=Vector2.new(0.5,0)
		reward.Size=UDim2.new(1,0,0,68)
		rewardCaption.Position=UDim2.fromOffset(0,0)
		rewardCaption.Size=UDim2.new(1,0,0,18)
		rewardCaption.TextXAlignment=Enum.TextXAlignment.Center
		local rewardRow=make("Frame",{Name="CenteredReward",BackgroundTransparency=1,
			Position=UDim2.fromOffset(0,20),Size=UDim2.new(1,0,0,48)},reward)
		make("UIListLayout",{FillDirection=Enum.FillDirection.Horizontal,
			HorizontalAlignment=Enum.HorizontalAlignment.Center,VerticalAlignment=Enum.VerticalAlignment.Center,
			SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,6)},rewardRow)
		art.Parent=rewardRow;art.Size=UDim2.fromOffset(52,48);art.LayoutOrder=1
		quantity.Parent=rewardRow;quantity.LayoutOrder=2
		quantity.AnchorPoint=Vector2.zero;quantity.Size=UDim2.fromOffset(0,25)
		quantity.AutomaticSize=Enum.AutomaticSize.X
		quantity.TextXAlignment=Enum.TextXAlignment.Center
		value.Parent=rewardRow;value.LayoutOrder=3;value.Size=UDim2.fromOffset(0,25)
		value.AutomaticSize=Enum.AutomaticSize.X
		value.TextXAlignment=Enum.TextXAlignment.Center
	end
	local function arrange()
		local responsiveScale=card:FindFirstChild("QuestResponsiveScale")
		local factor=responsiveScale and responsiveScale.Scale or 1
		local titleHeight=math.max(32,heading.AbsoluteSize.Y/factor)
		if phone then
			goals.Visible=false
			reward.Visible=false
			card.Size=UDim2.new(card.Size.X.Scale,card.Size.X.Offset,0,28+titleHeight+13)
			return
		end
		local goalsY=28+titleHeight+12
		goals.Position=UDim2.fromOffset(0,goalsY)
		local rewardY=goalsY+layout.AbsoluteContentSize.Y/factor+14
		reward.Position=UDim2.new(phone and 0.5 or 0,0,0,rewardY)
		reward.Visible=quest.reward ~= nil
		card.Size=UDim2.new(card.Size.X.Scale,card.Size.X.Offset,0,rewardY+(reward.Visible and 65 or 0))
	end
	table.insert(connections,layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(arrange))
	table.insert(connections,heading:GetPropertyChangedSignal("AbsoluteSize"):Connect(arrange))
	task.defer(arrange)
	placement.bind(card,playerGui,340)
	local skip=make("TextButton",{Name="Skip",AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-4,0,4),
		Size=UDim2.fromOffset(28,28),BackgroundTransparency=1,Text="×",
		Font=Enum.Font.GothamBold,TextSize=18,TextColor3=Color3.fromRGB(185,204,208)},card)
	if phone then
		skip.Visible=false
	end
	-- Fade stages individually, preserving real background alpha (no CanvasGroup).
	local original={}
	local function alpha(group,a)
		local nodes=group:GetDescendants();table.insert(nodes,group)
		for _,o in ipairs(nodes) do
			local props=original[o]
			if not props then
				props={}
				if o:IsA("GuiObject") then props.BackgroundTransparency=o.BackgroundTransparency end
				if o:IsA("TextLabel") then props.TextTransparency=o.TextTransparency end
				if o:IsA("ImageLabel") then props.ImageTransparency=o.ImageTransparency end
				if o:IsA("UIStroke") then props.Transparency=o.Transparency end
				original[o]=props
			end
			for k,v in pairs(props) do o[k]=v+(1-v)*a end
		end
	end
	local function reveal(group,duration)
		for o,props in pairs(original) do
			if o==group or o:IsDescendantOf(group) then tw(o,duration,props) end
		end
	end
	for _,group in ipairs({chapter,titleGroup,goals,reward}) do alpha(group,1) end
	local Sfx=require(script.Parent:WaitForChild("QuestSounds"))
	Sfx.play("Quest_New")
	reveal(chapter,0.28)
	later(0.12,function()
		reveal(titleGroup,0.35);tw(titleGroup,0.4,{Position=UDim2.new(phone and 0.5 or 0,0,0,28)})
		tw(titleScale,0.3,{Scale=1.025})
		later(0.3,function() tw(titleScale,0.22,{Scale=1}) end)
	end)
	later(0.35,function() reveal(goals,0.3) end)
	later(0.55,function()
		if phone or not quest.reward then return end
		reveal(reward,0.35);tw(itemScale,0.3,{Scale=1.15});tw(icon,0.3,{Rotation=4})
		-- «поп» ровно в момент отскока: иконка дошла до 1.15 и пружинит обратно
		later(0.3,function() Sfx.play("Quest_RewardPop");tw(itemScale,0.25,{Scale=1});tw(icon,0.25,{Rotation=0}) end)
	end)
	local function cleanup()
		if stopped then return end
		stopped=true
		for _,c in ipairs(connections) do c:Disconnect() end
		for _,t in ipairs(tweens) do t:Cancel() end
		gui:Destroy()
		if backdrop then backdrop:Destroy() end
	end
	local function finish(retry)
		cleanup()
		if finished then finished(retry) end
	end
	--[[ ⚠️ ПОВТОР ЗАСТАВКИ — ТОЛЬКО ЕСЛИ ЕЁ ПЕРЕБИЛИ В САМОМ НАЧАЛЕ.
	     Диалог или раскрытие награды, вылезшие поверх, обрывали заставку, и она
	     запускалась целиком заново — игрок видел «Новое задание» дважды
	     (владелец: «квест даётся два раза»). Если заставку уже успели увидеть,
	     её не повторяем: трекер и так показывает квест. ]]
	local introStartedAt=os.clock()
	local RETRY_WINDOW=0.6
	local function interrupted()
		finish(os.clock()-introStartedAt<RETRY_WINDOW)
	end
	table.insert(connections,RunService.Heartbeat:Connect(function()
		if placement.dialogueActive(playerGui) then interrupted();return end
		local camera=workspace.CurrentCamera
		if not camera or camera.CameraType==Enum.CameraType.Scriptable
			or workspace:GetAttribute("PoisonCoveCutscenePlaying") or _G.CutsceneScreenGui then finish(false);return end
		if playerGui:GetAttribute("RewardRevealBusy") then interrupted() end
	end))
	local function close()
		if stopped or closing then return end
		closing=true
		for _,t in ipairs(tweens) do t:Cancel() end
		if backdrop then
			for _,o in ipairs(backdrop:GetDescendants()) do
				if o:IsA("GuiObject") then tw(o,0.35,{BackgroundTransparency=1}) end
			end
		end
		for _,o in ipairs(gui:GetDescendants()) do
			if o:IsA("GuiObject") then tw(o,0.35,{BackgroundTransparency=1}) end
			if o:IsA("TextLabel") or o:IsA("TextButton") then tw(o,0.35,{TextTransparency=1}) end
			if o:IsA("ImageLabel") then tw(o,0.35,{ImageTransparency=1}) end
			if o:IsA("UIStroke") then tw(o,0.35,{Transparency=1}) end
		end
		task.delay(0.36,function() if not stopped then finish(false) end end)
	end
	table.insert(connections,skip.Activated:Connect(close))
	table.insert(connections,UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode==Enum.KeyCode.Escape or input.KeyCode==Enum.KeyCode.ButtonB then close() end
	end))
	later(5,close)
	return cleanup,gui
end
return Intro
