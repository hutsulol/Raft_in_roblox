local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local gear = RS:WaitForChild("OceanGear")
local hooks = require(gear:WaitForChild("HookStats"))
local request = gear.Trade
local raft = require(script.Parent.OceanBootstrap)
local deck = raft.OceanDeck
local cargo = require(gear.Cargo)
local bricks=require(RS:WaitForChild("Bricks"))
local smelting = require(RS:WaitForChild("Smelting"))

-- Only real backpack tools authorize casts. Cargo selection never grants items.
local function watch(p)
	local function bind(char)
		local hum = char:WaitForChild("Humanoid")
		local function sync()
			if p.Character ~= char then return end
			local tool = char:FindFirstChildOfClass("Tool")
			local alive = hum.Health > 0
			p:SetAttribute("HookEquipped", alive and tool ~= nil and hooks[tool.Name] ~= nil)
			if tool or not alive then p:SetAttribute("HeldCargo",nil) end
		end
		char.ChildAdded:Connect(sync)
		char.ChildRemoved:Connect(sync)
		hum.Died:Connect(sync)
		sync()
	end
	p.CharacterAdded:Connect(bind)
	if p.Character then task.spawn(bind,p.Character) end
end
Players.PlayerAdded:Connect(watch)
for _,p in Players:GetPlayers() do watch(p) end
request.OnServerEvent:Connect(function(p,action,kind)
	if action ~= "Hold" then return end
	if kind == false then p:SetAttribute("HeldCargo",nil) return end
	if type(kind) ~= "string" or kind == "Barrel" or not (cargo.types[kind] or smelting.recipes[kind] or bricks.isBrick(kind)) then return end
	local char=p.Character
	local hum=char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health<=0 or hum.Sit or char:FindFirstChildOfClass("Tool") then return end
	if _G.GetInventory and (_G.GetInventory(p)[kind] or 0)>0 then p:SetAttribute("HeldCargo",kind) end
end)

local mill=game:GetService("ServerStorage"):WaitForChild("TideMill"):Clone()
mill:SetAttribute("NoRaftWeld",true)
mill.ModelStreamingMode=Enum.ModelStreamingMode.Persistent
-- Centre of the stern tile. The hopper and coin chute face the deck along -Z.
local origin=CFrame.new(0,deck.Size.Y/2,10)*CFrame.Angles(0,math.pi,0)
mill:SetAttribute("DeckPose",origin)
local function mount(p,offset)
    p.CFrame=deck.CFrame*offset
    p.Massless=true
    p.CanTouch=false
    p.EnableFluidForces=false
    local weld=Instance.new("Weld")
    weld.Name="Mount"
    weld.Part0=deck
    weld.Part1=p
    weld.C0=offset
    p.Anchored=false
    weld.Parent=p
end
local center=mill.PrimaryPart.CFrame
for _,p in mill:GetChildren() do
    if p:IsA("BasePart") then mount(p,origin*center:ToObjectSpace(p.CFrame)) end
end

mill.Parent=raft
local function user(p)
    local char=p.Character
    local h=char and char:FindFirstChildOfClass("Humanoid")
    local r=char and char:FindFirstChild("HumanoidRootPart")
    if not r or not h or h.Health<=0 or h.Sit or raft:GetAttribute("Pilot")==p.UserId then return end
    return r
end
local function msg(p,s)
    if p.Parent==Players then request:FireClient(p,"Notice",s) end
end
local function prompt(parent,s,title,dist)
    local q=Instance.new("ProximityPrompt")
    q.KeyboardKeyCode=Enum.KeyCode.R
    q.GamepadKeyCode=Enum.KeyCode.ButtonX
    q.RequiresLineOfSight=false
    q.ActionText=s
    q.ObjectText=title
    q.HoldDuration=0
    q.MaxActivationDistance=dist
    q.Parent=parent
    return q
end
local att=Instance.new("Attachment")
att.Name="Intake"
-- Target the rim itself so a close, downward first-person view keeps the prompt in frame.
att.Position=Vector3.new(0,2.95,1.56)
att.Parent=mill.PrimaryPart
local press=prompt(att,"Загрузить сырьё","Пресс  ·  Монеты или глина",8.5)
press.UIOffset=Vector2.new(0,28)
-- The server owns both rewards and press timing.
local CoinDrop=require(gear.CoinDrop)

local ClayPress=require(gear:WaitForChild("ClayPress"))
local check=require(RS:WaitForChild("PlaceCheck"))
local watching=setmetatable({},{__mode="k"})
local function monitorClay(m)
    if m.Name~="PressedClay" or not m:IsA("Model") or not m.PrimaryPart or watching[m] then return end
    watching[m]=true
    -- Reconnect a saved deposit too. The clock continues during a reconnect.
    local remaining=(m:GetAttribute("PourStart") or 0)+ClayPress.duration-workspace:GetServerTimeNow()
    task.delay(math.clamp(remaining,0,ClayPress.duration+.5),function()
        if m.Parent~=raft then return end
        for _,p in m:GetChildren() do if p:IsA("BasePart") then p.Transparency=0 end end
        local handle=m.PrimaryPart
        local take=prompt(handle,"Забрать","Глина",7)
        take.Name="TakeClay"
        take.UIOffset=Vector2.new(0,-41)
        -- Keep R available for another load when a pile is in reach.
        take.KeyboardKeyCode=Enum.KeyCode.F
        take.GamepadKeyCode=Enum.KeyCode.ButtonY
        take.Triggered:Connect(function(player)
            local root=user(player)
            if not take.Enabled or m.Parent~=raft or not root or (root.Position-handle.Position).Magnitude>7.5 then return end
            if not _G.AddResourceToInventory or not _G.GetInventoryCapacity then return end
            if _G.GetInventoryCapacity(player,"Clay")<1 then
                msg(player,"Освободи место в рюкзаке для глины")
                return
            end
            take.Enabled=false
            if _G.AddResourceToInventory(player,"Clay",1,handle.Position)==1 then
                m:Destroy()
            else
                take.Enabled=true
            end
        end)
    end)
end
raft.ChildAdded:Connect(monitorClay)
for _,m in raft:GetChildren() do monitorClay(m) end

local function freeSpot()
    local m=ClayPress.model()
    local rot=m.PrimaryPart.CFrame.Rotation
    local tiles={}
    for _,tile in raft:GetChildren() do
        if tile.Name=="Raft_part" then table.insert(tiles,tile) end
    end
    local filter=RaycastParams.new()
    filter.FilterType=Enum.RaycastFilterType.Include
    filter.FilterDescendantsInstances=tiles
    filter.IgnoreWater=true
    for _,z in {3.32,4.84} do
        for _,x in {0,-1.76,1.76} do
            local spot=deck.CFrame*origin*CFrame.new(x,0,z)
            local up=spot.UpVector
            local board=workspace:Blockcast(spot+up*.64,Vector3.new(.45,.04,.45),-up*1.35,filter)
            if not board or board.Normal:Dot(up)<.7 then continue end
            local y=(board.Position-spot.Position):Dot(up)
            m:PivotTo((spot+up*(y+.225))*rot)
            if not check.blocked(m,raft) then return m end
        end
    end
    m:Destroy()
end
local function pour(m,started)
    m:SetAttribute("PourStart",started)
    for _,part in m:GetChildren() do
        local joint=Instance.new("WeldConstraint")
        joint.Part0,joint.Part1,joint.Parent=deck,part,part
        part.Anchored=false
    end
    m.Parent=raft
end
local PRESS_PAY = 3
local function cycle(p)
    local r=user(p)
    if not r or (att.WorldPosition-r.Position).Magnitude>9.25 or not press.Enabled then return end
    local kind=p:GetAttribute("HeldCargo")
    if not kind or not cargo.types[kind] or kind=="Barrel" or p.Character:FindFirstChildOfClass("Tool") then
        msg(p,"Выбери сырьё в рюкзаке")
        return
    end
    local clay=kind=="Compost"
    if not _G.RemoveResourceFromInventory or not _G.SendInventory or (not clay and not _G.AddPirate) then return end
    local output=clay and freeSpot()
    if clay and not output then
        msg(p,"Освободи место перед прессом")
        return
    end
    press.Enabled=false
    if _G.RemoveResourceFromInventory(p,kind,1)~=1 then
        if output then output:Destroy() end
        press.Enabled=true
        return
    end
    local started=workspace:GetServerTimeNow()+.48
    local seed=math.random(1,1000000000)
    local coins=PRESS_PAY
    if clay then
        pour(output,started)
    else
        if _G.RebirthExtra then coins+=_G.RebirthExtra(p,"trade",coins) end
        local lastExit=0
        for _,item in CoinDrop.plan(coins,seed) do lastExit=math.max(lastExit,item.release) end
        mill:SetAttribute("CloseAfter",lastExit+.105)
        _G.AddPirate(p,coins)
    end
    mill:SetAttribute("PressingClay",clay)
    mill:SetAttribute("Started",started)
    request:FireAllClients(if clay then "ClayDrop" else "CoinDrop",p.UserId,if clay then 1 else coins,started,seed,kind,1)
    task.delay(if clay then .48+ClayPress.duration else 3.35,function() press.Enabled=true end)
    if _G.OnQuestEvent then pcall(_G.OnQuestEvent,p,"press:cycle",1) end
    _G.SendInventory(p)
end
press.Triggered:Connect(cycle)
