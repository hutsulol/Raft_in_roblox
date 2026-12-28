-- Underwater alternate action for HookView. Keep the equipped hook,
-- first-person sleeves, IK arms and rope alive through the entire stroke.
local Players=game:GetService("Players")
local input=game:GetService("UserInputService")
local debris=game:GetService("Debris")
local me=Players.LocalPlayer
local gear=script.Parent
local trade=gear.Trade
local stats=require(gear.HookStats)
local foley=require(gear.Foley)
local V,C,A=Vector3.new,CFrame.new,CFrame.Angles
local mining={}
local actions={}
local pending,sent
local query=RaycastParams.new()
query.IgnoreWater=true
local function smooth(x)
    x=math.clamp(x,0,1)
    return x*x*(3-2*x)
end

function mining.under(root)
    local level=workspace:GetAttribute("WaterY")
    return level and root.Position.Y<level-.85
end

function mining.aim(root,first)
    if not mining.under(root) then return end
    local camera=workspace.CurrentCamera
    local xy=if first or not input.MouseEnabled then camera.ViewportSize*.5 else input:GetMouseLocation()
    local ray=camera:ViewportPointToRay(xy.X,xy.Y)
    query.FilterDescendantsInstances={me.Character}
    local hit=workspace:Raycast(ray.Origin,ray.Direction*((ray.Origin-root.Position).Magnitude+8),query)
    local p=hit and hit.Instance
    if p and p:HasTag("ReefDeposit") and (p.Position-root.Position).Magnitude<=6 then return p end
end

function mining.press(root,first)
    if not mining.under(root) then return false end
    local node=mining.aim(root,first)
    if node and not pending and not actions[me] then
        pending,sent=node,time()
        trade:FireServer("ReefMine",node)
    end
    return true
end
function mining.stop()
    if pending then
        trade:FireServer("ReefStop",pending)
        pending=nil
    end
end

local function impact(s)
    local position=s.point
    local camera=workspace.CurrentCamera
    if (camera.CFrame.Position-position).Magnitude>55 then return end
    local anchor=Instance.new("Part")
    anchor.Name="ReefChips"
    anchor.Anchored,anchor.CanCollide,anchor.CanTouch,anchor.CanQuery=true,false,false,false
    anchor.Size=V(.1,.1,.1)
    anchor.CFrame=C(position)
    anchor.Transparency=1
    anchor.Parent=workspace
    local dust=Instance.new("ParticleEmitter")
    dust.Texture="rbxasset://textures/particles/smoke_main.dds"
    dust.Color=ColorSequence.new(Color3.fromRGB(209,197,162))
    dust.Speed=NumberRange.new(.42,1.44)
    dust.SpreadAngle=Vector2.new(65,65)
    dust.Lifetime=NumberRange.new(.27,.53)
    dust.Size=NumberSequence.new(.35,1.36)
    dust.Transparency=NumberSequence.new(.78,1)
    dust.Rate=0
    dust.Parent=anchor
    if s.sand then
        dust.Lifetime=NumberRange.new(.44,.8)
        dust.Size=NumberSequence.new(.24,1.92)
        dust.Speed=NumberRange.new(.38,1.05)
    end
    dust:Emit(if s.sand then 13 else 7)
    local sound=Instance.new("Sound")
    foley.bind(sound,if s.metal then "FoleyLatch1" else "FoleyFeed2")
    sound.RollOffMaxDistance=32
    sound.RollOffMinDistance=6
    sound.Volume=if s.sand then .21 else .36
    sound.PlaybackSpeed=if s.metal then 1.28 elseif s.sand then .88 else 1.14
    sound.Parent=anchor
    foley.play(sound)
    debris:AddItem(anchor,1.2)
end

-- The picks curve back towards the grip. The penetration axis is close
-- to local -X, not the diagonal from the palm to the end of the blade.
-- Measured at the cutting edge of HookPick and the outer tine of MetalPick.
local blades={
    PlasticHook={point=V(-.83256,.61319,0),pitch=0,viewPitch=-.16,roll=.57},
    MetalHook={point=V(-.51063,1.06613,0),pitch=.39,viewPitch=.14,roll=.72},
}
local function aimStroke(p,node,name,at)
    local blade=blades[name]
    local metal=node:GetAttribute("ReefYield")=="Iron_Ore"
    local root=p.Character and p.Character:FindFirstChild("HumanoidRootPart")
    local body=if root then root.CFrame else node.CFrame
    local normal=node.CFrame.UpVector
    local shoulder=body*V(1.25,1,0)
    local point=node.Position+normal*(node.Size.Y*.46)
    if metal then
        -- Land on one of the rails instead of the gap between them.
        local side=if node.CFrame:PointToObjectSpace(shoulder).X<0 then -1 else 1
        point=node.CFrame*(V(.43*side,.276,0)*(node.Size.Z/2.52))
    end
    -- Lock the plane of the swing once. Recomputing a lookAt from the
    -- moving hand can flip the blade when it passes close to the deposit.
    local tangent=body.UpVector+body.ZVector*.49-body.RightVector*.36
    tangent-=normal*tangent:Dot(normal)
    if tangent.Magnitude<.25 then tangent=node.CFrame.LookVector end
    local contact=CFrame.fromMatrix(Vector3.zero,normal,tangent.Unit)*A(0,0,blade.pitch)
    local first=A(0,0,blade.roll)*A(0,-1.02,0)*A(0,0,blade.viewPitch)
    return {node=node,point=point,sand=node:GetAttribute("ReefYield")=="Sand",metal=metal,start=at,spec=stats[name],hits=0,
        blade=blade,contact=contact,first=first,wrist=A(.95,-.34,0)}
end
trade.OnClientEvent:Connect(function(tag,p,at,node,name)
    if tag=="ReefBegin" and node and p and stats[name] then
        actions[p]=aimStroke(p,node,name,at)
    elseif tag=="ReefEnd" then
        local s=actions[p]
        if s and s.start==at then
            if p==me then pending=nil end
            if node and s.hits<s.spec.strikes then
                s.hits=s.spec.strikes
                impact(s)
            end
            if not node then s.cancelled=workspace:GetServerTimeNow() end
        end
    elseif tag=="ReefDenied" and pending==p then
        pending=nil
    end
end)
Players.PlayerRemoving:Connect(function(p) actions[p]=nil end)

-- Animate from the shared clock, with a short, fixed travel time for the
-- swing. The wrist follows the elbow and only turns over just before contact.
local recovery=.46
local function drive(time,duration)
    local x=math.clamp(1+time/duration,0,1)
    return smooth(x*x)
end
function mining.sample(p,t)
    if p==me and pending and not actions[p] and time()-sent>1.8 then mining.stop() end
    local s=actions[p]
    if not s then return end
    local duration=s.spec.mineTime
    local period=(duration+recovery)/s.spec.strikes
    local elapsed=math.max(0,(s.cancelled or t)-s.start)
    local cycle=math.min(math.floor(elapsed/period),s.spec.strikes-1)
    local phase=elapsed-period*cycle
    local contact=period-recovery
    local dt=phase-contact
    if elapsed>=duration+recovery or (s.cancelled and t-s.cancelled>=.24) then
        actions[p]=nil
        if p==me then pending=nil end
        return
    end
    local fast=s.spec.strikes==1
    local travel=if fast then .165 else .19
    local load=contact-travel
    local blend=if s.cancelled then 1-smooth((t-s.cancelled)/.24) else 1
    local draw=smooth((phase-.06)/(load-.1))
    -- Turn the cutting edge into the stroke before the fist reaches the rock.
    local thrust=drive(dt,travel)
    local snap=drive(dt+.028,travel*.91)
    -- Brief resistance, then a single continuous return for hand and blade.
    local release=1-smooth((dt-.05)/(recovery-.05))
    local tension=draw*(if cycle+1==s.spec.strikes then 1 else .86)
    s.wind=tension*(1-thrust)*blend
    s.cock=smooth((phase-.15)/(load-.12))*(1-snap)*blend
    s.strike=thrust*release*blend
    s.snap=snap*release*blend
    s.arc=4*thrust*(1-thrust)*blend
    s.brace=math.sin(draw*math.pi)*blend
    -- Brace once for the complete sequence, including the gap between blows.
    -- The supporting hand never follows the fast strike.
    s.hold=smooth(elapsed/.26)*(1-smooth((elapsed-duration-.15)/.31))*blend
    s.progress=math.min(1,elapsed/duration)
    if dt>=0 and s.hits<=cycle and not s.cancelled then s.hits=cycle+1 impact(s) end
    return s
end

function mining.hands(s,root,v,right,left,view)
    local w,h,arc,brace=s.wind,s.strike,s.arc,s.brace
    -- First person uses the actual tip of each model to arrive on the reticle.
    if view then
        local tip=s.first*(s.blade.point*.77)
        local hit=V(-tip.X,-tip.Y-.01,-2.16)
        if s.metal then
            local target=view.eye:PointToObjectSpace(s.point)
            if target.Z<-.1 then
                local depth=2.16*view.depth/view.scale+.065-tip.Z
                hit+=V(target.X,target.Y,0)*(depth/-target.Z)
            end
        end
        local rest=right.Position
        right=C(rest+(V(.915,.035,-1.01)-rest)*w+(hit-rest)*h
            +V(.04*arc-.065*brace,.145*arc-.105*brace,0))
        left=left:Lerp(C(-.785,-.47,-1.78),s.hold)
    end
    if not view then
        local grip=s.point-s.contact*(s.blade.point*1.36)
        s.hitHand=C(grip)*root.CFrame.Rotation*C(0,-.01,.065)*s.wrist*A(math.pi/2,0,-.48)
        if not root.Parent:FindFirstChild("UpperTorso") then
            -- Classic arms have only the shoulder joint.
            local thrust=root.CFrame:PointToObjectSpace(s.hitHand.Position)
            v.right=v.right:Lerp(C(2.17,1.10,-.78),w):Lerp(C(thrust),h)
        end
    end
    return right,left
end
function mining.grip(s,v,grip,view)
    local start=grip.Rotation
    local target=if view then view.eye.Rotation*s.first else s.contact
    local swing=if view then view.eye.Rotation*A(-.23,-1.13,.14) else start*A(.18,0,-.52)
    -- Normalise the remaining twist so a cancelled stroke also eases to rest.
    local cock=math.clamp(s.cock/math.max(1-s.snap,.0001),0,1)
    local turn=start:Lerp(swing,cock):Lerp(target,s.snap)
    return C(grip.Position)*turn
end
function mining.label(node)
    local key=if input.PreferredInput==Enum.PreferredInput.Gamepad then "RT" else "ЛКМ"
    local kind=node:GetAttribute("ReefYield")
    local title=if kind=="Iron_Ore" then "Металл" elseif kind=="Sand" then "Песок" else "Камень"
    return if input.TouchEnabled and not input.MouseEnabled then title.."  ·  Держи, чтобы добыть" else title.."  ·  Удерживай "..key
end
return mining
