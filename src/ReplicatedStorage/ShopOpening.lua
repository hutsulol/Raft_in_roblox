-- Закрытие не погашает пак. Пример Studio не обращается к серверу.
local Input = game:GetService("UserInputService")
local C = require(script.Parent.ShopConfig)
local V = require(script.Parent.ShopVisuals)
local px = UDim2.fromOffset

return function(scene,w,h,pending,selectButton,finish)
	local mid = w/2
	local height = math.min(h-114,w*.52,388)
	local width = height*.69
	local y = 49
	for i=1,12 do
		local x0,y0 = mid+math.sin(i*2.4)*width, y+height*(.5+.45*math.cos(i*2.4))
		local dust = V.box(scene,x0,y0,3,3,"F3D387",nil,2)
		V.tween(dust,1.1+i*.09,{Position=px(x0,y0-20),BackgroundTransparency=1},Enum.EasingStyle.Sine,true,true)
	end
	local pack = V.box(scene,mid-width/2,y+65,width,height)
	pack.Rotation = -13
	if C.valid(C.images.body) then
		V.image(pack,0,height*.065,width,height*.935,C.images.body)
	else
		local foil = V.box(pack,0,height*.07,width,height*.93,"38273C","15111C",6,"D6AE51",2)
		V.image(foil,width*.2,height*.13,width*.6,width*.6,C.coin)
		V.text(foil,0,height*.6,width,36,"PIRATE",21,"FFDA59")
	end
	local strip = V.box(pack,0,0,width,height*.105)
	local pieces = {}
	local slice = width/16
	for i=1,16 do
		local part = V.box(strip,(i-1)*slice,0,slice+1,height*.105,"EDC769","946629")
		if C.valid(C.images.seal) then
			part.BackgroundTransparency = 1
			local img = V.image(part,0,0,slice+1,height*.105,C.images.seal)
			img.ScaleType = Enum.ScaleType.Stretch
			img.ImageRectOffset = Vector2.new(math.floor((i-1)*934/16),0)
			img.ImageRectSize = Vector2.new(math.ceil(934/16),164)
		end
		pieces[i] = part
	end
	local grip = V.box(pack,-9,-11,width+18,44,nil,nil,nil,nil,nil,true)
	local open = V.text(scene,mid-100,h-59,200,45,"OPEN",30,"FFE18C")
	local instruction = "Потяни верхний край пака вправо и вверх."
	if pending.token then instruction ..= " Купленный пак сохранится, если закрыть окно." end
	local hint = V.text(scene,12,h-24,w-24,20,instruction,12,"DACCA8")
	selectButton(grip)
	local enter = V.tween(pack,.85,{Position=px(mid-width/2,y),Rotation=0},Enum.EasingStyle.Back)
	local idle,drag,start,base,progress,started = nil,nil,nil,0,0,false
	enter.Completed:Once(function()
		if pack.Parent and not started and not drag then
			idle = V.tween(pack,1.4,{Position=px(mid-width/2,y-6),Rotation=2},Enum.EasingStyle.Sine,true,true)
		end
	end)
	local function reveal()
		if not scene.Parent then return end
		pack:Destroy()
		open:Destroy()
		hint:Destroy()
		local nextButton = V.box(scene,mid-119,h-56,238,44,"FFE49C","E2A945",12,"926427",2,true)
		local caption = V.text(nextButton,0,0,238,44,"",15,"38291A")
		local index,current,locked = 0,nil,false
		local function show()
			if locked then return end
			if current then
				local old = current
				V.tween(old,.36,{Position=px(mid-width/2,h+30),Rotation=-7}).Completed:Once(function() old:Destroy() end)
			end
			index += 1
			if index > #pending.cards then
				locked = true
				caption.Text = "Сохранение…"
				if not finish(pending.token) and scene.Parent then
					caption.Text = "Повторить"
					locked = false
				end
				return
			end
			local card = pending.cards[index]
			local def = C.cards[card.id]
			local panel = V.box(scene,mid-width/2+40,y+32,width,height,def.color,"141B32",15,"F6D779",3)
			current,locked = panel,true
			panel.ClipsDescendants, panel.Rotation = true,8
			V.rays(panel,width,height)
			V.text(panel,0,5,width,21,("Карточка %d из %d"):format(index,#pending.cards),12,"FFE5AD")
			local stage = V.box(panel,4,23,width-8,height*.62)
			if not V.model(stage,{id=card.id,kind=card.id=="Cannon" and "weapon" or nil}) then
				if C.valid(def.image) then V.image(stage,0,0,width-8,height*.62,def.image)
				else V.text(stage,0,0,width-8,height*.62,"✦",52,"FFE18C") end
			end
			V.text(panel,6,height*.715,width-12,height*.14,def.name,22)
			V.text(panel,0,height*.85,width,height*.13,"×"..card.amount,20,"FFE18C")
			V.tween(panel,.46,{Position=px(mid-width/2,y),Rotation=0},Enum.EasingStyle.Back)
			if def.color == C.groups[4].color then V.confetti(scene,Vector2.new(mid,y+height/2)) end
			caption.Text = index == #pending.cards and "Готово" or "Следующая карточка"
			task.delay(.45,function() locked = false end)
		end
		nextButton.Activated:Connect(show)
		show()
		selectButton(nextButton)
	end
	local function tear()
		if started then return end
		started, drag = true,nil
		enter:Cancel()
		if idle then idle:Cancel() end
		grip.Visible = false
		open.Text = ""
		V.tween(strip,.44,{Position=px(width*1.6,-height*.65),Rotation=69})
		task.delay(.23,function()
			if not pack.Parent then return end
			V.tween(pack,.46,{Position=px(mid-width/2,h+30),Rotation=-7}).Completed:Once(reveal)
		end)
	end
	grip.Activated:Connect(function(input)
		if input and input.KeyCode == Enum.KeyCode.ButtonA then tear() end
	end)
	grip.InputBegan:Connect(function(input)
		if started or drag then return end
		if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		drag,start,base = input,input.Position,progress
		enter:Cancel()
		if idle then idle:Cancel() end
	end)
	local move = Input.InputChanged:Connect(function(input)
		if not drag or started then return end
		if input ~= drag and not (drag.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then return end
		local d = input.Position-start
		progress = math.clamp(base+(d.X-math.min(0,d.Y)*.45)/width,0,1)
		for i, part in pieces do
			local peeled = math.max(progress-(i-1)/16,0)
			part.Position = px((i-1)*slice+width*peeled*.55,-width*peeled^.9*.8)
			part.Rotation = peeled > 0 and 58-peeled*12 or 0
		end
		grip.Position = px(-9,-11-height*progress*.08)
		pack.Rotation = progress*5
		if progress >= .98 then tear() end
	end)
	local up = Input.InputEnded:Connect(function(input)
		if input == drag then
			drag = nil
			if progress >= .955 then tear() end
		end
	end)
	scene.Destroying:Once(function() move:Disconnect() up:Disconnect() end)
end
