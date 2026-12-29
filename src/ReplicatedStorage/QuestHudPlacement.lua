-- One placement rule for announcements and trackers, in safe-area coordinates.
local Layout = {}
local function visible(object, playerGui)
	local current=object
	while current and current~=playerGui do
		if current:IsA("GuiObject") and not current.Visible then return false end
		if current:IsA("ScreenGui") and not current.Enabled then return false end
		current=current.Parent
	end
	return current==playerGui
end
function Layout.dialogueActive(playerGui)
	local gui=playerGui:FindFirstChild("DialogueGui")
	local column=gui and gui:FindFirstChild("Column")
	return column~=nil and visible(column,playerGui)
end
local bottomHints={"CupHint","CupActions","GrillFoodHint","PlanterHint","CanisterStatus"}
function Layout.hintRects(playerGui,origin)
	local rects={}
	for _,object in ipairs(require(script.Parent:WaitForChild("HudDock")).getHintObjects()) do
		if visible(object,playerGui) then
			local p,s=object.AbsolutePosition-origin,object.AbsoluteSize
			if s.X>0 and s.Y>0 then table.insert(rects,{x=p.X,y=p.Y,w=s.X,h=s.Y}) end
		end
	end
	for _,name in ipairs(bottomHints) do
		local gui=playerGui:FindFirstChild(name)
		if gui and gui.Enabled then
			for _,object in ipairs(gui:GetDescendants()) do
				if object:IsA("GuiObject") and visible(object,playerGui) then
					local p,s=object.AbsolutePosition-origin,object.AbsoluteSize
					if s.X>0 and s.Y>0 then table.insert(rects,{x=p.X,y=p.Y,w=s.X,h=s.Y}) end
				end
			end
		end
	end
	return rects
end
-- Quest presentation follows touch-device capability, not the last input.
-- Studio phone emulation exposes touch, keyboard and mouse simultaneously;
-- accessories must not turn a phone's fullscreen announcement into a sidebar.
function Layout.isMobileInput(touch, keyboard, mouse, lastTouch)
	return touch
end
function Layout.isMobile()
	local input=game:GetService("UserInputService")
	return Layout.isMobileInput(input.TouchEnabled,input.KeyboardEnabled,input.MouseEnabled,
		input:GetLastInputType()==Enum.UserInputType.Touch)
end
-- Choose the complete announcement only when it fits above the actual menu.
-- The estimate includes wrapped titles/objectives, rather than a device-width cutoff.
function Layout.useCompactIntro(playerGui, quest)
	if Layout.isMobile() then return true end
	local camera=workspace.CurrentCamera
	local viewport=camera and camera.ViewportSize or Vector2.new(1280,720)
	local inset=game:GetService("GuiService"):GetGuiInset()
	local available=viewport.Y-inset.Y-16
	for _,pair in ipairs({{"QuestEntryGui","QuestButton"},{"ShopButtonGui","ShopButton"}}) do
		local gui=playerGui:FindFirstChild(pair[1])
		local button=gui and gui:FindFirstChild(pair[2],true)
		if button and button.Visible and gui.Enabled then
			available=math.min(available,button.AbsolutePosition.Y-inset.Y-20)
		end
	end
	local textService=game:GetService("TextService")
	local width=math.min(324,viewport.X-44)
	if width<240 then return true end
	local title=textService:GetTextSize(quest.title or quest.id or "",26,Enum.Font.GothamBlack,Vector2.new(width,10000))
	local needed=28+math.max(32,title.Y)+12+14+65
	for _,objective in ipairs(quest.objectives or {}) do
		local size=textService:GetTextSize(objective.label or objective.eventType or "",15,Enum.Font.GothamBlack,Vector2.new(width-17,10000))
		needed+=math.max(23,size.Y*1.5)+3
	end
	return needed>available
end
local function overlaps(x,y,w,h,r)
	return x < r.x+r.w+12 and x+w+12 > r.x and y < r.y+r.h+12 and y+h+12 > r.y
end
function Layout.solve(w,h,bw,bh,phone,obstacles,isIntro)
	local scale = phone and (h < 300 and 0.75 or 0.9) or 1
	scale = math.min(scale, math.max(0.75,(h-24)/math.max(bh,1)))
	local width = math.min(bw,math.max(1,(w-28)/scale))
	local rw,rh=width*scale,bh*scale
	if isIntro and phone then
		return (w-rw)/2,math.max(0,(h-rh)/2),width,scale
	end
	local candidates={{14,0}}
	for _,r in ipairs(obstacles) do
		if r.x>14 then table.insert(candidates,{14,r.y+r.h+14}) end
	end
	for _,p in ipairs(candidates) do
		local x,y=math.max(0,p[1]),p[2]
		local clear=y+rh <= h-12
		for _,r in ipairs(obstacles) do if overlaps(x,y,rw,rh,r) then clear=false end end
		if clear then return x,y,width,scale end
	end
	-- Keep the quest on the left. First remove excess scale, not readability.
	for _,compact in ipairs({0.9,0.8,0.75}) do
		if compact < scale then
			local clear=bh*compact<=h-12
			for _,r in ipairs(obstacles) do
				if overlaps(14,0,width*compact,bh*compact,r) then clear=false end
			end
			if clear then return 14,0,width,compact end
		end
	end
	if isIntro then
		return 14,0,width,math.min(scale,0.8)
	end
	-- Persistent tracker never jumps across the screen.
	return 14,0,width,math.min(scale,0.8)
end
function Layout.bind(root,playerGui,baseWidth,onLayout)
	local RunService=game:GetService("RunService")
	local UIS=game:GetService("UserInputService")
	local screen=root:FindFirstAncestorOfClass("ScreenGui")
	local dock=screen.Name=="QuestTrackerGui" and require(script.Parent.HudScale)
	local probe=Instance.new("Frame")
	probe.Name="QuestSafeArea";probe.Size=UDim2.fromScale(1,1)
	probe.BackgroundTransparency=1;probe.Parent=screen
	local scale=Instance.new("UIScale");scale.Name="QuestResponsiveScale";scale.Parent=root
	local elapsed=0
	local function update()
		local area,origin=probe.AbsoluteSize,probe.AbsolutePosition
		if area.X<1 or area.Y<1 then return end
		local obstacles={}
		local right,top=0,area.Y
		for _,pair in ipairs({{"QuestEntryGui","QuestButton"},{"ShopButtonGui","ShopButton"}}) do
			local gui=playerGui:FindFirstChild(pair[1])
			local button=gui and gui:FindFirstChild(pair[2],true)
			if button and button.Visible and gui.Enabled then
				local p,s=button.AbsolutePosition-origin,button.AbsoluteSize
				right=math.max(right,p.X+s.X);top=math.min(top,p.Y-8)
			end
		end
		if right>0 then table.insert(obstacles,{x=0,y=top,w=right+4,h=area.Y-top}) end
		local clock=playerGui:FindFirstChild("DayCounterUI")
		local day=clock and clock:FindFirstChild("DayNight")
		if day and day.Visible and clock.Enabled then
			local p,s=day.AbsolutePosition-origin,day.AbsoluteSize
			table.insert(obstacles,{x=p.X,y=p.Y,w=s.X,h=s.Y+32})
		end
		local phone=screen:GetAttribute("MobileQuestIntro")
		if phone==nil then phone=Layout.isMobile() end
		local x,y,width,factor=Layout.solve(area.X,area.Y,baseWidth,root.Size.Y.Offset,phone,obstacles,screen.Name=="QuestIntroduction")
		if dock and dock.topLayout then
			local t = if dock.phoneLayout then dock.phoneLayout.phone(area.X, area.Y, game:GetService("Players").LocalPlayer:GetAttribute("RaftBar")).quest
				else dock.topLayout.content(area.X, phone).tracker
			x,y,width,factor=t.x,t.y,baseWidth,t.scale
		end
		if phone and screen:GetAttribute("MobileQuestToast") then
			local hotbarGui=playerGui:FindFirstChild("HotbarGui")
			local bar=hotbarGui and hotbarGui:FindFirstChild("Hotbar")
			local centerX,top=area.X/2,area.Y-80
			if bar and bar.Visible and hotbarGui.Enabled then
				local p,s=bar.AbsolutePosition-origin,bar.AbsoluteSize
				centerX=p.X+s.X/2;top=p.Y-(bar:GetAttribute("StatusHeight") or 0)
			end
			x=math.clamp(centerX-width*factor/2,0,math.max(0,area.X-width*factor))
			y=math.max(0,top-root.Size.Y.Offset*factor-12)
			local hints=Layout.hintRects(playerGui,origin)
			table.sort(hints,function(a,b) return a.y>b.y end)
			for _,r in ipairs(hints) do
				if overlaps(x,y,width*factor,root.Size.Y.Offset*factor,r) then
					y=math.max(0,r.y-root.Size.Y.Offset*factor-12)
				end
			end
		end
		scale.Scale=factor
		root.Size=UDim2.fromOffset(width,root.Size.Y.Offset)
		local pos=UDim2.fromOffset(x,y)
		if dock then dock.placeDock(root,pos) else root.Position=pos end
		screen:SetAttribute("TrackerX",x);screen:SetAttribute("TrackerY",y)
		screen:SetAttribute("TrackerHeight",root.Size.Y.Offset*factor+8)
		if onLayout then onLayout(x,y,factor) end
	end
	local heartbeat=RunService.Heartbeat:Connect(function(dt)
		elapsed+=dt
		if elapsed>=0.15 then elapsed=0;update() end
	end)
	local cleanup
	cleanup=root.Destroying:Connect(function() heartbeat:Disconnect();cleanup:Disconnect();probe:Destroy() end)
	update()
	return update
end
return Layout
