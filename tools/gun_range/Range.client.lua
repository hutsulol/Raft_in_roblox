local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
if not Run:IsStudio() then return end
local player=game:GetService("Players").LocalPlayer
local Guns=require(RS:WaitForChild("GunDefs"))
local Mount=require(RS:WaitForChild("GunMount"))
local aim=require(script.Parent:WaitForChild("CannonMountView"))
local command=RS:WaitForChild("RangeCommand")
local raft=workspace:WaitForChild("Raft")
local auto=workspace:GetAttribute("AutoTest")==true
local gui=player:WaitForChild("PlayerGui")
local roll=script.Parent:WaitForChild("RewardRoll")
roll:SetAttribute("AutoKeep",auto)
gui:WaitForChild("RewardRoll")
while not RS:GetAttribute("RangeReady") do task.wait() end
local gun,firing
local offsets={center=Vector3.new(0,.5,0),occupied=Vector3.new(20,.5,-10),edge=Vector3.new(0,.5,-10)}

if auto then
	command.OnClientEvent:Connect(function(action,arg)
		if offsets[action] then
			local offset=raft.PrimaryPart.CFrame:ToObjectSpace(CFrame.new(offsets[action]))
			RS.CupAction:FireServer("placeBuilding",arg,offset,0)
		elseif action=="check" then
			local deadline=os.clock()+4
			repeat
				for _,m in raft:GetChildren() do
					if m:GetAttribute("GunId")==arg and m.PrimaryPart and m:FindFirstChild("GunAxis") then
						command:FireServer("replicated",arg)
						return
					end
				end
				task.wait()
			until os.clock()>deadline
		elseif action=="aim" or action=="fire" then
			gun,firing=arg,action=="fire"
		elseif action=="leave" then
			gun=nil
			RS.CannonControl:FireServer("gunExit")
		elseif action=="pickup" then
			RS.CupAction:FireServer("pickupWeapon",arg)
		end
	end)
	-- Двигаем прицел, а отправку углов и камеру оставляем штатному CannonMountView.
	Run.RenderStepped:Connect(function()
		if not gun or not gun.PrimaryPart then return end
		local d=Guns.byId[gun:GetAttribute("GunId")]
		local root=gun.PrimaryPart.CFrame
		local dest=workspace.BoatA.PrimaryPart.Position+Vector3.yAxis
		if d.effect=="aa" then dest=Vector3.new(0,9,-40) end
		local yaw,pitch=0,d.rest and 82 or 0
		for _=1,4 do
			local origin=Mount.pose(root,d,yaw,pitch)
			local delta=root:VectorToObjectSpace(dest-origin)
			yaw=math.deg(math.atan2(-delta.X,-delta.Z))
			local x=Vector3.new(delta.X,0,delta.Z).Magnitude
			pitch=Guns.pitch(d.speed,d.gravity,x,delta.Y,d.rest~=nil) or pitch
		end
		aim(yaw,pitch,firing)
	end)
else
	local screen=Instance.new("ScreenGui")
	screen.Name,screen.ResetOnSpawn,screen.Parent="Полигон",false,gui
	local list=Instance.new("ScrollingFrame")
	list.Position,list.Size=UDim2.fromScale(.015,.22),UDim2.new(0,176,.65,0)
	list.BackgroundColor3,list.BorderSizePixel=Color3.fromHex("102338"),0
	list.CanvasSize,list.AutomaticCanvasSize,list.ScrollBarThickness=UDim2.new(),Enum.AutomaticSize.Y,4
	list.Parent=screen
	local layout=Instance.new("UIListLayout")
	layout.SortOrder,layout.Padding,layout.Parent=Enum.SortOrder.LayoutOrder,UDim.new(0,2),list
	local function button(title,id,i)
		local b=Instance.new("TextButton")
		b.Size,b.LayoutOrder,b.BorderSizePixel=UDim2.new(1,-5,0,32),i,0
		b.BackgroundColor3=Color3.fromHex(id and "214560" or "d77430")
		b.TextColor3,b.Font,b.TextSize=Color3.new(1,1,1),Enum.Font.GothamBold,14
		b.Text,b.Parent=title,list
		b.Activated:Connect(function()
			command:FireServer(id and "give" or "roll",id)
		end)
	end
	button("Крутить рулетку",nil,0)
	for i,id in Guns.order do
		if not Guns.byId[id].receiptOnly then button(Guns.byId[id].title,id,i) end
	end
	local title=Instance.new("TextLabel")
	title.LayoutOrder,title.Text,title.Size=100,"Испытания · отдельно",UDim2.new(1,-5,0,38)
	title.BackgroundColor3,title.TextColor3,title.Font=Color3.fromHex("102338"),Color3.fromHex("FFDC68"),Enum.Font.GothamBold
	title.Parent=list
	for i,id in Guns.defense.paid do button(Guns.byId[id].title,id,100+i) end
	player:GetAttributeChangedSignal("OnTurret"):Connect(function()
		screen.Enabled=not player:GetAttribute("OnTurret")
	end)
end
command:FireServer("ready")
