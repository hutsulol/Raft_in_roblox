-- Shared timeline. Only Salvage can credit a wallet. All 3D objects are local.
local CoinDrop={}
local press=require(script.Parent:WaitForChild("ClayPress"))
local pi=math.pi
local function ease(t)
    t=math.clamp(t,0,1)
    return t*t*(3-2*t)
end

-- Schedule in seconds from the start of compression. Large batches share denominations.
function CoinDrop.plan(amount,seed)
    local rng=Random.new(seed)
    local n=math.min(21,amount)
    local list=table.create(n)
    local phase=rng:NextNumber(0,2*pi)
    for i=1,n do
        local group=math.floor((i-1)/5)
        local release=1.58+.205*group+((i-1)%5)*.032+rng:NextNumber(0,.026)
        local flight=rng:NextNumber(.57,.71)
        local lift=release+flight+rng:NextNumber(.33,.56)
        local bearing=phase+i*2.39996323
        local reach=rng:NextNumber(.54,1)
        list[i]={
            value=math.floor(i*amount/n)-math.floor((i-1)*amount/n),
            release=release,flight=flight,lift=lift,arrival=lift+rng:NextNumber(.34,.45),
            x=math.cos(bearing)*reach*2.48,z=4.18+math.sin(bearing)*reach*.93,
            yaw=rng:NextNumber(-pi,pi),turn=(i%2==0 and 1 or -1)*rng:NextNumber(7,14),
            tip=rng:NextNumber(-.75,.75),arc=rng:NextNumber(.85,1.35),
            size=rng:NextNumber(.88,1.05)
        }
    end
    table.sort(list,function(a,b) return a.arrival<b.arrival end)
    return list
end

-- Keep each disc flat while it crosses the actual throat. Coordinates are
-- relative to Origin at the standard press size (Y .77 and depth .90).
local portX,portY=-.014*.94,1.923*.77
local feed=.140
local function outlet(d,t)
    local u=math.clamp(1+(t-d.release)/feed,0,1)
    local z=.75+1.45*u*(.48+.52*u)
    return Vector3.new(portX,portY,z),CFrame.Angles(0,d.yaw,0)*CFrame.Angles(0,0,pi*.5)
end

-- Closed-form motion in deck coordinates. Frame drops cannot skip the impact.
-- f is the time to the first hit. Subsequent impacts dissipate vertical velocity.
local function path(d,t)
    local age=t-d.release
    local f=d.flight
    local hit=age-f
    local u=math.clamp(age/f,0,1)
    local travel=u+.15*(1-math.exp(-math.max(0,hit)*9))
    local x=portX+(d.x-portX)*travel
    -- Clear the lip of the feed bin above the door before tumbling upwards.
    local z=2.20+(d.z-2.20)*travel+.55*(1-u)*(1-math.exp(-age*24))
    local tilt=(d.tip+d.turn*(1-u))*ease((age-.05)/.12)
    local h
    if hit<0 then
        -- y0 + vy*t - g*t^2/2, g = 54 studs/s^2
        h=(portY-d.size*.085-.025)*(1-u)+27*age*(f-age)
    else
        local bounce=.22+math.abs(d.tip)*.04
        local q=hit-bounce
        if q<0 then
            h=27*hit*(-q)
        elseif q<.102 then
            h=27*q*(.102-q)
        else
            h=0
        end
        tilt=d.tip*math.cos(hit*19)*math.exp(-hit*8)
    end
    -- Contact height of a tilted cylinder: no sinking into the deck on edge.
    h+=d.size*(.427*math.abs(math.sin(tilt))+.085*math.abs(math.cos(tilt)))
    local spin=d.yaw+math.min(age,f)*3.1+math.max(0,hit)*1.3
    return Vector3.new(x,h+.025,z),CFrame.Angles(0,spin,0)*CFrame.Angles(0,0,pi*.5+tilt)*CFrame.Angles(spin,0,0)
end

local rgb=Color3.fromRGB
local gold=rgb(255,201,22)
local hot=rgb(255,250,178)
local dark=rgb(26,19,32)
local pirate="rbxassetid://93617165412571"
local glow="rbxassetid://86843440590082"
local function panel(parent,x,y,w,h,color,round)
    local f=Instance.new("Frame")
    f.BorderSizePixel=0
    f.AnchorPoint=Vector2.new(.5,.5)
    f.Position=UDim2.fromScale(x,y)
    f.Size=UDim2.fromScale(w,h)
    f.BackgroundColor3=color
    if round then
        local r=Instance.new("UICorner")
        r.CornerRadius=UDim.new(round,0)
        r.Parent=f
    end
    f.Parent=parent
    return f
end
local function gradient(frame,top,bottom,rotation)
    local g=Instance.new("UIGradient")
    g.Color=ColorSequence.new(top,bottom)
    g.Rotation=rotation
    g.Parent=frame
end

-- Both dies and the pickup badge use the same Pirate crest as the wallet.
-- Fixed-resolution faces rotate with the coin and are occluded by world geometry.
local function stamp(parent)
    local face=panel(parent,.5,.5,1,1,dark,.5)
    local rim=panel(face,.5,.5,.961,.961,Color3.new(1,1,1),.5)
    local polish=Instance.new("UIGradient")
    polish.Rotation=52
    polish.Color=ColorSequence.new({
        ColorSequenceKeypoint.new(0,rgb(248,153,22)),
        ColorSequenceKeypoint.new(.19,rgb(255,255,221)),
        ColorSequenceKeypoint.new(.38,gold),
        ColorSequenceKeypoint.new(.66,rgb(181,74,7)),
        ColorSequenceKeypoint.new(.87,hot),
        ColorSequenceKeypoint.new(1,rgb(255,157,24)),
    })
    polish.Parent=rim
    local crest=Instance.new("ImageLabel")
    crest.Name="Pirate"
    crest.BackgroundTransparency=1
    crest.Size=UDim2.fromScale(.884,.884)
    crest.Position=UDim2.fromScale(.058,.058)
    crest.Image=pirate
    crest.ImageColor3=rgb(255,249,225)
    crest.Parent=rim
    local glint=panel(rim,.25,.109,.15,.035,rgb(255,255,244),.5)
    glint.Rotation=-32
    return face
end

local function mint()
    local p=Instance.new("Part")
    p.Name="PressGold"
    p.Anchored=true
    p.Massless=true
    p.CanCollide=false
    p.CanQuery=false
    p.CanTouch=false
    p.CastShadow=false
    p.EnableFluidForces=false
    p.Shape=Enum.PartType.Cylinder
    p.Material=Enum.Material.Neon
    p.Color=rgb(249,152,27)
    p.Size=Vector3.new(.17,.854,.854)
    local face=Instance.new("SurfaceGui")
    face.Face=Enum.NormalId.Right
    face.LightInfluence=0
    face.Brightness=1.12
    face.SizingMode=Enum.SurfaceGuiSizingMode.FixedSize
    face.CanvasSize=Vector2.new(160,160)
    face.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
    face.Active=false
    stamp(face)
    face.Parent=p
    local back=face:Clone()
    back.Face=Enum.NormalId.Left
    back.Parent=p
    -- One soft, depth-tested halo per pooled coin. No point lights or
    -- highlights that would show through the press, the deck or the player.
    local halo=Instance.new("BillboardGui")
    halo.Name="Halo"
    halo.LightInfluence=0
    halo.AlwaysOnTop=false
    halo.MaxDistance=72
    halo.StudsOffset=Vector3.new(0,0,-.17)
    local bloom=Instance.new("ImageLabel")
    bloom.Size=UDim2.fromScale(1,1)
    bloom.BackgroundTransparency=1
    bloom.Image=glow
    bloom.ImageColor3=rgb(255,175,40)
    bloom.ImageTransparency=.47
    bloom.Parent=halo
    halo.Parent=p
    return p
end

local function dustEmitter(parent)
    local puff=Instance.new("ParticleEmitter")
    puff.Name="GiltDust"
    puff.Enabled=false
    puff.Texture="rbxasset://textures/particles/sparkles_main.dds"
    puff.LightEmission=.85
    puff.LightInfluence=0
    puff.LockedToPart=true
    puff.Lifetime=NumberRange.new(.19,.34)
    puff.Color=ColorSequence.new(hot,rgb(255,154,33))
    puff.Size=NumberSequence.new(.62,.10)
    puff.Transparency=NumberSequence.new(.08,1)
    puff.Speed=NumberRange.new(1.7,3.8)
    puff.Rotation=NumberRange.new(0,360)
    puff.RotSpeed=NumberRange.new(-95,95)
    puff.SpreadAngle=Vector2.new(58,58)
    puff.Parent=parent
    return puff
end

local function rewardLabel(gui)
    local group=Instance.new("Frame")
    group.Name="CoinPickup"
    group.BackgroundTransparency=1
    group.AnchorPoint=Vector2.new(.5,.5)
    group.Size=UDim2.fromOffset(146,46)
    group.Visible=false
    local icon=Instance.new("Frame")
    icon.BackgroundTransparency=1
    icon.Position=UDim2.fromOffset(7,2)
    icon.Size=UDim2.fromOffset(42,42)
    icon.Rotation=-16
    icon.Parent=group
    stamp(icon)
    local number=Instance.new("TextLabel")
    number.BackgroundTransparency=1
    number.Position=UDim2.fromOffset(55,0)
    number.Size=UDim2.fromOffset(94,46)
    number.TextXAlignment=Enum.TextXAlignment.Left
    number.Font=Enum.Font.GothamBlack
    number.TextSize=37
    number.TextColor3=Color3.new(1,1,1)
    local outline=Instance.new("UIStroke")
    outline.Color=dark
    outline.Thickness=2.8
    outline.Parent=number
    gradient(number,rgb(255,255,190),gold,90)
    number.Parent=group
    local scale=Instance.new("UIScale")
    scale.Parent=group
    group.Parent=gui
    return group,number,scale
end

-- Original location recordings, mixed to the Workshop animation in soundbank.py.
-- One client pool, no additional traffic or objects created per payout.
local function pressAudio(mill,gui)
    local foley=require(script.Parent.Foley)
    local scale=mill:GetScale()/.94
    local function point(name,y,z)
        local at=Instance.new("Attachment")
        at.Name=name
        at.Position=Vector3.new(0,y,z)*scale
        at.Parent=mill.PrimaryPart
        return at
    end
    local piston=point("PistonAudio",2.65,0)
    local hatch=point("HatchAudio",portY,1.67)
    local preload={}
    local rng=Random.new()
    local function voice(name,at,level,count,spread)
        local pool={}
        for i=1,count do
            local file="Foley"..name..i
            local s=Instance.new("Sound")
            s.Name="Press"..name
            foley.bind(s,file,mill:GetAttribute(file.."SoundId"))
            s.RollOffMode=Enum.RollOffMode.InverseTapered
            s.RollOffMinDistance=13
            s.RollOffMaxDistance=if at then 69 else 40
            s.Parent=at or point("DeckAudio"..i,.11,4.18)
            pool[i]=s
            table.insert(preload,s)
        end
        local last
        return function(c,late)
            -- Reuse a free take before cutting a tail. Never repeat the last
            -- take unless it is the only one available during streaming.
            local first=rng:NextInteger(1,count)
            local pick,rank=nil,0
            for j=0,count-1 do
                local s=pool[(first+j-1)%count+1]
                if not s.IsLoaded then continue end
                local r=1+(if s==last then 0 else 2)+(if s.IsPlaying then 0 else 1)
                if r>rank then pick,rank=s,r end
                if rank==4 then break end
            end
            if not pick then return end
            last=pick
            pick:Stop()
            if c.position then pick.Parent.Position=c.position*scale end
            pick.Volume=level*c.gain*rng:NextNumber(.955,1.045)
            pick.PlaybackSpeed=c.speed*rng:NextNumber(1-spread,1+spread)
            foley.play(pick,if late>.045 then late*pick.PlaybackSpeed else 0)
        end
    end
    local load=voice("Feed",piston,.56,3,.046)
    local motor=voice("Hydraulic",piston,.39,3,.028)
    local stamp=voice("Stamp",piston,.79,3,.019)
    local materials={
        Log=voice("Wood",piston,.74,2,.043),
        Plastic=voice("Plastic",piston,.62,2,.059),
        Leaves=voice("Leaves",piston,.46,2,.068),
        Compost=voice("Compost",piston,.65,2,.053),
        Barrel=voice("Barrel",piston,.71,2,.037)
    }
    materials.Seaweed=materials.Leaves
    local open=voice("Latch",hatch,.41,2,.041)
    local close=voice("Shut",hatch,.34,2,.033)
    local spill=voice("Spill",hatch,.42,4,.065)
    local clink=voice("Clink",nil,.26,4,.058)
    local pickup=voice("Pickup",gui,.31,3,.028)
    local purse=voice("Purse",gui,.415,3,.013)
    task.spawn(foley.preload,preload)
    return function(list,mine,kind)
        local cues={}
        local function cue(t,play,speed,gain,position)
            table.insert(cues,{t=t,play=play,speed=speed or 1,gain=gain or 1,position=position})
        end
        local crunch=materials[kind]
        if crunch and kind~="Log" and kind~="Barrel" then
            cue(.045,crunch,1.34,.42)
        else cue(0,load) end
        if kind=="Compost" then
            for i=1,press.hits do
                local hit=press.impact(i)
                local opens,closes=press.hatchWindow(i)
                cue(hit-.69,motor,1.02-.034*i,.83)
                cue(hit-.26,stamp,1.07-.024*i,.69)
                cue(opens,open,1.08,.78)
                cue(hit-.09,crunch,1-.045*i,.92)
                cue(hit+press.flight-.035,crunch,.72+.03*i,.42)
                cue(closes,close,1.13,.91)
            end
        else
            cue(.249,motor)
            cue(.778,stamp,1,if crunch then .42 else 1)
            if crunch then cue(.79,crunch) end
            cue(1.14,open)
            local lastExit=0
            local lastCatch=list[#list].arrival
            local nextCatch,catches=0,0
            for _,d in list do
                lastExit=math.max(lastExit,d.release)
                cue(d.release-.045,spill,1+.065*d.tip)
                local hit=d.release+d.flight
                local pos=path(d,hit)
                cue(hit-.012,clink,1+.08*d.tip,1,pos)
                -- The catch has a short intake before contact. Keep room for one
                -- distinct, private pouch sound when the final coin reaches the player.
                if mine and d.arrival>=nextCatch and d.arrival<=lastCatch-.164 and catches<3 then
                    cue(d.arrival-.108,pickup,.93+.065*catches)
                    nextCatch=d.arrival+.167
                    catches+=1
                end
            end
            if mine then cue(lastCatch-.024,purse) end
            cue(lastExit+.105,close)
        end
        table.sort(cues,function(a,b) return a.t<b.t end)
        local index=1
        local nextSpill,nextClink=0,0
        return function(now)
            while cues[index] and cues[index].t<=now do
                local c=cues[index]
                index+=1
                local late=now-c.t
                -- Skip stale transients after a hitch. Seek longer machine cues.
                local window=if c.play==motor then .64 elseif c.play==stamp or c.play==load then .26 else .12
                if late>window then continue end
                if c.play==spill then
                    if now<nextSpill then continue end
                    if nextSpill>0 then c.gain=.72 end
                    nextSpill=now+.172
                elseif c.play==clink then
                    if now<nextClink then continue end
                    nextClink=now+.13
                end
                c.play(c,late)
            end
        end
    end
end

-- Batches never overlap: even the largest flight ends before the next ejection.
function CoinDrop.attach(mill,gui,remote)
    local players=game:GetService("Players")
    local run=game:GetService("RunService")
    local origin=mill.PrimaryPart
    local template=mint()
    local score=pressAudio(mill,gui)
    task.spawn(require(script.Parent:WaitForChild("PressFlow")),mill,score)
    local pool={}
    local group,label,pop=rewardLabel(gui)
    local current,queued
    local last=-math.huge
    local step
    local function take(index)
        local entry=pool[index]
        if not entry then
            local at=Instance.new("Attachment")
            at.Name="CoinImpact"
            at.Parent=origin
            entry={part=template:Clone(),at=at,puff=dustEmitter(at)}
            pool[index]=entry
        end
        return entry
    end
    local function stop()
        if step then step:Disconnect() step=nil end
        for _,e in pool do e.part.Parent=nil end
        group.Visible=false
        current=nil
    end
    local function render()
        local clock=workspace:GetServerTimeNow()
        -- Compression can start during the previous batch's last pickups.
        if current then current.audio(clock-current.start) end
        if queued then queued.audio(clock-queued.start) end
        if queued and clock>=queued.start+1.40 then
            current=queued
            queued=nil
            group.Visible=false
            for _,e in pool do e.part.Parent=nil end
        end
        local batch=current
        if not batch then return end
        local now=clock-batch.start
        local camera=workspace.CurrentCamera
        if not camera or now<1.44 then return end
        local base=origin.CFrame
        local ratio=mill:GetScale()/.94
        local viewer=base:PointToObjectSpace(camera.CFrame.Position)/ratio
        local owner=players:GetPlayerByUserId(batch.id)
        local root=owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
        if root then batch.target=base:PointToObjectSpace(root.Position+Vector3.new(0,.35,0))/ratio end
        local target=batch.target
        local near=viewer.Magnitude<115
        for index,d in batch.list do
            if now<d.release-feed or d.done then continue end
            if now>=d.arrival then
                d.done=true
                if pool[index] then pool[index].part.Parent=nil end
                batch.total+=d.value
                batch.lastPickup=now
                if batch.mine then label.Text="+"..batch.total end
                continue
            end
            if not near then
                if pool[index] then pool[index].part.Parent=nil end
                continue
            end
            local e=take(index)
            local p=e.part
            local pos,rotation
            if now<d.release then
                pos,rotation=outlet(d,now)
            else
                pos,rotation=path(d,math.min(now,d.lift))
            end
            if not d.impact and now>=d.release+d.flight then
                d.impact=true
                if now<d.lift then
                    e.at.Position=pos*ratio
                    e.puff:Emit(2)
                end
            end
            local size=d.size*ratio
            if now>=d.lift then
                local u=math.clamp((now-d.lift)/(d.arrival-d.lift),0,1)
                local dir=target-pos
                local side=Vector3.new(-dir.Z,0,dir.X)
                local bend=math.sin(pi*u)
                -- Pull up from the deck first. Continuously track the collector, even on a turn.
                pos=pos:Lerp(target,u*u*(2-u))+Vector3.yAxis*(bend*(d.arc+1.05*u))
                    +side*(bend*.085*d.tip)
                -- Present the crest upright during pickup, including top-down views.
                local normal=viewer-pos
                if normal.Magnitude>.01 then
                    local up=base:VectorToObjectSpace(camera.CFrame.UpVector)
                    local across=normal.Unit:Cross(up)
                    if across.Magnitude>.01 then
                        local face=CFrame.fromMatrix(Vector3.zero,normal.Unit,across.Unit:Cross(normal.Unit))
                        rotation=rotation:Lerp(face*CFrame.Angles(.18*d.tip,0,0),ease(u*1.85))
                    end
                end
                size*=1-.96*ease((u-.83)/.17)
            end
            -- Stop short of the near plane, especially in first person.
            local distance=(viewer-pos).Magnitude
            size*=ease((distance-.62)/1.32)
            if size<.07 then
                p.Parent=nil
            else
                if not d.previous or math.abs(d.previous-size)>.004 then
                    p.Size=template.Size*size
                    p.Halo.Size=UDim2.fromScale(2.15*size,2.15*size)
                    d.previous=size
                end
                p.CFrame=base*CFrame.new(pos*ratio)*rotation
                if not p.Parent then p.Parent=workspace end
            end
        end
        if batch.mine and batch.lastPickup then
            local since=now-batch.lastPickup
            local drift=ease((since-.08)/.63)
            pop.Scale=math.clamp(camera.ViewportSize.Y/650,.66,1)
                *(1+.15*math.sin(math.min(since/.14,1)*pi))*(1-ease((since-.53)/.22))
            group.Position=UDim2.new(.5,0,.36,-57*drift)
            group.Visible=since<.75
        end
        if not queued and now>=batch.finish and (not batch.mine or now-batch.lastPickup>=.75) then stop() end
    end
    local listen=remote.OnClientEvent:Connect(function(tag,id,amount,start,seed,kind)
        if tag~="CoinDrop" or start<=last then return end
        last=start
        local list=CoinDrop.plan(amount,seed)
        queued={list=list,id=id,mine=id==players.LocalPlayer.UserId,start=start,
            finish=list[#list].arrival,total=0,target=Vector3.new(0,3.35,7)}
        queued.audio=score(list,queued.mine,kind)
        if not step then step=run.RenderStepped:Connect(render) end
    end)
    mill.Destroying:Connect(function()
        listen:Disconnect()
        stop()
        for _,e in pool do e.part:Destroy() e.at:Destroy() end
        template:Destroy()
        group:Destroy()
    end)
end
return CoinDrop
