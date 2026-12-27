local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
if require(RS:WaitForChild("BuildInfo")).isLobby() then return end
local gear=RS:WaitForChild("OceanGear")
local trade=gear:WaitForChild("Trade")
local hooks=require(gear:WaitForChild("HookStats"))
local scatter=require(script.Parent:WaitForChild("ReefDeposits"))
local rng=Random.new()

local function mount(island)
    if not island:IsA("Model") or not (island:GetAttribute("MapIsland") or island:FindFirstChild("Vegetation")) then return end
    task.defer(function()
        local water=workspace:GetAttribute("WaterY")
        if island.Parent==workspace and water then scatter(island,water,rng) end
    end)
end
while not workspace:GetAttribute("WaterY") do workspace:GetAttributeChangedSignal("WaterY"):Wait() end
workspace.ChildAdded:Connect(mount)
for _,island in workspace:GetChildren() do mount(island) end

local wear=script.Parent:WaitForChild("ToolDurabilitySystem"):WaitForChild("HookLandedCatch")
local active,reserved,throttle={},{},{}
local function reachable(player,node,tool)
    local ch=player.Character
    local h=ch and ch:FindFirstChildOfClass("Humanoid")
    local root=ch and ch:FindFirstChild("HumanoidRootPart")
    local head=ch and ch:FindFirstChild("Head")
    if not root or not head or not h or h.Health<=0 or h.Sit or player:GetAttribute("PickingKelp") then return false end
    if not tool or tool.Parent~=ch or not hooks[tool.Name] or not player:GetAttribute("HookEquipped") then return false end
    if not node:IsDescendantOf(workspace) or not node:HasTag("ReefDeposit") or not node:GetAttribute("ReefYield") then return false end
    local water=workspace:GetAttribute("WaterY")
    if root.Position.Y>water or node.Position.Y>=water or (root.Position-node.Position).Magnitude>6.25 then return false end
    local lines=workspace:FindFirstChild("FishingLines")
    if lines and lines:FindFirstChild(tostring(player.UserId)) then return false end
    local ray=RaycastParams.new()
    ray.IgnoreWater=true
    ray.RespectCanCollide=true
    ray.FilterDescendantsInstances={ch}
    local point=node.Position+node.CFrame.UpVector*.22
    return not workspace:Raycast(head.Position,point-head.Position,ray)
end
local function room(player,node)
    if not _G.AddResourceToInventory or not _G.GetInventoryCapacity then return false end
    if _G.GetInventoryCapacity(player,node:GetAttribute("ReefYield"))>=1 then return true end
    trade:FireClient(player,"Notice","В рюкзаке нет свободного места")
    return false
end

local function finish(player,claim,complete)
    active[player]=nil
    local node=claim.node
    reserved[node]=nil
    player:SetAttribute("ReefMining",nil)
    local won=false
    if complete and room(player,node) then
        won=_G.AddResourceToInventory(player,node:GetAttribute("ReefYield"),1,node.Position)==1
    end
    trade:FireAllClients("ReefEnd",player,claim.start,won)
    if won then
        node:Destroy()
        wear:Fire(claim.tool)
    end
end

trade.OnServerEvent:Connect(function(player,action,node)
    if action=="ReefStop" then
        local claim=active[player]
        if claim and claim.node==node then finish(player,claim,false) end
        return
    end
    if action~="ReefMine" or active[player] or typeof(node)~="Instance" or not node:IsA("BasePart") then return end
    local now=workspace:GetServerTimeNow()
    if now<(throttle[player] or 0) then return end
    throttle[player]=now+.2
    local tool=player.Character and player.Character:FindFirstChildOfClass("Tool")
    if reserved[node] or not reachable(player,node,tool) or not room(player,node) then
        trade:FireClient(player,"ReefDenied",node)
        return
    end
    local spec=hooks[tool.Name]
    local start=now+.06
    local claim={node=node,tool=tool,start=start,deadline=start+spec.mineTime}
    reserved[node],active[player]=player,claim
    player:SetAttribute("ReefMining",true)
    trade:FireAllClients("ReefBegin",player,start,node,tool.Name)
end)
Players.PlayerRemoving:Connect(function(player)
    if active[player] then finish(player,active[player],false) end
    throttle[player]=nil
end)
local nextCheck=0
Run.Heartbeat:Connect(function()
    if not next(active) then return end
    local now=workspace:GetServerTimeNow()
    if now<nextCheck then return end
    nextCheck=now+.045
    for player,c in active do
        if not reachable(player,c.node,c.tool) then finish(player,c,false)
        elseif now>=c.deadline then finish(player,c,true) end
    end
end)
