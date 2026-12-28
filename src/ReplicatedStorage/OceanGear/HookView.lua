-- Client art follows the server's cast. Never weld a prop to a character or raft.
local players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local input=game:GetService("UserInputService")
local sys=game:GetService("GuiService")
local me=players.LocalPlayer
local mill=script.Parent
local trade=mill.Trade
local art=require(mill.HookModel)
local hooks=require(mill.HookStats)
local mining=require(mill:WaitForChild("ReefStrike"))
local stroke=require(mill.HaulStroke)
local audio=require(mill.HookAudio)
local Rope=require(mill.HookRope)
local Wake=require(mill.HookWake)
local wash=require(me.PlayerScripts:WaitForChild("Wash"))
local cargo=require(mill.Cargo)
local lines=workspace:WaitForChild("FishingLines")
local wave=require(RS.Swell)
local gait=require(RS.FirstPerson)
local swap=require(mill.Equip)
local rig=require(mill.ArmIK)
local V,C,A=Vector3.new,CFrame.new,CFrame.Angles
local up=Vector3.yAxis
local flat=V(1,0,1)
local function ease(x)
    x=math.clamp(x,0,1)
    return x*x*(3-2*x)
end
local function newProp(p,tool)
    local f=Instance.new("Folder")
    f.Name="Hook_"..p.UserId
    f.Parent=workspace
    local shape=art[tool.Name] or art
    return {folder=f,tool=tool,shape=shape,stats=hooks[tool.Name],hook=shape.hook(),
        coil=art.coil(),rope=Rope.new(),wake=Wake.new(),born=time()}
end
local function destroy(prop)
    audio.release(prop)
    prop.rope:destroy()
    prop.wake:destroy()
    prop.hook:Destroy()
    prop.coil:Destroy()
    prop.folder:Destroy()
end
local function aimPoint(first)
    local cam=workspace.CurrentCamera
    local xy=if first or input.TouchEnabled and not input.MouseEnabled then cam.ViewportSize*.5 else input:GetMouseLocation()
    local ray=cam:ViewportPointToRay(xy.X,xy.Y)
    local distance=if ray.Direction.Y<-.002 then math.clamp(((workspace:GetAttribute("WaterY") or 0)-ray.Origin.Y)/ray.Direction.Y,1,190) else 190
    local target=ray.Origin+ray.Direction*distance
    -- Prefer the visible top of floating loot over a distant water intersection.
    local best=math.huge
    for _,m in workspace.Flotsam:GetChildren() do
        if not m.PrimaryPart or not m:GetAttribute("Velocity") or m:GetAttribute("HookedBy") or m:GetAttribute("Moored") or m:GetAttribute("NetSlot") then continue end
        local pos=m.PrimaryPart.Position
        local d=pos-ray.Origin
        local depth=ray.Direction:Dot(d)
        if depth<1 or depth>140 then continue end
        local miss=(d-ray.Direction*depth).Magnitude
        if miss<math.min(2.85,cargo.types[m.Name].width*.37+.64) and miss<best then
            best=miss
            target=pos+m:GetAttribute("Velocity")*(.25+.012*depth)
        end
    end
    return target
end
-- The centre of the transparent glass stays on the raycast point.
local function miningLens(gui)
    local icon=Instance.new("Frame")
    icon.Name="MiningLens"
    icon.Size=UDim2.fromOffset(48,48)
    icon.AnchorPoint=Vector2.new(.5,.5)
    icon.BackgroundTransparency=1
    icon.Visible=false
    icon.Parent=gui
    local ink=Color3.fromHex("102943")
    local ivory=Color3.fromHex("FFF0BC")
    local gold=Color3.fromHex("F4AD40")
    local function shape(name,x,y,width,height,angle,color,z)
        local f=Instance.new("Frame")
        f.Name=name
        f.AnchorPoint=Vector2.new(.5,.5)
        f.Position=UDim2.new(.5,x,.5,y)
        f.Size=UDim2.fromOffset(width,height)
        f.Rotation=angle
        f.BackgroundColor3=color
        f.BorderSizePixel=0
        f.ZIndex=z
        Instance.new("UICorner",f).CornerRadius=UDim.new(.5,0)
        f.Parent=icon
        return f
    end
    local function ring(diameter,thickness,color)
        local rim=shape("Rim",0,0,diameter,diameter,0,color,3)
        rim.BackgroundTransparency=1
        local stroke=Instance.new("UIStroke")
        stroke.Color=color
        stroke.Thickness=thickness
        stroke.Parent=rim
    end
    shape("GripEdge",14,18,12,22,-38,ink,1)
    shape("Grip",14,18,8,18,-38,gold,2)
    shape("GripLight",13,19,3,14,-38,ivory,2)
    shape("Glass",0,0,22,22,0,Color3.fromHex("68DFFF"),2).BackgroundTransparency=.82
    ring(22,7,ink)
    ring(25,4,ivory)
    shape("Reflection",-5,-5,7,2,-42,Color3.new(1,1,1),4)
    -- A small glint on the rim leaves the target visible through the lens.
    shape("Glint",-14,7,3,17,0,ivory,4)
    shape("Glint",-14,7,15,3,0,ivory,4)
    shape("Glint",-14,7,7,7,45,ivory,4).UICorner.CornerRadius=UDim.new(0,1)
    return icon
end
local function meter()
    local g=Instance.new("ScreenGui")
    g.Name="HookAim"
    g.IgnoreGuiInset=true
    g.ResetOnSpawn=false
    g.DisplayOrder=8
    g.Enabled=false
    g.Parent=me.PlayerGui
    local center=Instance.new("Frame",g)
    center.AnchorPoint=Vector2.new(.5,.5)
    center.Size=UDim2.fromOffset(5,5)
    center.BackgroundColor3=Color3.new(1,1,1)
    center.BorderSizePixel=0
    Instance.new("UICorner",center).CornerRadius=UDim.new(1,0)
    local pieces={}
    for i=1,36 do
        local a=(i-1)*math.pi/18
        local mark=Instance.new("Frame",center)
        mark.AnchorPoint=Vector2.new(.5,.5)
        mark.BorderSizePixel=0
        mark.Position=UDim2.new(.5,math.sin(a)*18,.5,-math.cos(a)*18)
        mark.Rotation=math.deg(a)
        mark.Size=UDim2.fromOffset(3.35,2.4)
        pieces[i]=mark
    end
    -- Кольцо вокруг точки. С пальцем без дела остаётся одна точка прицела.
    local ringOn=true
    local function ring(on)
        if ringOn==on then return end
        ringOn=on
        for _,b in pieces do b.Visible=on end
    end
    local info=Instance.new("TextLabel",g)
    info.Position=UDim2.new(.5,0,1,-144)
    info.AnchorPoint=Vector2.new(.5,1)
    info.Size=UDim2.fromOffset(290,28)
    info.BackgroundColor3=Color3.fromHex("0F2E47")
    info.BackgroundTransparency=.24
    info.TextColor3=Color3.fromHex("FFEBB8")
    info.Font=Enum.Font.GothamMedium
    info.TextSize=14
    Instance.new("UICorner",info)
    local lens=miningLens(g)
    local last=-1
    local restoreMouse=false
    local function hidePointer(hide)
        if hide and not restoreMouse and input.MouseIconEnabled then
            input.MouseIconEnabled=false
            restoreMouse=true
        elseif not hide and restoreMouse then
            input.MouseIconEnabled=true
            restoreMouse=false
        end
    end
    g.Destroying:Connect(function() hidePointer(false) end)
    return function(show,first,charge,caption,ore,dig)
        g.Enabled=show
        hidePointer(show and (ore or dig) and input.MouseEnabled)
        if not show then return end
        local hud=me.PlayerGui:FindFirstChild("HotbarGui")
        local bar=hud and hud:FindFirstChild("Hotbar")
        if bar and bar.AbsolutePosition.Y>0 then
            info.Position=UDim2.new(.5,0,0,bar.AbsolutePosition.Y-10)
        end
        local pt=input:GetMouseLocation()
        center.Position=if first or not input.MouseEnabled then UDim2.fromScale(.5,.5) else UDim2.fromOffset(pt.X,pt.Y)
        -- На телефоне вместо лупы точка с кольцом: кольцо и заполняется добычей.
        local finger=input.TouchEnabled and not input.MouseEnabled
        lens.Visible=ore~=nil and not dig and not finger
        center.Visible=not lens.Visible
        local near=finger and (ore~=nil or dig~=nil)
        ring(not finger or near or charge>0)
        if near then
            info.AnchorPoint,info.Position=Vector2.new(.5,0),UDim2.new(.5,0,.5,30)
        else
            info.AnchorPoint=Vector2.new(.5,1)
        end
        if lens.Visible then lens.Position=center.Position end
        local amount=math.floor(36*charge)
        if amount~=last then
            for i,b in pieces do
                b.BackgroundTransparency=if i<=amount then .04 else .48
                b.BackgroundColor3=if i<=amount then Color3.fromHex("FFD166") else Color3.new(1,1,1)
            end
            last=amount
        end
        info.Visible=caption~=nil
        info.Text=caption or ""
    end
end
return function(gui,avatar,firstPerson)
    local held={}
    local screen=meter()
    local winding,reeling,released
    local function blocked()
        return me:GetAttribute("BackpackVisible") or sys.MenuIsOpen or input:GetFocusedTextBox()
    end
    local function send(action) trade:FireServer("Line",action) end
    local function cancel()
        mining.stop()
        winding,reeling,released=nil,nil,nil
        send("Cancel")
    end
    local function begin()
        local ch,root=avatar(me)
        if blocked() or not me:GetAttribute("HookEquipped") or not ch or swap.busy() then return end
        local marker=lines:FindFirstChild(tostring(me.UserId))
        if not marker and not winding and mining.press(root,firstPerson()) then return end
        if released or (marker and marker:GetAttribute("Start")) then
            reeling=true
            send("Reel")
        elseif not winding then
            winding=time()
            send("Wind")
        end
    end
    local function stop()
        mining.stop()
        if winding then
            if blocked() or swap.busy() then cancel() return end
            winding=nil
            released=time()
            send(aimPoint(firstPerson()))
        elseif reeling then
            reeling=nil
            send("Stop")
        end
    end
    local function trigger(k)
        return k.UserInputType==Enum.UserInputType.MouseButton1 or k.KeyCode==Enum.KeyCode.ButtonR2
    end
    input.InputBegan:Connect(function(k,used)
        if used or not me:GetAttribute("HookEquipped") then return end
        if trigger(k) then begin()
        elseif k.KeyCode==Enum.KeyCode.Q or k.KeyCode==Enum.KeyCode.ButtonB then cancel() end
    end)
    input.InputEnded:Connect(function(k) if trigger(k) then stop() end end)
    input.WindowFocusReleased:Connect(function()
        if winding or reeling then cancel() else mining.stop() end
    end)
    me:GetAttributeChangedSignal("HookEquipped"):Connect(function()
        if not me:GetAttribute("HookEquipped") then cancel() end
    end)
    local touch=Instance.new("TextButton",gui)
    touch.Visible=false
    -- Большая круглая кнопка над прыжком, под большим пальцем: точка в центре
    -- экрана целится, палец только держит. То же место, что у перезарядки.
    touch.Name="HookAction"
    touch.AutoButtonColor=false
    touch.Position=UDim2.new(1,-176,1,-192)
    touch.Size=UDim2.fromOffset(80,80)
    touch.TextColor3=Color3.new(1,1,1)
    touch.BackgroundColor3=Color3.fromHex("124366")
    touch.BackgroundTransparency=.35
    touch.Font=Enum.Font.GothamBlack
    touch.TextScaled=true
    local pad=Instance.new("UIPadding",touch)
    pad.PaddingLeft,pad.PaddingRight=UDim.new(.1,0),UDim.new(.1,0)
    pad.PaddingTop,pad.PaddingBottom=UDim.new(.3,0),UDim.new(.3,0)
    Instance.new("UITextSizeConstraint",touch).MaxTextSize=17
    Instance.new("UICorner",touch).CornerRadius=UDim.new(1,0)
    local rim=Instance.new("UIStroke",touch)
    rim.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
    rim.Thickness=2.5
    rim.Color=Color3.new(1,1,1)
    rim.Transparency=.25
    local gold=Color3.fromHex("FFD166")
    require(game:GetService("ReplicatedStorage").HudScale).actionSlot(touch)
    local function dress(text,hot,down)
        if touch.Text~=text then touch.Text=text end
        rim.Color=if hot then gold else Color3.new(1,1,1)
        touch.BackgroundTransparency=if down then .1 else .35
    end
    touch.InputBegan:Connect(function(k) if k.UserInputType==Enum.UserInputType.Touch then begin() end end)
    touch.InputEnded:Connect(function(k) if k.UserInputType==Enum.UserInputType.Touch then stop() end end)
    local saved={}
    Run.PreAnimation:Connect(function()
        for j,c in saved do if j.Parent then j.Transform=c end end
        table.clear(saved)
    end)
    Run.PreSimulation:Connect(function()
        for p,v in held do
            local ch,root=avatar(p)
            if not ch or not v.right then continue end
            local upper=ch:FindFirstChild("UpperTorso")
            local chest,offset
            if upper and v.stroke then
                chest,offset=rig.braceSwimmer(upper,root,v.stroke,saved)
            end
            for _,side in {"Right","Left"} do
                local cf=if side=="Right" then v.right else v.left
                local sign=if side=="Right" then 1 else -1
                local goal=root.CFrame*cf*A(math.pi/2,0,-.48*sign)
                local rest=if side=="Right" then v.relax else 0
                if upper then
                    chest=chest or upper.CFrame
                    if offset then goal+=offset end
                    if side=="Left" and v.mineHold then
                        local braced=chest*C(-1.32,-.42,-1.15)*A(math.pi/2,0,.48)
                        goal=goal:Lerp(braced,v.mineHold)
                    end
                    if rest<1 then rig.bendArm(upper,side,goal,chest,saved,v.mineHold,side=="Right" and v.stroke) end
                    -- After release the right hand has no target. Blend out
                    -- the whole chain in joint space, including wrist twist.
                    if rest>0 then
                        local function relaxJoint(part,name,rotation)
                            local limb=ch:FindFirstChild(part)
                            local j=limb and (limb:FindFirstChild(name) or ch:FindFirstChild(name,true))
                            if not j or not (j:IsA("Motor6D") or j:IsA("AnimationConstraint")) then return end
                            saved[j]=saved[j] or j.Transform
                            j.Transform=j.Transform:Lerp(rotation,rest)
                        end
                        relaxJoint("RightUpperArm","RightShoulder",A(.06+v.sway,0,.105))
                        relaxJoint("RightLowerArm","RightElbow",A(.21,0,0))
                        relaxJoint("RightHand","RightWrist",A(0,0,-.035))
                    end
                else
                    local torso=ch:FindFirstChild("Torso")
                    local j=torso and torso:FindFirstChild(side.." Shoulder")
                    if j then
                        saved[j]=j.Transform
                        j.Transform=j.Transform*A(0,0,sign*(1.12+.6*cf.Y)*(1-rest))
                    end
                end
            end
            if p==me then swap.blendArms(saved) end
        end
    end)
    -- Use the same signed yaw and vehicle guards as PlayerView. No camera
    -- writes, motor constraints or persistent changes to Humanoid.AutoRotate.
    local function faceLine(ch,root,point,dt)
        local h=ch:FindFirstChildOfClass("Humanoid")
        local assembly=root.AssemblyRootPart
        if not h or h.SeatPart or h.Sit or h.PlatformStand or root.Anchored or h.MoveDirection.Magnitude>.05
            or root.CFrame.UpVector.Y<.64 or (assembly and not assembly:IsDescendantOf(ch)) then return end
        local d=(point-root.Position)*flat
        if d.Magnitude<3 then return end
        local forward=(root.CFrame.LookVector*flat).Unit
        local a=math.atan2(forward:Cross(d.Unit).Y,forward:Dot(d.Unit))
        if math.abs(a)<.003 then return end
        local yaw=math.clamp(a*(1-math.exp(-14*dt)),-dt*9,dt*9)
        root.CFrame=CFrame.lookAt(root.Position,root.Position+forward)*A(0,yaw,0)
    end
    local function pose(p,v,ch,root,t,dt,first)
        local marker=lines:FindFirstChild(tostring(p.UserId))
        local dig=not marker and mining.sample(p,t)
        v.mineHold=dig and dig.hold
        local start=marker and marker:GetAttribute("Start")
        local wind=marker and marker:GetAttribute("WindAt")
        local flight=start and marker:GetAttribute("Duration")
        local age=if start then t-start else 0
        local cast=flight and age>=0
        local own=p==me
        -- Start the local follow-through at the last visible hand pose even
        -- when the server's Start arrives several display frames into flight.
        if cast and own then
            if v.cast~=start then
                v.catchUp=if first and age<math.min(.18,flight*.45) then age else 0
            end
            local lag=v.catchUp or 0
            age-=lag*(1-ease((age-lag)/math.min(.29,flight-lag)))
        end
        local charge=if own and winding then math.min(1,(time()-winding)/1.05)
            elseif wind and not cast then math.clamp((t-wind)/1.05,0,1) else 0
        if own and not first and not blocked() and not swap.busy() then
            local point=if winding then aimPoint(false)
                elseif cast then (if age<flight then marker:GetAttribute("Target") else marker.Position)
                else nil
            if point then faceLine(ch,root,point,dt) end
        end
        local pullAt=cast and (not own or reeling) and marker:GetAttribute("PullAt")
        local pull=typeof(pullAt)=="number"
        local windup=if cast then (1-ease(age/.18))*math.clamp((start-wind)/.62,0,1) else ease(charge*2.15)
        local reach=if cast then ease(age/.13)*(1-ease((age-.15)/.41)) else 0
        local recover=if first then math.exp(-dt*17) else 0
        local relax=if cast then ease((age-.18)/.37) else (v.relax or 0)*recover
        if relax<.001 then relax=0 end
        local sway=math.sin(time()*3.5)*.021
        v.relax,v.sway=relax,sway
        local lower=if own then 0 else 1-ease((time()-v.born)/.27)
        local phase,cycle,fraction=0,0,0
        if pull then
            local progress,_,index,u=stroke((t-pullAt)*v.stats.rate)
            phase,cycle,fraction=progress,index,u
        end
        local listener=if own then nil else root
        v.grab=if pull then phase else (v.grab or 0)*math.exp(-dt*12)
        local draw=v.grab
        local extend=if cast then ease(age/.28) else (v.extend or 0)*recover
        v.extend=extend
        -- The throwing arm follows through, then drops clear of the line.
        -- Only the hand containing the coil takes up slack.
        local right=C(.82+.26*windup-.21*reach,-.37+sway+.41*windup+.28*reach-lower-1.42*relax,
            -1.62+.6*windup-.58*reach+.53*relax)
        local left=C(-.72+.21*extend-.18*draw,-.455-sway+.16*extend-.30*draw-lower,
            -1.69-.39*extend+.81*draw)
        v.right=C(1.33+.36*windup-.45*reach+.06*relax,-.13+1.62*windup+.71*reach-.52*relax,
            -1.22+1.58*windup-.84*reach+1.07*relax)
        v.left=C(-1.34+.61*extend-.46*draw,-.66+1.03*extend-.62*draw,-.96-1.09*extend+1.29*draw)
        local view=first and gait.view(ch)
        v.stroke=not view and dig
        if dig then right,left=mining.hands(dig,root,v,right,left,view) end
        if own then
            local fold=swap.fold()
            v.right+=V(.08,-.68,.37)*fold
            v.left+=V(-.06,-.35,.24)*fold
            if first then
                -- The crowbar elbow sits outside the grip. Keep it inside the frame
                -- on narrower screens by moving the wrist and tool together.
                if v.shape==art.MetalHook then
                    local size=workspace.CurrentCamera.ViewportSize
                    local inset=math.clamp(1.65-size.X/math.max(1,size.Y),0,.65)
                    right+=V(-.09-inset*.33,0,-.17-inset*.33)*(if dig then 1-dig.strike else 1)
                end
                right=swap.grip(right,1)
                left=swap.grip(left,-1)
            end
        end
        if view then
            local wrist=if dig then .52*dig.cock-.31*dig.snap else 0
            view.right(right*A(.33+.9*windup-.52*reach+wrist,.34,-.16-.37*wrist))
            view.left(left*A(.17+.16*draw,-.25,.25))
            right=view.project(right)
            left=view.project(left)
        else
            local function hand(side,target)
                local hand=ch:FindFirstChild(side.."Hand")
                if hand then return C(hand.Position)*root.CFrame.Rotation end
                local limb=ch:FindFirstChild(side.." Arm")
                if limb then return C(limb.CFrame*V(0,-.85,0))*root.CFrame.Rotation end
                return root.CFrame*target
            end
            right=hand("Right",v.right)
            left=hand("Left",v.left)
        end
        local unit=if view then view.scale else 1
        local scale=if view then .77*unit else 1.36
        if v.scale~=scale then v.coil:ScaleTo(scale) v.scale=scale end
        if not v.coil.Parent then v.coil.Parent=v.folder end
        local coil=left*C(.03*unit,.04*unit,-.067*unit)*A(.14+.24*draw,.49-.13*extend,.19-.34*draw)
        v.coil:PivotTo(coil)
        local grip=right*C(0,.01*unit,-.065*unit)*A(.08+.96*windup,if view then -.51 else -1.18,-.08-.66*windup)
        if dig then grip=mining.grip(dig,v,grip,view) end
        local from=coil.Position
        local dip=if view then .063*unit else .13
        local cut,entry
        if cast then
            local launchBlend=ease(age/.14)
            scale+= (1.36-scale)*launchBlend
            local target=marker:GetAttribute("Target")
            local a=math.min(1,age/flight)
            local pos
            -- A replicated Position may still be up in the air for a few
            -- frames after flight ends. Hold the projected contact until
            -- the server transitions to the water instead of bouncing back.
            if a<1 or not marker:GetAttribute("Landed") then
                local y=if a==1 and wash.heightAt then wash.heightAt(target) else wave(target.X,target.Z,t)
                pos=marker:GetAttribute("Origin"):Lerp(target+up*(y+.12),a)+up*(4*a*(1-a)*marker:GetAttribute("Height"))
            else
                pos=if v.landed then v.pos:Lerp(marker.Position,1-math.exp(-dt*39)) else marker.Position
            end
            local d=(root.Position-pos)*flat
            v.dir=if d.Magnitude>.01 then d.Unit else Vector3.zAxis
            -- Aim the bevel downward before contact, including on short casts.
            -- The point, not the mesh pivot, tracks the server water contact.
            -- A crowbar's bend comes back toward the grip. Keep the rope eye above water.
            local tilt=if v.shape==art.MetalHook then .085 else .3
            local side=math.sqrt(1-tilt*tilt)
            local rot=CFrame.fromMatrix(Vector3.zero,up*side+v.dir*tilt,up*tilt-v.dir*side)
            if v.cast~=start then
                v.cast=start
                v.landed=false
                if age<math.min(.43,flight) then audio.cast(v,listener,math.clamp((start-wind)/1.05,0,1)) end
                v.release=if view and v.localGrip then view.eye*v.localGrip else v.idle or grip
            end
            local wet=pos-up*(if v.shape==art.MetalHook then .26 else .355)
            local down=C(wet)*rot*C(-v.shape.tip*scale)
            local launch=C(pos)*v.release.Rotation
            grip=v.release:Lerp(launch,launchBlend):Lerp(down,ease(a/.83))
            if a>=1 then
                local surface=if wash.heightAt then wash.heightAt(pos) else wave(pos.X,pos.Z,t)
                if pos.Y<surface+.51 then
                    entry=not v.landed and age-flight<.35
                    if pull or entry then cut=pos*flat+up*(surface+.055) end
                    v.landed=true
                end
            end
            v.pos=pos
            local length=(pos-from).Magnitude
            local slack=if age>flight then .41-.36*ease((length-v.stats.line+11)/10) else 1
            dip=math.min(3.35,length*.082)*(if pull then .045+.12*(1-draw) else slack)
        else
            v.idle=grip
            v.localGrip=if view then view.eye:ToObjectSpace(grip) else nil
            v.pos=nil
            v.landed=false
        end
        if v.hookScale~=scale then v.hook:ScaleTo(scale) v.hookScale=scale end
        if not v.hook.Parent then v.hook.Parent=v.folder end
        v.hook:PivotTo(grip)
        local dest=grip*(v.shape.eye*scale)
        local radius=if view then .023*unit else .043
        v.rope:draw(v.folder,from,dest,dip,radius,if cast then .053 else radius)
        v.wake:step(v.folder,t,cut,v.dir,entry and cut~=nil)
        if entry then audio.entry(cut) end
        local count=marker and marker:GetAttribute("Count") or 0
        audio.stroke(v,listener,pullAt,cycle,fraction,count)
        if own then
            if not marker and released and time()-released>.24 then released,reeling=nil,nil end
            if blocked() and (winding or reeling) then cancel() end
            local caption=if cast then ("Тяни  ·  ЛКМ     Улов  %d     Q  Отмена"):format(count)
                elseif winding then "Отпусти, чтобы бросить" else "Зажми ЛКМ для заброса"
            if input.TouchEnabled and not input.MouseEnabled then caption=if cast then "Улов  ·  "..count elseif winding then "Отпусти, чтобы бросить" else nil end
            local ready=not blocked() and not swap.busy() and me:GetAttribute("HookEquipped")==true
            local dive=not marker and not winding and mining.under(root)
            local ore=if dive then mining.aim(root,first) else nil
            if dive then
                caption=if ore then mining.label(ore) else nil
                charge=if dig then dig.progress else 0
            end
            if not ready or (dig and ore~=dig.node) then mining.stop() end
            screen(ready,first,charge,caption,ore,dig)
            touch.Visible=input.TouchEnabled and ready
            -- Навёлся на породу — кнопка сама говорит «Держи», как и кольцо в центре.
            dress(if ore then "ДЕРЖИ" elseif dive then "ДОБЫТЬ" elseif cast then "ТЯНИ"
                elseif winding then "ОТПУСТИ" else "БРОСОК",
                ore~=nil or winding~=nil,winding~=nil or reeling~=nil or dig~=nil)
        end
    end
    players.PlayerRemoving:Connect(function(p) if held[p] then destroy(held[p]) held[p]=nil end end)
    -- After OceanNearPlane has finalized the eye position at the waterline.
    Run:BindToRenderStep("OceanHook",Enum.RenderPriority.Camera.Value+22,function(dt)
        local now=workspace:GetServerTimeNow()
        for _,p in players:GetPlayers() do
            local ch,root=avatar(p)
            local tool=if p==me then swap.hook() else ch and p:GetAttribute("HookEquipped") and ch:FindFirstChildOfClass("Tool")
            if ch and tool and hooks[tool.Name] then
                if held[p] and held[p].tool~=tool then
                    destroy(held[p])
                    held[p]=nil
                    if p==me then cancel() end
                end
                if not held[p] then held[p]=newProp(p,tool) end
                pose(p,held[p],ch,root,now,dt,p==me and firstPerson())
            elseif held[p] then
                destroy(held[p])
                held[p]=nil
                if p==me then screen(false) touch.Visible=false cancel() end
            end
        end
    end)
    return function(m)
        local p=players:GetPlayerByUserId(m:GetAttribute("HookedBy"))
        local v=p and held[p]
        if v and v.pos then m:PivotTo(cargo.towed(m,v.pos,v.dir,m:GetAttribute("HookIndex") or 1)) end
    end
end
