-- Shared, client-only presentation. Character joints and aim are never modified here.
local first={}
local N,A=CFrame.new,CFrame.Angles
-- Keep the foreground close to the eye so tools don't reach through nearby props.
-- All distances in the authored poses, including the hand sockets, share this scale.
local scale=.82
local authoredFov=math.tan(math.rad(55/2))
local sin,cos=math.sin,math.cos
local gait={phase=0,amount=0,run=0,strafe=0,air=0}
local function follow(a,b,gain,dt)
    return a+(b-a)*(1-math.exp(-gain*dt))
end
function first.step(dt,humanoid,root,active)
    local g=gait
    local motion=humanoid.MoveDirection
    local grounded=active and humanoid.FloorMaterial~=Enum.Material.Air
    local move=grounded and motion.Magnitude or 0
    local localV=root.CFrame:VectorToObjectSpace(root.AssemblyLinearVelocity)
    local speed=math.min(Vector3.new(localV.X,0,localV.Z).Magnitude,humanoid.WalkSpeed)
    local stride=math.clamp(speed/9,0,1)*move
    local sprint=math.clamp((humanoid.WalkSpeed-16)/7,0,1)
    g.phase=(g.phase+dt*(6.85+3.18*sprint)*math.clamp(speed/13,.35,1)*move)%(2*math.pi)
    g.amount=follow(g.amount,stride,12,dt)
    g.run=follow(g.run,stride*sprint,9,dt)
    g.strafe=follow(g.strafe,move*root.CFrame.RightVector:Dot(motion),10,dt)
    g.air=follow(g.air,active and not grounded and math.clamp(localV.Y/45,-1,1) or 0,10,dt)
    -- Only a small vertical translation on steps. Leave crosshair angles untouched.
    return -.018*(g.amount+g.run)*cos(g.phase*2-.5)
end
function first.sway(aiming,inspect)
    local g=gait
    local w,r,t=g.amount,g.run,g.phase
    local damp=if inspect then 0 elseif aiming then .18 else 1
    local swing,step=sin(t),cos(2*t-.38)
    local up=.023*w*step+r*(.058*step-.113)
    return N((swing*(.034*w+.076*r)-.038*g.strafe-.09*r)*damp,
        (up-.062*g.air)*damp,(.024*w*sin(2*t)+r*(.075+.044*sin(t)))*damp)
        *A((.012*w*step-.05*r+.046*r*sin(2*t))*damp,
        (.011*w*swing+.172*r+.047*r*cos(t))*damp,(-.022*g.strafe-.017*w*swing-.16*r+.07*r*swing)*damp)
end
-- Copy the local avatar's geometry without changing the original pose.
local function copy(part)
    local archival=part.Archivable
    if not archival then part.Archivable=true end
    local replica=part:Clone()
    if not archival then part.Archivable=false end
    return replica
end
-- Keep wrap targets, rig attachments and the shirt on a client-only mannequin.
local function dressed(character,world)
    local sweater=false
    for _,v in character:GetChildren() do
        if v:IsA("Accessory") and v:FindFirstChildWhichIsA("WrapLayer",true) and (v.AccessoryType==Enum.AccessoryType.Shirt or v.AccessoryType==Enum.AccessoryType.Jacket or v.AccessoryType==Enum.AccessoryType.Sweater) then sweater=true break end
    end
    if not sweater then return end
    local rig=copy(character)
    rig.Name="AvatarArms"
    local hum=rig:FindFirstChildOfClass("Humanoid")
    if not hum then rig:Destroy() return end
    for _,side in {"Left","Right"} do
        for _,name in {"Hand","LowerArm","UpperArm"} do
            local part=rig:FindFirstChild(side..name)
            if not part or not part:IsA("BasePart") then rig:Destroy() return end
        end
    end
    for _,v in rig:GetChildren() do
        if v:IsA("Accessory") then
            local k=v.AccessoryType
            if k~=Enum.AccessoryType.Shirt and k~=Enum.AccessoryType.Jacket and k~=Enum.AccessoryType.Sweater then v:Destroy() end
        elseif not (v==hum or v:IsA("BasePart") or v:IsA("Shirt") or v:IsA("BodyColors")) then v:Destroy() end
    end
    hum.EvaluateStateMachine=false
    hum.AutomaticScalingEnabled=false
    hum.RequiresNeck=false
    hum.BreakJointsOnDeath=false
    hum.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
    for _,obj in rig:GetDescendants() do
        if obj:IsA("BasePart") then
            obj.Anchored=true
            obj.CanCollide=false
            obj.CanQuery=false
            obj.CanTouch=false
            obj.CastShadow=false
            obj.LocalTransparencyModifier=0
            if obj.Parent==rig then obj.Transparency=if obj.Name:match("Arm$") or obj.Name:match("Hand$") then 0 else 1 end
        elseif obj.Name=="RightGrip" or obj.Name=="LeftGrip" then
            obj:Destroy()
        elseif obj:IsA("Motor6D") or obj:IsA("AnimationConstraint") then
            obj.Transform=CFrame.identity
        elseif obj:IsA("LuaSourceContainer") or obj:IsA("Sound") or obj:IsA("LayerCollector") or obj:IsA("ParticleEmitter") or obj:IsA("Light") or obj:IsA("Animator") or obj:IsA("Beam") or obj:IsA("Trail") then obj:Destroy() end
    end
    rig:ScaleTo(scale*math.clamp(.50/math.max(rig.LeftHand.Size.X,.01)*rig:GetScale(),.5,.76))
    rig:PivotTo(CFrame.new(0,-1.76,.66))
    rig.Parent=world
    local function arm(side)
        local hand,low,upper=rig[side.."Hand"],rig[side.."LowerArm"],rig[side.."UpperArm"]
        local function joint(p,kind)
            local a=p:FindFirstChild(side..kind.."RigAttachment")
            return a and a.Position.Y or 0
        end
        local wrist=joint(hand,"Wrist")-joint(low,"Wrist")
        local elbow=joint(low,"Elbow")-joint(upper,"Elbow")
        return function(cf)
            hand.CFrame=cf*N(0,0,.088*scale)*A(math.pi/2,0,0)
            low.CFrame=hand.CFrame*N(0,wrist,0)
            upper.CFrame=low.CFrame*N(0,elbow,0)
        end
    end
    return arm("Right"),arm("Left"),rig
end
local function simple(character,world)
    local rig=Instance.new("Model")
    rig.Name="AvatarArms"
    local hum=character:FindFirstChildOfClass("Humanoid")
    local classic=hum and hum.RigType==Enum.HumanoidRigType.R6
    local slots={}
    local function build()
        rig:ClearAllChildren()
        table.clear(slots)
        local body=Instance.new("Humanoid")
        body.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
        body.RequiresNeck=false
        body.BreakJointsOnDeath=false
        body.EvaluateStateMachine=false
        body.AutomaticScalingEnabled=false
        body.RigType=hum.RigType
        -- The classic clothing compositor also expects the head and torso.
        for _,name in {"Head","UpperTorso","LowerTorso","Torso","HumanoidRootPart"} do
            local source=character:FindFirstChild(name)
            if source and source:IsA("BasePart") then
                local anchor=copy(source)
                anchor:ClearAllChildren()
                anchor.Anchored=true
                anchor.CanCollide=false
                anchor.CanTouch=false
                anchor.CanQuery=false
                anchor.Transparency=1
                anchor.CastShadow=false
                anchor.CFrame=CFrame.new(0,-1.76,.66)
                anchor.Parent=rig
            end
        end
        body.Parent=rig
        for _,v in character:GetChildren() do
            if v:IsA("Shirt") or v:IsA("BodyColors") or (classic and v:IsA("CharacterMesh")) then
                copy(v).Parent=rig
            end
        end
        for _,side in {"Right","Left"} do
            local chain={}
            local down=0
            for _,suffix in (if classic then {" Arm"} else {"Hand","LowerArm","UpperArm"}) do
                local source=character:FindFirstChild(side..suffix)
                if not source or not source:IsA("BasePart") then continue end
                local limb=copy(source)
                for _,obj in limb:GetChildren() do
                    if not (obj:IsA("SurfaceAppearance") or obj:IsA("DataModelMesh") or obj:IsA("Decal")) then obj:Destroy() end
                end
                limb.Anchored=true
                limb.CanCollide=false
                limb.CanTouch=false
                limb.CanQuery=false
                limb.CastShadow=false
                limb.LocalTransparencyModifier=0
                limb.Transparency=0
                local length=if classic then 1.94 elseif suffix=="Hand" then .52 elseif suffix=="LowerArm" then .84 else 1.1
                local width=math.max(source.Size.X,source.Size.Z)
                local factor=.46/math.max(width,.01)
                limb.Size=Vector3.new(source.Size.X*factor,length,source.Size.Z*factor)*scale
                limb.Parent=rig
                local at=down+length*.5-.222
                table.insert(chain,{limb=limb,at=at,upper=suffix=="UpperArm"})
                down+=length-.137
            end
            slots[side]=chain
        end
    end
    rig.Parent=world
    build()
    local function arm(side)
        local sign=side=="Left" and -1 or 1
        return function(cf)
            for _,part in slots[side] do
                local base=cf
                if part.upper then base=cf*N(0,0,.84*scale)*A(.21,sign*.15,0)*N(0,0,-.84*scale) end
                part.limb.CFrame=base*N(0,0,part.at*scale)*A(math.pi/2,0,0)
            end
        end
    end
    return arm("Right"),arm("Left"),rig
end
-- Client-only, rendered with the scene. The hook and cargo keep separate
-- ownership so switching camera or rebuilding the sleeves can't destroy them.
local player=game:GetService("Players").LocalPlayer
local cached
function first.release(character)
    if cached and cached.owner==character then
        cached.changed:Disconnect()
        cached.world:Destroy()
        cached=nil
    end
end
player.CharacterRemoving:Connect(first.release)

local function makeView(character)
    local world=Instance.new("Folder")
    world.Name="OceanFirstPerson"
    world.Parent=workspace
    local view={owner=character,world=world,scale=scale}
    local right,left,rig
    local supports={}
    local function refresh()
        if rig then rig:Destroy() end
        table.clear(supports)
        right,left,rig=dressed(character,world)
        if not right then right,left,rig=simple(character,world) end
        -- Keep the hidden torso, wrap targets and shirt in the same frame
        -- as the wrists. Leaving them at the map origin stretches layered clothing.
        for _,part in rig:GetDescendants() do
            if not part:IsA("BasePart") then continue end
            -- Humanoid assembly can reset collision flags when entering Workspace.
            part.Anchored=true
            part.CanCollide=false
            part.CanTouch=false
            part.CanQuery=false
            part.CastShadow=false
            if not (part.Parent==rig and (part.Name:match("Arm$") or part.Name:match("Hand$"))) then
                supports[part]=part.CFrame
            end
        end
    end
    refresh()
    view.changed=player.CharacterAppearanceLoaded:Connect(function(owner)
        if owner==character and world.Parent then refresh() end
    end)
    -- Correct the grip depth for the player's FOV once. Apply offsets for
    -- the hook, fingers and rope relative to that same world-space socket.
    function view.project(cf)
        local p=cf.Position
        return view.eye*N(p.X*scale,p.Y*scale,p.Z*view.depth)*cf.Rotation
    end
    function view.right(cf) right(view.project(cf)) end
    function view.left(cf) left(view.project(cf)) end
    function view.begin(cam)
        view.used=true
        view.eye=cam:GetRenderCFrame()
        view.depth=scale*authoredFov/math.tan(math.rad(cam.FieldOfView*.5))
        for part,offset in supports do part.CFrame=view.eye*offset end
    end
    return view
end

function first.view(character)
    if cached and (cached.owner~=character or not cached.world.Parent) then
        first.release(cached.owner)
    end
    if not cached then cached=makeView(character) end
    if not cached.used then cached.begin(workspace.CurrentCamera) end
    return cached
end
-- Called once after both renderers. Only retain a pose that was actually
-- written this frame, including the follow-through after feeding the press.
function first.finishFrame()
    if not cached then return end
    if not cached.used then first.release(cached.owner) else cached.used=false end
end
function first.empty(right,left,now)
    local g=gait
    local function pose(side)
        local t,w,r=g.phase,g.amount,g.run
        local swing=sin(t)*side
        local lift=w*.119*swing+r*(.14+.16*swing)+.028*w*cos(2*t)
        local cf=N(side*(.76-.12*r-.087*w*swing),-.715+lift+.009*sin(now*2.7),-1.42-.12*w*swing-.12*r)
        return cf*A(.34+.22*r+.14*swing*w,.43*side,side*(.21+.11*r))
    end
    right(pose(1))
    left(pose(-1))
end
return first
