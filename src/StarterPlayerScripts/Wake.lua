-- Roblox adapter for the four saved Niagara emitters. Contacts trigger short
-- bursts. Ballistic particles are integrated in world space until re-entry.
local rs=game:GetService("ReplicatedStorage")
local cfg=require(rs:WaitForChild("Surf"))
local maps=require(rs:WaitForChild("SeaMaps"))
local wave=require(rs:WaitForChild("Swell"))
local wash=require(script.Parent:WaitForChild("Wash"))
local assets=game:GetService("AssetService")
local run=game:GetService("RunService")
local content=game:GetService("ContentProvider")
local rng=Random.new()
local up=Vector3.yAxis
local player=game:GetService("Players").LocalPlayer
local function nearEyes()
    local cam=workspace.CurrentCamera
    local head=player.Character and player.Character:FindFirstChild("Head")
    if not cam or not head then return false end
    return (head.Position-cam.CFrame.Position).Magnitude<2.6
        or (cam.CameraType==Enum.CameraType.Custom and (player.CameraMode==Enum.CameraMode.LockFirstPerson
            or (cam.Focus.Position-cam.CFrame.Position).Magnitude<1))
end
local function plane(p,t)
    if wash.heightAt then return wash.heightAt(p) end
    return wave(p.X,p.Z,t)
end
local function prepare(node,name)
    node.Name=name
    node.Anchored=true
    node.CanCollide,node.CanTouch,node.CanQuery,node.CastShadow=false,false,false,false
end
local function between(a,b)
    return math.lerp(a,b,rng:NextNumber())
end
local function launch(d,p,scale)
    local angle=between(0,math.pi*2)
    local offset=Vector3.new(math.cos(angle),0,math.sin(angle))*d.radius*math.sqrt(rng:NextNumber())*scale
    local low,high=d.low,d.high
    local velocity=Vector3.new(between(low.X,high.X),between(low.Y,high.Y),between(low.Z,high.Z))*scale
    return {start=p+offset,v=velocity,a=d.force,age=0,life=between(d.life.Min,d.life.Max),size=d.size*scale}
end
local function count(d,seconds)
    return math.max(1,math.round(d.rate*seconds))
end
local function source(name,texture)
    local node=Instance.new("Part")
    prepare(node,name)
    node.Size=Vector3.one*.08
    node.Transparency=1
    local e=Instance.new("ParticleEmitter")
    e.Name=name
    e.Texture=maps[texture]
    e.Rate=0
    e.LightInfluence=.1
    e.LockedToPart=false
    e.Parent=node
    node.Parent=workspace
    return node,e
end
local fan,sheet=source("Crown",cfg.Crown.texture)
local air,bubbles=source("Bubbles","Spray")
bubbles.Size=NumberSequence.new(.04,.087)
bubbles.Lifetime=NumberRange.new(.58,.93)
bubbles.Speed=NumberRange.new(.7,1.9)
bubbles.Acceleration=up*3.1
bubbles.SpreadAngle=Vector2.one*47
bubbles.Transparency=NumberSequence.new(.77,1)
sheet.Lifetime=cfg.Crown.life
sheet.Acceleration=cfg.Crown.force
sheet.Speed=NumberRange.new(cfg.Crown.low.Y,cfg.Crown.high.Y)
sheet.SpreadAngle=Vector2.one*47
sheet.Rotation=NumberRange.new(-16,16)
sheet.RotSpeed=NumberRange.new(-14,14)
sheet.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.1,.64),
    NumberSequenceKeypoint.new(.48,.77),NumberSequenceKeypoint.new(1,1)})
local function crown(p,k)
    if nearEyes() or content:GetAssetFetchStatus(sheet.Texture)~=Enum.AssetFetchStatus.Success then return end
    local size=cfg.Crown.size*k
    fan.Position=p+up*(.1*size)
    sheet.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,.27*size),
        NumberSequenceKeypoint.new(.4,.96*size),NumberSequenceKeypoint.new(1,1.3*size)})
    sheet:Emit(count(cfg.Crown,.088*k))
end
local active,pool={},{}
local wakeClose=false
local index=0
local function spray(d,p,k,span)
    if nearEyes() then return end
    local _,vy=wave(p.X,p.Z,workspace:GetServerTimeNow())
    for i=1,count(d,span) do
        index=index%72+1
        local drop=pool[index]
        if not drop then
            drop=Instance.new("Part")
            prepare(drop,"SurfDrop")
            drop.Shape=Enum.PartType.Ball
            drop.Material=Enum.Material.Neon
            drop.Color=Color3.fromRGB(102,192,209):Lerp(Color3.fromRGB(210,247,251),between(0,1))
            drop.Size=Vector3.one*.05
            drop.Transparency=.49
            pool[index]=drop
        end
        local particle=launch(d,p,k)
        particle.size*=between(.49,.98)
        particle.v+=up*vy
        active[drop]=particle
        drop.Position=particle.start
        drop.Parent=workspace
    end
end
-- Mesh renderer for NS_Wake. Each short-lived expanding ring conforms to
-- the rendered triangle heights. The ring silhouette and raised rim work offline.
local rings={}
local ringIndex=0
local ringMesh,ringPart
local function initRings()
    local mesh=assert(assets:CreateEditableMesh())
    local tint=Color3.fromRGB(186,239,244)
    local function tri(a,b,c)
        local f=mesh:AddTriangle(a[1],b[1],c[1])
        mesh:SetFaceUVs(f,{a[2],b[2],c[2]})
        mesh:SetFaceColors(f,{a[3],b[3],c[3]})
    end
    for i=1,14 do
        local verts={}
        local crest={}
        local border=mesh:AddColor(tint,0)
        local sectors=24
        for j=0,sectors-1 do
            local angle=2*math.pi*j/sectors
            local radial=Vector3.new(math.cos(angle),0,math.sin(angle))
            local width=1+.047*math.cos(5*angle+i)+.062*math.sin(3*angle+i*.3)
            local strength=.61+.34*math.cos(2*angle+i*1.6)+.28*math.sin(5*angle+i)+.16*math.cos(angle*9)
            local color=mesh:AddColor(tint,0)
            crest[#crest+1]={color,math.clamp(strength,0,1)}
            for k,radius in {.246,.372,.482} do
                local uv=radial*radius
                local pos=uv*width
                local a=mesh:AddVertex(pos*6+Vector3.new((i-7.5)*3,(i%3-1)*3,i%2==0 and 8 or -8))
                table.insert(verts,{a,mesh:AddUV(Vector2.new(.5+uv.X,.5+uv.Z)),if k==2 then color else border,pos,k==2})
            end
        end
        for j=0,sectors-1 do
            local a,b=j*3,((j+1)%sectors)*3
            for k=1,2 do
                tri(verts[a+k],verts[b+k],verts[a+k+1])
                tri(verts[b+k],verts[b+k+1],verts[a+k+1])
            end
        end
        rings[i]={verts=verts,crest=crest}
    end
    wash.stabilize(mesh,74)
    local part=assets:CreateMeshPartAsync(Content.fromObject(mesh))
    prepare(part,"SurfaceRings")
    part.Transparency=.02
    part.Material=Enum.Material.Neon
    part.Color=Color3.new(1,1,1)
    part.DoubleSided=true
    part.Parent=workspace
    ringMesh,ringPart=mesh,part
end
task.spawn(function()
    local ok,err=pcall(initRings)
    if not ok then warn("SurfaceRings",err) end
    for attempt=1,4 do
        local missing={}
        for _,id in {maps.Spray,maps[cfg.Crown.texture],maps[cfg.Wake.texture]} do
            if content:GetAssetFetchStatus(id)~=Enum.AssetFetchStatus.Success then table.insert(missing,id) end
        end
        if #missing>0 then pcall(function() content:PreloadAsync(missing) end) end
        if ringPart and content:GetAssetFetchStatus(maps[cfg.Wake.texture])==Enum.AssetFetchStatus.Success then
            ringPart.TextureID=maps[cfg.Wake.texture]
        end
        if #missing==0 then break end
        task.wait(2^attempt)
    end
end)
local function ripple(p,k)
    if not ringMesh then return end
    ringIndex=ringIndex%#rings+1
    local d=launch(cfg.Wake,p,k)
    d.rot=CFrame.Angles(0,between(0,math.pi*2),0)
    d.alpha=math.min(.95,.85*k)
    d.size*=between(.87,1.14)
    d.stretch=Vector3.new(between(1,1.18),1,between(.74,.97))
    rings[ringIndex].d=d
end
run:BindToRenderStep("SwimSpray",Enum.RenderPriority.Camera.Value+21,function(dt)
    local now=workspace:GetServerTimeNow()
    local close=nearEyes()
    if close and not wakeClose then sheet:Clear() bubbles:Clear() end
    wakeClose=close
    for drop,d in active do
        local t=d.age+dt
        d.age=t
        local pos=d.start+(d.v+d.a*(t*.5))*t
        if close or t>=d.life or (t>.075 and pos.Y<plane(pos,now)) then
            active[drop]=nil
            drop.Parent=nil
        else
            local velocity=d.v+d.a*t
            local diameter=math.max(.018,d.size*(1-(t/d.life)^3))
            drop.Size=Vector3.new(diameter,diameter,diameter*(1+velocity.Magnitude*.098))
            drop.CFrame=CFrame.lookAlong(pos,if velocity.Magnitude>.01 then velocity else up)
        end
    end
    if not ringMesh or not workspace.CurrentCamera then return end
    local eye=workspace.CurrentCamera.CFrame
    local pivot=eye.Position+eye.LookVector*.58
    ringPart.CFrame=CFrame.new(pivot)
    for _,ring in rings do
        local d=ring.d
        if not d then continue end
        d.age+=dt
        local t=d.age/d.life
        if t>=1 then
            for _,v in ring.crest do ringMesh:SetColorAlpha(v[1],0) end
            ring.d=nil
            for _,vertex in ring.verts do ringMesh:SetPosition(vertex[1],Vector3.zero) end
            continue
        end
        local size=d.size*(.29+1.04*(1-(1-t)^2))
        local center=d.start+d.v*d.age
        local alpha=d.alpha*(if close then .22 else .75)*math.min(1,t*8)*(1-t*t)*(if ringPart.TextureID=="" then .43 else 1)
        for _,v in ring.crest do
            ringMesh:SetColorAlpha(v[1],alpha*math.clamp(1.33*v[2]+.12-.72*t,0,1))
        end
        for _,vertex in ring.verts do
            local q=center+d.rot*(vertex[4]*d.stretch*size)
            ringMesh:SetPosition(vertex[1],Vector3.new(q.X,plane(q,now)+.085+(if vertex[5] then .064*(1-t) else 0),q.Z)-pivot)
        end
    end
end)
local wake={}
function wake.impact(p,fall)
    local k=math.clamp(.56+fall/97,.64,1.36)
    spray(cfg.Entry,p,k,.076*k)
    crown(p,k*1.16)
    ripple(p,1.82*k)
    task.delay(.155,function() ripple(p,k*1.23) end)
    if nearEyes() then return end
    air.Position=p-up*1.6
    bubbles:Emit(math.round(6*k))
end
local lastCrown,lastStroke=-2,-2
function wake.paddle(p)
    if time()-lastStroke>.66 then
        lastStroke=time()
        spray(cfg.Stroke,p,.79,.048)
    end
    if time()-lastCrown>1.45 then
        lastCrown=time()
        crown(p,.54)
    end
    ripple(p,.83)
end
function wake.kick(p)
    spray(cfg.Stroke,p,.61,.022)
    ripple(p,.73)
end
function wake.dive(p)
    if nearEyes() then return end
    air.Position=p
    bubbles:Emit(1)
end
return wake
