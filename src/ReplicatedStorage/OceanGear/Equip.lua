-- Shared by the hotbar, the weapon controller and unarmed view (client only).
local player=game:GetService("Players").LocalPlayer
local run=game:GetService("RunService")
local switch={}
local hooks=require(script.Parent:WaitForChild("HookStats"))
function switch.isHook(name)
    return hooks[name] ~= nil
end
local travel,rate=0,0
local owner,source,target
local lowering=false
local readItem,setItem,validItem
function switch.bindItems(read,write,valid)
    readItem,setItem,validItem=read,write,valid
end
local function reset()
    owner,source,target=nil,nil,nil
    travel,rate,lowering=0,0,false
end
local function isTool(value)
    return typeof(value)=="Instance"
end
local function equipped(character)
    return character:FindFirstChildOfClass("Tool") or (readItem and readItem())
end
function switch.busy()
    return owner~=nil
end
function switch.pending()
    return lowering and isTool(target) and target or nil
end
local function displayed()
    local ch=player.Character
    return if owner and owner==ch then source elseif ch then equipped(ch) else nil
end
function switch.hook()
    local item=displayed()
    return if isTool(item) and hooks[item.Name] then item else nil
end
function switch.item()
    local item=displayed()
    if isTool(item) and hooks[item.Name] then return "Hook" end
    return type(item)=="string" and item or nil
end

local function selectSlot(nextSlot,auto)
    local ch=player.Character
    local h=ch and ch:FindFirstChildOfClass("Humanoid")
    local bag=player:FindFirstChildOfClass("Backpack")
    if not h or h.Health<=0 or not bag then return end
    if isTool(nextSlot) then
        if not nextSlot:IsA("Tool") or (nextSlot.Parent~=ch and nextSlot.Parent~=bag) then return end
    elseif not validItem or not validItem(nextSlot) then
        return
    end
    if owner and owner~=ch then reset() end
    local held=if owner then source else equipped(ch)
    if auto and (owner or held) then return end
    if lowering then
        if nextSlot==source then
            -- Redrawing the original item never crosses the exchange point.
            lowering=false
            target=nil
        elseif nextSlot~=source then
            target=nextSlot
        end
        return
    end
    owner,source=ch,held
    target=if nextSlot==held then nil else nextSlot
    lowering=true
end
function switch.request(tool)
    if isTool(tool) then selectSlot(tool,false) end
end
function switch.requestItem(kind,auto)
    if type(kind)=="string" then selectSlot(kind,auto) end
end

-- A new selection during a draw first brakes the existing motion.
-- The arc itself already eases to rest at the two natural endpoints.
local function move(dt,wanted)
    if rate==0 then rate=wanted end
    local before=rate
    local step=dt*132
    rate+=math.clamp(wanted-rate,-step,step)
    travel=math.clamp(travel+(before+rate)*.5*dt,0,1)
    if travel==0 or travel==1 then rate=0 end
end
local function advance(dt,h)
    local tool=owner:FindFirstChildOfClass("Tool")
    if tool~=(isTool(source) and source or nil) then reset() return end
    if lowering then
        local duration=if isTool(source) then .197 elseif source then .216 else .14
        move(dt,1/duration)
        if travel<1 then return end
        lowering=false
        local bag=player:FindFirstChildOfClass("Backpack")
        if isTool(target) then
            if bag and target.Parent==bag then
                h:EquipTool(target)
                if type(source)=="string" and target.Parent==owner then setItem(nil) end
            end
        elseif not target or validItem(target) then
            if tool then h:UnequipTools() end
            if setItem and (target or type(source)=="string") then setItem(target) end
        end
        source=equipped(owner)
        target=nil
    else
        local duration=if isTool(source) then .254 elseif source then .282 else .255
        move(dt,-1/duration)
        if travel==0 then reset() end
    end
end

local function smooth(x)
    return x*x*(3-2*x)
end
-- Camera ownership outlives the tool, including the trip back to centre.
switch.material={Wet_Brick=true,Dry_Brick=true,Log=true,Leaves=true,Plastic=true,Compost=true}
for key in require(game:GetService("ReplicatedStorage"):WaitForChild("Smelting")).recipes do switch.material[key]=true end
player.CharacterRemoving:Connect(reset)
run:BindToRenderStep("OceanEquip",Enum.RenderPriority.Camera.Value-1,function(dt)
    local ch=player.Character
    local h=ch and ch:FindFirstChildOfClass("Humanoid")
    if not h or h.Health<=0 or h.Sit then reset() return end
    if owner==ch then advance(math.min(dt,.05),h) elseif owner then reset() end
end)
function switch.free(side,cf)
    if travel==0 then return cf end
    local p=smooth(math.clamp((travel-(if side<0 then .09 else 0))/.91,0,1))
    local drop=.55*p+.33*p^4
    return (cf+Vector3.new(side*.16*p,-drop,.05*p))*CFrame.Angles(-.23*p,.16*side*p,-.19*side*p)
end
-- Hold each prop and its supporting hands in the same moving frame.
-- A coil follows the off hand with a small delay. A load stays rigid.
function switch.grip(cf,side)
    if travel==0 then return cf end
    local t=if side==-1 then math.max(0,(travel-.065)/.935) else travel
    local u=smooth(t)
    local arc=4*u*(1-u)
    if side then
        local shift=Vector3.new(side*(.21*u-.064*arc),-1.42*u+.052*arc,.22*u+.061*arc)
        return (cf+shift)*CFrame.Angles(-.55*u,side*.26*u,-side*(.31*u+.1*arc))
    end
    return CFrame.new(.09*arc,-.96*u+.049*arc,.24*u)*cf*CFrame.Angles(-.24*u,.08*arc,.058*arc)
end
function switch.fold()
    return smooth(travel)
end
function switch.blendArms(saved)
    if travel==0 then return end
    local w=smooth(math.clamp((travel-.25)/.75,0,1))
    for joint,rest in saved do
        if joint:IsDescendantOf(owner) then joint.Transform=joint.Transform:Lerp(rest,w) end
    end
end
return switch
