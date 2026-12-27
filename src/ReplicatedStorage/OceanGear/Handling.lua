-- Local presentation. Stock, net ownership and payouts are controlled by Salvage.
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local me=Players.LocalPlayer
local gear=script.Parent
local hooks=require(gear.HookStats)
local raft=workspace:WaitForChild("Raft")
local deck=raft:WaitForChild("OceanDeck")
local mill=raft:WaitForChild("TideMill")
local drift=workspace:WaitForChild("Flotsam")
local cargo=require(gear.Cargo)
local recipes=require(RS:WaitForChild("Smelting")).recipes
local audio=require(gear.HookAudio)
local lootBurst=require(RS:WaitForChild("LootBurstFX"))
local gait=require(RS.FirstPerson)
local swap=require(gear.Equip)
local rig=require(gear.ArmIK)
local kelp=require(gear:WaitForChild("KelpPickup"))
local V,C,A=Vector3.new,CFrame.new,CFrame.Angles
local function ease(t)
    t=math.clamp(t,0,1)
    return t*t*(3-2*t)
end
local function sizeFor(spec)
    return math.min(1.38/spec.width,.48/spec.height)
end
-- Smelting ingredients can be carried, but are never ocean spawns or press inputs.
local clay=require(script.Parent:WaitForChild("ClayPress"))
local bricks=require(RS:WaitForChild("Bricks"))
local function handModel(kind,scale)
    if bricks.isBrick(kind) then return bricks.model(kind=="Dry_Brick") end
    local recipe=recipes[kind]
    if not recipe then return cargo.model(kind,scale) end
    local source=RS.Raft_smelter:FindFirstChild(recipe.layer.."_raw")
    local m=Instance.new("Model")
    local part=source:Clone()
    -- Imported ore is pivoted 10 studs below its mesh in the stove prefab.
    -- Only the in-hand copy rotates around the centre between the palms.
    part.PivotOffset=CFrame.identity
    part.CFrame=C()
    part.Transparency=0
    part.Parent=m
    m.PrimaryPart=part
    return m
end
local function amount(p,kind)
    return p:GetAttribute("Haul"..kind) or 0
end
local function avatar(p)
    if kelp.busy(p) then return end
    local ch=p.Character
    local h=ch and ch:FindFirstChildOfClass("Humanoid")
    local root=ch and ch:FindFirstChild("HumanoidRootPart")
    local tool=ch and ch:FindFirstChildOfClass("Tool")
    if not root or not h or h.Health<=0 or h.Sit or (tool and not hooks[tool.Name])
        or root:FindFirstChild("SwimLift") or raft:GetAttribute("Pilot")==p.UserId then return end
    return ch,root
end
local function cleanup(group)
    for _,m in group do m:Destroy() end
    table.clear(group)
end
local function firstPerson()
    local cam=workspace.CurrentCamera
    return cam and cam.CameraType==Enum.CameraType.Custom and (cam.CFrame.Position-cam.Focus.Position).Magnitude<.98
end
return function(gui,trade)
    local intake=mill.PrimaryPart:WaitForChild("Intake"):WaitForChild("ProximityPrompt")
    local function refreshIntake()
        local kind=me:GetAttribute("HeldCargo")
        local spec=kind and cargo.types[kind]
        if spec and amount(me,kind)>0 then
            intake.ActionText=spec.name.."  ×1"
            intake.ObjectText=if kind=="Compost" then "Пресс  ·  +1 глина" else "Пресс  ·  +3 монеты"
        else
            intake.ActionText="Загрузить сырьё"
            intake.ObjectText="Пресс  ·  Монеты или глина"
        end
    end
    me:GetAttributeChangedSignal("HeldCargo"):Connect(refreshIntake)
    for _,kind in cargo.order do me:GetAttributeChangedSignal("Haul"..kind):Connect(refreshIntake) end
    refreshIntake()
    -- Predict just the prop while Roblox replicates the unequip and Hold.
    -- Inventory counts, hook casting and press inputs still require server state.
    local expected
    local function valid(kind)
        local ch=me.Character
        local h=ch and ch:FindFirstChildOfClass("Humanoid")
        return h and h.Health>0 and not h.Sit and raft:GetAttribute("Pilot")~=me.UserId
            and (kind=="Hook" or ((cargo.types[kind] or recipes[kind] or bricks.isBrick(kind)) and amount(me,kind)>0))
    end
    local function confirmed()
        return me:GetAttribute("HeldCargo")
    end
    local function read()
        local actual=confirmed()
        if expected then
            if actual==expected.kind or expected.ch~=me.Character or time()>=expected.untilTime
                or (expected.kind and not valid(expected.kind)) then
                expected=nil
            else
                return expected.kind
            end
        end
        return actual
    end
    local function write(kind)
        local req={kind=kind,ch=me.Character,untilTime=time()+.85}
        expected=req
        trade:FireServer("Hold",kind or false)
        -- Unequip replication and shop throttling may reject the first Hold.
        -- Never let a superseded request take the item out again.
        local function retry()
            if expected~=req or req.ch~=me.Character then return end
            if confirmed()==kind or (kind and (not valid(kind) or req.ch:FindFirstChildOfClass("Tool"))) then
                expected=nil
                return
            end
            trade:FireServer("Hold",kind or false)
        end
        task.delay(.16,retry)
        task.delay(.4,retry)
    end
    me.CharacterRemoving:Connect(function() expected=nil end)
    swap.bindItems(read,write,valid)
    local tow=require(gear.HookView)(gui,avatar,firstPerson)
    local carried={}
    local lastPick={}
    local active
    local function beginThrow(playerId,kind,qty,at)
        local p=Players:GetPlayerByUserId(playerId)
        if kind=="Seaweed" then kind="Leaves" end
        local spec=cargo.types[kind]
        if not spec then return end
        local count=1
        local group={}
        for i=1,count do
            local m=cargo.model(kind)
            m.Name="Load_"..kind
            group[i]=m
        end
        local ch=p and p.Character
        local root=ch and ch:FindFirstChild("HumanoidRootPart")
        local base=root and root.CFrame or deck.CFrame*C(0,4,-3)
        active={player=p,character=ch,kind=kind,at=at,base=base,models=group,points={},original={}}
    end
    local function showBarrelLoot(items)
        local root=me.Character and me.Character:FindFirstChild("HumanoidRootPart")
        local cam=workspace.CurrentCamera
        -- At close zoom the normal inventory cards are enough. Keep the
        -- fan off the crosshair, and follow the moving raft via the player.
        if not root or not cam or (cam.CFrame.Position-root.Position).Magnitude<8 or not _G.GetItemIcon then return end
        local icons={}
        for _,item in items do
            local image=_G.GetItemIcon(item.kind)
            if image and image~="" then
                table.insert(icons,{image=image,scale=.86+.06*item.amount})
            end
        end
        lootBurst.play(root,icons,{heightOffset=1.1})
    end
    trade.OnClientEvent:Connect(function(tag,id,a,b,c,payload,qty)
        if tag=="KelpReach" then
            kelp.begin(id,a,b,c)
        elseif tag=="KelpGrip" then
            kelp.grip(id,a,b)
        elseif tag=="NetHit" then
            if a and a:IsDescendantOf(raft) then audio.netHit(id,a) end
        elseif tag=="Pickup" then
            audio.pickup(id)
            if id=="Barrel" and payload then
                showBarrelLoot(payload)
            else
                lastPick={kind=id,at=time(),from=a}
            end
        elseif tag=="CoinDrop" or tag=="ClayDrop" then
            beginThrow(id,payload,qty,b)
        end
    end)
    -- Times relative to the press cycle. The server has already consumed
    -- one unit. Only the remaining selected stack can supply a new prop.
    local releaseAt,graspAt,readyAt=-.32,.055,.60
    -- Sample once per rendered frame. After a hitch, ease the arms back
    -- onto the press clock without skipping the grasp or slowing the load.
    local function recoveryTime(elapsed,previous,delta)
        if elapsed<releaseAt then return nil end
        local step=math.min(delta*1.1,1/24)
        return math.min((previous or releaseAt)+step,elapsed)
    end
    local function visibleKind(p,t)
        local kind=if p==me then swap.item() elseif p:GetAttribute("HookEquipped") then "Hook" else p:GetAttribute("HeldCargo")
        -- A load already in flight belongs to the press. It cannot pose
        -- the hands again if another slot has taken over in the meantime.
        if active and active.player==p and active.character==p.Character and (not kind or kind==active.kind) then
            local dt=active.recovery or t-active.at
            if dt<releaseAt then return active.kind,dt end
            if dt<readyAt and kind and amount(p,kind)>0 then
                return if dt>=graspAt then kind else nil,dt,true
            end
            if dt<.17 then return nil,dt end
        end
        if kind and (cargo.types[kind] or recipes[kind] or bricks.isBrick(kind)) and amount(p,kind)>0 then return kind end
    end
    -- Both camera views follow the same reach: toss, scoop at the belt,
    -- then lift the next unit with a small settling motion at the top.
    local function loadPose(dt,refill)
        if not dt then return 0,0 end
        local lift=ease((dt+.48)/.225)-ease((dt+.21)/.325)
        local dip=ease((dt+.18)/.27)
        if refill then
            dip-=ease((dt-.11)/.36)
            dip-=.075*math.sin(math.pi*ease((dt-.33)/(readyAt-.33)))
        end
        return lift,dip
    end
    -- Pose the upper limbs after Animator. Restore the exact previous pose every frame.
    local saved={}
    Run.PreAnimation:Connect(function()
        for joint,cf in saved do if joint.Parent then joint.Transform=cf end end
        table.clear(saved)
    end)
    Run.PreSimulation:Connect(function()
        local now=workspace:GetServerTimeNow()
        kelp.pose(saved)
        for _,p in Players:GetPlayers() do
            local ch,root=avatar(p)
            if not ch then continue end
            local kind,dt,refill=visibleKind(p,now)
            if not kind and not dt then continue end
            local lift,dip=loadPose(dt,refill)
            -- Bend the elbows on the way up. Simply lowering the target
            -- beyond arm's reach barely moves the hands on shorter avatars.
            local curl=if refill then math.sin(math.pi*ease((dt-.11)/.49)) else 0
            local fold=if p==me then swap.fold() else 0
            local upper=ch:FindFirstChild("UpperTorso")
            for _,side in {"Right","Left"} do
                local sign=side=="Right" and 1 or -1
                local target=if dt then active.kind else kind
                local reach=if target=="Plastic" or recipes[target] then .6 else .82
                local base=if upper then upper.CFrame*C(0,-upper.Size.Y*.53,0) else root.CFrame
                local goal=base*C(sign*reach+.16*dip,-.055+lift*.83-.63*fold-(.86-.055*sign)*dip+.23*curl,
                    -1.53-.48*lift+.35*fold+.79*dip+.18*curl)*A(math.pi/2-.18*dip,0,-.55*sign)
                if upper then
                    rig.bendArm(upper,side,goal,upper.CFrame,saved)
                else
                    local torso=ch:FindFirstChild("Torso")
                    local j=torso and torso:FindFirstChild(side.." Shoulder")
                    if j then
                        saved[j]=j.Transform
                        j.Transform=j.Transform*A(0,0,sign*(1.12+.67*lift-.58*dip+.08*curl))
                    end
                end
            end
            -- On the last unit let the animator take over gradually.
            if dt and not refill and dt>-.14 then
                local rest=ease((dt+.14)/.31)
                for joint,original in saved do
                    if joint:IsDescendantOf(ch) then joint.Transform=joint.Transform:Lerp(original,rest) end
                end
            end
            if p==me then swap.blendArms(saved) end
        end
    end)

    -- The midpoint follows the rendered hands, including avatar-specific
    -- torso bounce. The axis from palm to palm also carries the roll of a log.
    local function cradle(ch,root,lift)
        local function palm(side)
            local hand=ch:FindFirstChild(side.."Hand")
            if hand then return hand.Position end
            local arm=ch:FindFirstChild(side.." Arm")
            return arm and arm.CFrame*V(0,-.84,0)
        end
        local left,right=palm("Left"),palm("Right")
        if not (left and right) or (right-left).Magnitude<.16 then
            return root.CFrame*C(0,-.055+.83*lift,-1.53-.48*lift)
        end
        local axis=(right-left).Unit
        local back=axis:Cross(root.CFrame.UpVector)
        if back.Magnitude<.15 then return C((left+right)*.5)*root.CFrame.Rotation end
        return CFrame.fromMatrix((left+right)*.5,axis,back.Unit:Cross(axis),back.Unit)
    end
    local stride,pace=0,0
    local function present(p,now,delta)
        local old=carried[p]
        local ch,root=avatar(p)
        local kind,dt,refill
        if ch then kind,dt,refill=visibleKind(p,now) end
        local first=p==me and ch and (kind or dt) and firstPerson()
        local view=first and gait.view(ch)
        if old and (old.ch~=ch or old.kind~=kind) then
            cleanup(old.models)
            carried[p]=nil
            old=nil
        end
        if not kind and not view then return end
        local lift,dip=loadPose(dt,refill)
        local carry
        if view then
            local hum=ch:FindFirstChildOfClass("Humanoid")
            local moving=if hum.FloorMaterial==Enum.Material.Air then 0 else hum.MoveDirection.Magnitude
            local target=math.clamp(moving*hum.WalkSpeed/16,0,1.55)
            pace+=(target-pace)*(1-math.exp(-delta*14))
            stride+=delta*(6+pace*3.3)
            local weight=math.sin(stride)*pace
            local bounce=math.cos(stride*2)*pace
            local rise=if kind and not dt and not swap.busy() then -.56*(1-ease((time()-(old and old.start or time()))/.24)) else 0
            -- Hold the load above the hotbar without moving the release point.
            carry=C(weight*.052+.09*dip,rise+.145+.022*math.sin(time()*5)+.058*bounce+.215*lift-.75*dip,
                -.43*lift+.022*bounce+.16*dip)*A(.017*bounce-.16*dip,.025*weight+.08*dip,-.037*weight+.08*dip)
            carry=swap.grip(carry)
            local load=kind or active.kind
            local spacing=if load=="Plastic" or recipes[load] then .33 elseif load=="Barrel" then .39 else .55
            local function palm(sign)
                return carry*C(sign*(spacing+.12*lift),-.704,-1.47)
                    *A(.16+.48*lift,.42*sign,-.34*sign)
            end
            view.right(palm(1))
            view.left(palm(-1))
        end
        if not kind then return end
        local qty=1
        if dt and dt<releaseAt then qty=#active.models end
        if not old then
            old={kind=kind,ch=ch,models={},start=time()}
            carried[p]=old
        end
        local scale=(if bricks.isBrick(kind) then .34 elseif recipes[kind] then .39 else sizeFor(cargo.types[kind],qty))*(if view then view.scale else 2)
        while #old.models>qty do table.remove(old.models):Destroy() end
        for i=1,qty do
            local m=old.models[i]
            if not m then
                m=handModel(kind,scale)
                m.Name="Carrying_"..kind
                for _,part in m:GetDescendants() do
                    if part:IsA("BasePart") then
                        part.Anchored=true
                        part.CanCollide,part.CanTouch,part.CanQuery,part.CastShadow=false,false,false,false
                    end
                end
                m.Parent=workspace
                old.models[i]=m
            end
            if old.scale~=scale then m:ScaleTo(scale) end
            local pose=C(0,-.64,-1.58)*A(0,.08,-.015)
            local cf
            if view then
                cf=view.project(carry*pose)
            else
                cf=cradle(ch,root,lift)*C(0,.27,-.036)
                if p==me and not swap.busy() and i==qty and lastPick.kind==kind and time()-lastPick.at<.33 then
                    cf=C(lastPick.from):Lerp(cf,ease((time()-lastPick.at)/.33))
                end
            end
            m:PivotTo(cf)
            if dt and dt<releaseAt then
                active.points[i]=deck.CFrame:ToObjectSpace(cf)
                active.scale=scale
            end
            -- In first person the grip starts below the screen. In third
            -- person reveal the item at the belt, keeping its actual size.
            local hidden=if refill and not view then 1-ease((dt-graspAt)/.16) else 0
            if hidden>0 or old.revealing then
                for _,part in m:GetDescendants() do
                    if part:IsA("BasePart") then part.LocalTransparencyModifier=hidden end
                end
                old.revealing=hidden>0
            end
        end
        old.scale=scale
    end
    Players.PlayerRemoving:Connect(function(p)
        if carried[p] then cleanup(carried[p].models) carried[p]=nil end
    end)

    -- Compress in the hopper's Y direction. The log cylinders have a sideways local Y axis.
    local function compress(m,cf,k,spread)
        if not active.original[m] then
            local list={}
            active.original[m]=list
            for _,p in m:GetChildren() do
                if p:IsA("BasePart") and p~=m.PrimaryPart then
                    local rel=m:GetPivot():ToObjectSpace(p.CFrame)
                    table.insert(list,{p,rel,p.Size,rel:VectorToObjectSpace(Vector3.yAxis):Abs()})
                end
            end
        end
        m.PrimaryPart.CFrame=cf
        for _,r in active.original[m] do
            local offset=r[2]
            r[1].Size=r[3]*(Vector3.one-r[4]*(1-k))*V(1+spread,1,1+spread*.55)
            r[1].CFrame=cf*(offset+V(0,offset.Y*(k-1),0))
        end
    end
    local function animateLoad(t)
        if not active then return end
        local dt=t-active.at
        if dt<releaseAt then return end
        local compost=active.kind=="Compost"
        if dt>(if compost then clay.last+.25 else 1.135) then
            -- The ram can finish before a slow client has shown the whole
            -- lift. Remove the crushed model on time but let the arms finish.
            if #active.models>0 then cleanup(active.models) end
            if active.recovery>=readyAt or dt>2 then active=nil end
            return
        end
        local spec=cargo.types[active.kind]
        local count=#active.models
        local scale=math.min(2.15/spec.width,1.10/(count*spec.height))
        local floor=2.757*mill.Hopper.Size.Y/3.789
        local face=mill.Ram.Mount.C0.Y-mill:GetAttribute('DeckPose').Y-mill.Ram.Size.Y*.5
        local k=math.clamp((face-floor)/(spec.height*count*scale),.065,1)
        local spread=0
        if compost then
            -- Pulp rebounds part way, with less material left at each lift.
            local left,squeeze=clay.feed(dt)
            local swell=1+1.01*ease((dt-.22)/.16)
            local gap=(face-floor)/(spec.height*count*scale)
            k=math.max(.04,math.min(gap,left*swell*(1-.56*squeeze)))
            spread=.19*squeeze-.10*(1-left)
        end
        local base=mill:GetAttribute("DeckPose")
        for i,m in active.models do
            if not m.Parent then m.Parent=workspace end
            local src=active.points[i] or deck.CFrame:ToObjectSpace(active.base*C(0,.85,-2))
            local mouth=base*C(0,3.05+(i-(count+1)*.5)*spec.height*scale,1.64)
            local dst=base*C(0,floor+(i-.5)*scale*spec.height*k,.40)
            local a=math.clamp((dt-releaseAt-.024*(i-1))/.325,0,1)
            local b=ease((dt-.005-.024*(i-1))/.242)
            if b<1 then
                local size=active.scale or sizeFor(spec,count)*2
                m:ScaleTo(size+(scale-size)*ease(a))
                local cf=src:Lerp(mouth,a)+V(0,math.sin(math.pi*a)*.69,0)
                m:PivotTo(deck.CFrame*cf:Lerp(dst,b)*A(math.sin(a*math.pi)*.57,0,0))
            else
                compress(m,deck.CFrame*dst,k,spread)
            end
        end
    end
    Run:BindToRenderStep("OceanHaul",Enum.RenderPriority.Camera.Value+23,function(delta)
        local t=workspace:GetServerTimeNow()
        if active then active.recovery=recoveryTime(t-active.at,active.recovery,delta) end
        for _,p in Players:GetPlayers() do present(p,t,delta) end
        kelp.render(firstPerson)
        gait.finishFrame()
        animateLoad(t)
        for _,m in drift:GetChildren() do
            if not m:IsA("Model") or not m.PrimaryPart then continue end
            local slot=m:GetAttribute("NetSlot")
            if m:GetAttribute("HookedBy") then
                tow(m)
            elseif slot then
                local caught=m:FindFirstChild("CaughtNet")
                local net=caught and caught.Value
                local anchor=net and cargo.netAnchor(net)
                local offset=m:GetAttribute("NetOffset")
                if anchor and offset then m:PivotTo(cargo.netPose(anchor,deck.CFrame,offset)) end
            elseif m:GetAttribute("Born") and not m:GetAttribute("Moored") then
                m:PivotTo(cargo.float(m,t))
            end
        end
    end)
end
