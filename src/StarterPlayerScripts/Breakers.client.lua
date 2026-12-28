-- One world-space mesh. Neither zoom nor orbit changes the wave sampling lattice.
local Run=game:GetService("RunService")
local assets=game:GetService("AssetService")
local rs=game:GetService("ReplicatedStorage")
local player=game:GetService("Players").LocalPlayer
local equipment=require(rs:WaitForChild("EquipmentDefs"))
local wave=require(rs:WaitForChild("Swell"))
local weather=require(rs:WaitForChild("Weather"))
local washSystem=require(script.Parent:WaitForChild("Wash"))
local shore=require(script.Parent:WaitForChild("CoveShore"))
local maps=require(rs:WaitForChild("SeaMaps"))
local lighting=game:GetService("Lighting")
local skyPalette=require(rs:WaitForChild("OceanSkyPalette"))
while workspace:GetAttribute("WaterY")==nil do task.wait() end
local level=workspace:GetAttribute("WaterY")
-- The original place contains a dense Atmosphere. While it is in Lighting,
-- FogStart/End and the day/night palette cannot control the ocean horizon.
-- Park it on this client only, preserving the authored object in Studio.
local atmosphere=lighting:FindFirstChildOfClass("Atmosphere")
if atmosphere then
    atmosphere.Parent=script
    script.Destroying:Connect(function()
        if atmosphere.Parent==script then atmosphere.Parent=lighting end
    end)
end
local foam=Color3.fromRGB(211,242,242)
local dark=Color3.fromRGB(2,37,62)
local teal=Color3.fromRGB(7,107,130)
local shallow=Color3.fromRGB(11,171,166)
local distant=Color3.fromRGB(79,208,226)
local function ramp(a,b,x)
    x=math.clamp((x-a)/(b-a),0,1)
    return x*x*(3-2*x)
end
local function vertex(m,p,col,alpha,u,v)
    return {m:AddVertex(p),m:AddColor(col,alpha),if u then m:AddUV(Vector2.new(u,v)) else nil}
end
local function face(m,a,b,c)
    local id=m:AddTriangle(a[1],b[1],c[1])
    m:SetFaceColors(id,{a[2],b[2],c[2]})
    if a[3] then m:SetFaceUVs(id,{a[3],b[3],c[3]}) end
end
local function patch(m,a,b,c,d)
    face(m,a,c,b) face(m,b,c,d)
end
local function surface(m,name,material)
    local part=assets:CreateMeshPartAsync(Content.fromObject(m))
    part.Name=name
    part.Anchored=true
    part.CanCollide=false
    part.CanTouch=false
    part.CanQuery=false
    part.CastShadow=false
    part.Material=material
    part.Color=Color3.new(1,1,1)
    part.Transparency=.012
    if name=="Swell" then part.TextureID=maps.Ripple
    else part.TextureID=maps.Foam end
    -- Only Terrain refracts the sky when diving. Do not render a second ceiling.
    part.DoubleSided=name~="Swell"
    part.Parent=workspace
    return part
end
-- Roblox sorts the whole translucent MeshPart against particles at once.
-- Keep its bounds centred beyond gameplay, without moving any rendered
-- vertices, changing the UVs or drawing effects through solid geometry.
-- Add these two zero-alpha faces AFTER creating the part so its initial
-- Size and mesh scale stay unchanged. Only six vertices track the view.
local function backgroundLayer(mesh,part,depth,vertical)
    local half=part.Size*.5+Vector3.new(1,vertical,1)
    local blank=mesh:AddColor(Color3.new(),0)
    local uv=mesh:AddUV(Vector2.zero)
    local function corner(sign)
        local dx=Vector3.xAxis*sign
        local dz=Vector3.zAxis*sign
        local p=half*sign
        local a,b,c=mesh:AddVertex(p),mesh:AddVertex(p-dx),mesh:AddVertex(p-dz)
        local f=mesh:AddTriangle(a,b,c)
        mesh:SetFaceColors(f,{blank,blank,blank})
        mesh:SetFaceUVs(f,{uv,uv,uv})
        return function(point)
            mesh:SetPosition(a,point)
            mesh:SetPosition(b,point-dx)
            mesh:SetPosition(c,point-dz)
        end
    end
    local low,high=corner(-1),corner(1)
    local previous
    return function()
        local cam=workspace.CurrentCamera
        local offset=cam.Focus.Position+cam.CFrame.LookVector*depth-part.Position
        if previous and (offset-previous).Magnitude<2 then return end
        previous=offset
        -- Extend only the relevant side of each axis by twice the offset.
        low(-half+offset:Min(Vector3.zero)*2)
        high(half+offset:Max(Vector3.zero)*2)
    end
end
local function crests(grid,extent)
    local mesh=assert(assets:CreateEditableMesh())
    for z=-extent,extent do
        for x=-extent,extent do
            local v=grid[z][x]
            v.cap=vertex(mesh,Vector3.new(v.x,math.sin(v.z),v.z),foam,0,v.x/42,v.z/42)
            if z>-extent and x>-extent then
                patch(mesh,grid[z-1][x-1].cap,grid[z-1][x].cap,grid[z][x-1].cap,v.cap)
            end
        end
    end
    local part=surface(mesh,"Whitecaps",Enum.Material.Neon)
    local sort=backgroundLayer(mesh,part,350,18)
    return function(center,under,opacity)
        part.LocalTransparencyModifier=if under then 1 else 1-opacity
        part.CFrame=CFrame.new(center)
        if not under then sort() end
    end,mesh
end
local blue=Instance.new("ColorCorrectionEffect")
blue.Name="Immersion"
blue.TintColor=Color3.fromRGB(194,248,255)
blue.Enabled=false
blue.Parent=lighting
local mist=Color3.fromRGB(185,249,250)
local squall=Color3.fromRGB(123,234,232)
local waterFog=Color3.fromRGB(5,61,88)
-- The main place's shadeDefaultFog only owns its fixed 1650-stud range.
-- Use the same clock, night attenuation and palette with local visibility.
local function marineColors(hour,storm)
    local dayMist=mist:Lerp(squall,storm)
    -- Roblox darkens the sky rapidly around 06:00 and 18:00. Let the
    -- sunset colours take over while there is still light on the shore.
    local solarHour=12-math.abs(hour-12)
    local daylight=ramp(4,7,solarHour)*ramp(5.5,7.25,solarHour)
    if daylight==1 then return dayMist,distant,1 end
    local a,b,t=skyPalette.sample(hour)
    local upper=a.upper:Lerp(b.upper,t)
    local sky=a.horizon:Lerp(b.horizon,t)
    local twilight=upper:Lerp(sky,.42-.24*storm)
    local fog=twilight:Lerp(dayMist,daylight):Lerp(Color3.new(),.62*(1-daylight))
    return fog,fog:Lerp(distant,daylight),daylight
end
local cloud=workspace.Terrain:FindFirstChildOfClass("Clouds")
local rainfall=require(script.Parent:WaitForChild("Downpour"))
-- Terrain refraction can expose the sky beyond FogEnd. Use one unlit
-- surface with shared vertices all the way around, including the poles.
local backdrop
-- Just outside the underwater draw range at the normal 128-stud zoom.
-- Keeping this close also avoids the distant Terrain cut-off when diving.
local depthRadius=224
local function depthShell()
    local mesh=assert(assets:CreateEditableMesh())
    local nadir=Color3.fromRGB(2,20,42)
    local zenith=Color3.fromRGB(15,84,108)
    local radius,segments=depthRadius,32
    local bottom=vertex(mesh,-Vector3.yAxis*radius,nadir,1)
    local top=vertex(mesh,Vector3.yAxis*radius,zenith,1)
    local prev
    for j=-7,7 do
        local angle=j*math.pi/16
        local y,r=math.sin(angle),math.cos(angle)
        local color=waterFog:Lerp(if y<0 then nadir else zenith,math.abs(y))
        local ring={}
        for i=1,segments do
            local az=i*2*math.pi/segments
            ring[i]=vertex(mesh,Vector3.new(r*math.cos(az),y,r*math.sin(az))*radius,color,1)
        end
        for i=1,segments do
            local k=i%segments+1
            if prev then
                patch(mesh,prev[i],ring[i],prev[k],ring[k])
            else
                face(mesh,bottom,ring[k],ring[i])
            end
            if j==7 then face(mesh,top,ring[i],ring[k]) end
        end
        prev=ring
    end
    local shell=assets:CreateMeshPartAsync(Content.fromObject(mesh))
    shell.Color=Color3.new(1,1,1)
    return shell
end
local function prepareBackdrop()
    local ok,shell=pcall(depthShell)
    if not ok then
        -- No editable mesh budget: one oversized camera-facing sheet.
        shell=Instance.new("Part")
        shell.Color=waterFog
        shell.Size=Vector3.new(2048,2048,.1)
        local mesh=Instance.new("BlockMesh")
        mesh.Scale=Vector3.new(5,2,1)
        mesh.Parent=shell
    end
    shell.Name="OceanDepth"
    shell.Material=Enum.Material.Neon
    shell.Anchored=true
    shell.CanCollide,shell.CanTouch,shell.CanQuery,shell.CastShadow=false,false,false,false
    shell.Transparency=1
    shell.Parent=workspace
    backdrop=shell
end
local function submerge(eye,amount)
    if not backdrop then return end
    if amount>0 then
        local cam=workspace.CurrentCamera
        local radius=math.max(depthRadius,math.min(470,(cam.Focus.Position-eye).Magnitude)*1.27+60)
        if backdrop:IsA("MeshPart") then
            if math.abs(backdrop.Size.X-2*radius)>1 then backdrop.Size=Vector3.one*(2*radius) end
            backdrop.CFrame=CFrame.new(eye)
        else
            backdrop.CFrame=cam.CFrame*CFrame.new(0,0,-radius)
        end
    end
    backdrop.Transparency=1-amount
end
-- The skybox is unaffected by distance fog. Feather the sky into the
-- distant water just above the horizon while keeping the zenith clear.
local function horizonVeil()
    local mesh=assert(assets:CreateEditableMesh())
    local upperRim={}
    local prev
    for i=0,64 do
        local angle=i*math.pi/32
        local edge=Vector3.new(math.cos(angle),0,math.sin(angle))*905
        local row={}
        for j,sample in {{-4,0},{-1,1},{5,1},{44,.68},{98,.18},{168,0}} do
            local point=edge+Vector3.yAxis*sample[1]
            row[j]=vertex(mesh,point,Color3.new(1,1,1),sample[2])
            if j>=3 then upperRim[row[j][1]]=point end
            if prev and j>1 then patch(mesh,prev[j-1],prev[j],row[j-1],row[j]) end
        end
        prev=row
    end
    local part=assets:CreateMeshPartAsync(Content.fromObject(mesh))
    part.Name="MarineHaze"
    part.CanCollide,part.CanQuery,part.CanTouch,part.CastShadow=false,false,false,false
    part.Anchored=true
    part.DoubleSided=true
    part.Color=Color3.new(1,1,1)
    part.Material=Enum.Material.Neon
    part.Transparency=.02
    part.Parent=workspace
    local sort=backgroundLayer(mesh,part,550,480)
    local lastLift=0
    return function(eye,under,air,daylight)
        part.LocalTransparencyModifier=if under then 1 else ramp(190,350,eye.Y-level)*daylight
        if under then return end
        part.Color=air
        part.CFrame=CFrame.new(eye.X,level,eye.Z)
        sort()
        -- The lower seam must stay at sea level. Stretch only the fade above
        -- it when a high camera can see the edge against a dark sky.
        local lift=math.max(0,eye.Y-level-24)*.55*(1-daylight)
        if math.abs(lastLift-lift)>.5 or (lift==0 and lastLift~=0) then
            local delta=Vector3.yAxis*lift
            for id,point in upperRim do mesh:SetPosition(id,point+delta) end
            lastLift=lift
        end
    end
end
local haze
-- InfiniteOcean places the visual datum .65 studs above the swim volume.
-- Merge the rendered surface with the native waterline at eye level.
local terrainY=level-.65
local diveConfig=require(script.Parent:WaitForChild("UnderwaterConfig"))
local diveLogic=require(script.Parent:WaitForChild("UnderwaterLogic"))
local view
-- Even fully transparent Terrain water refracts. If the near plane straddles
-- its surface, Roblox leaves an unshaded strip along one edge of the frame.
-- Keep the rendered near plane on one side. Restore before camera input so
-- this sub-stud correction never feeds back into the player's zoom.
local corrected,requested,previousCamera
local submerged=false
local function restoreEye()
    if corrected and previousCamera==workspace.CurrentCamera and previousCamera.CFrame==corrected then
        previousCamera.CFrame=requested
    end
    corrected=nil
end
Run:BindToRenderStep("OceanRestoreEye",Enum.RenderPriority.Camera.Value-1,restoreEye)
-- Keep a dry player's orbit above the tallest crest plus near-plane clearance.
-- Feed the limited pitch back into the default camera so reversing the mouse
-- immediately lifts the view. Swimmers and scripted cameras still cross freely.
local orbitFloor=level+1.15
local orbitRay=RaycastParams.new()
orbitRay.IgnoreWater=true
orbitRay.RespectCanCollide=true
local function limitOrbit(cam)
    local cf=cam.CFrame
    if cf.Y>=orbitFloor or cam.CameraType~=Enum.CameraType.Custom then return end
    local char=player.Character
    local subject=cam.CameraSubject
    if not char or not subject or not subject:IsDescendantOf(char) then return end
    local root=char:FindFirstChild("HumanoidRootPart")
    local humanoid=char:FindFirstChildOfClass("Humanoid")
    if not root or root.Position.Y<=orbitFloor or not humanoid or humanoid.Health<=0
        or humanoid:GetState()==Enum.HumanoidStateType.Swimming then return end
    local focus=cam.Focus.Position
    local offset=cf.Position-focus
    local flat=Vector3.new(offset.X,0,offset.Z)
    local dy=orbitFloor-focus.Y
    if dy>=0 or offset.Magnitude<1 or flat.Magnitude<.001 then return end

    -- Rotate about the same focus at the requested zoom. Test the new path
    -- since Roblox already handled obstructions along the original one.
    local arm=flat.Unit*math.sqrt(math.max(0,offset:Dot(offset)-dy*dy))+Vector3.yAxis*dy
    orbitRay.FilterDescendantsInstances={char}
    local hit=workspace:Raycast(focus,arm,orbitRay)
    if hit then arm=arm.Unit*math.max(.05,hit.Distance-.35) end
    local rotation=CFrame.lookAt(cf.Position,focus).Rotation:ToObjectSpace(cf.Rotation)
    cam.CFrame=CFrame.lookAt(focus+arm,focus)*rotation
end
Run:BindToRenderStep("OceanNearPlane",Enum.RenderPriority.Camera.Value+18,function()
    local cam=workspace.CurrentCamera
    if not cam then return end
    limitOrbit(cam)
    local cf=cam.CFrame
    local gap=cf.Y-terrainY
    if view then
        submerged=diveLogic.side(submerged,-gap,diveConfig)
    elseif math.abs(gap)>.025 then submerged=gap<0 end
    if math.abs(gap)>.65 then return end
    local near=math.abs(cam.NearPlaneZ)
    local size=cam.ViewportSize
    local half=near*math.tan(math.rad(cam.FieldOfView)*.5)
    local span=half*(math.abs(cf.UpVector.Y)+math.abs(cf.RightVector.Y)*size.X/math.max(1,size.Y))
    local bias=near*cf.LookVector.Y
    local floorGap=math.max(.02,span+.022-bias)
    local diveGap=math.max(near+.035,span+.022+bias)
    local dy=if submerged then math.min(0,-diveGap-gap) else math.max(0,floorGap-gap)
    if dy~=0 then
        requested,previousCamera=cf,cam
        cam.CFrame=cf+Vector3.yAxis*dy
        corrected=cam.CFrame
    end
end)
local diveTint=blue.TintColor
local white=Color3.new(1,1,1)
local function airRange(y,storm)
    return 100+math.max(y-level-29,0)*1.12,475-114*storm+math.max(y-level-34,0)*1.14
end
-- Fog* остаётся у одного владельца. При сбросе между кадрами берём
-- свежую палитру, а не сохранённое на входе дневное небо.
local lastColor,lastStart,lastEnd
local function releaseDive()
    if not lastColor then return end
    local cam=workspace.CurrentCamera
    local storm=weather(workspace:GetServerTimeNow())
    local air=marineColors(lighting.ClockTime,storm)
    local start,finish=airRange(if cam then cam.CFrame.Y else level,storm)
    lighting.FogColor=diveLogic.restore(lighting.FogColor,lastColor,air)
    lighting.FogStart=diveLogic.restore(lighting.FogStart,lastStart,start)
    lighting.FogEnd=diveLogic.restore(lighting.FogEnd,lastEnd,finish)
    lastColor=nil
    submerge(nil,0)
end
local function switchDive()
    local enabled=diveConfig.UNDERWATER_ENABLED
    if Run:IsStudio() then
        local override=workspace:GetAttribute("UNDERWATER_ENABLED")
        if type(override)=="boolean" then enabled=override end
    end
    if enabled and not view then
        view=require(script.Parent:WaitForChild("UnderwaterView")).new(releaseDive)
    elseif not enabled and view then
        view:Destroy()
        view=nil
    end
end
switchDive()
local toggle
if Run:IsStudio() then
    toggle=workspace:GetAttributeChangedSignal("UNDERWATER_ENABLED"):Connect(switchDive)
end
script.Destroying:Connect(function()
    if toggle then toggle:Disconnect() end
    if view then
        Run:UnbindFromRenderStep("OceanSurface")
        Run:UnbindFromRenderStep("OceanNearPlane")
        Run:UnbindFromRenderStep("OceanRestoreEye")
        restoreEye()
        view:Destroy()
    end
end)
local function immersion(eye,t,storm,dt)
    storm=storm or weather(t)
    -- Flatten towards the swim plane instead of exposing the clear colour
    -- through Terrain. Draw only the top face, right up to the crossing.
    local shape=ramp(.22,1.65,eye.Y-terrainY)
    local depth=terrainY-eye.Y
    local amount=ramp(-.32,1.15,depth)
    local under=depth>0
    local air,farWater,daylight=marineColors(lighting.ClockTime,storm)
    local fog=waterFog
    if view then
        amount,fog=view:step(workspace.CurrentCamera,depth,submerged,daylight,storm,dt)
    end
    blue.Enabled=not view and amount>0
    if blue.Enabled then blue.TintColor=white:Lerp(diveTint,amount) end
    submerge(eye,amount)
    local reach=(workspace.CurrentCamera.Focus.Position-eye).Magnitude
    local visibility=math.clamp(reach,0,470)
    -- One surface sample drives the tint, fog and diving mask together.
    local masked=amount>0 and equipment.hasMask(player) and (player:GetAttribute(equipment.MASK.attr) or equipment.MASK.charge)>0
    local start,finish=airRange(eye.Y,storm)
    lighting.FogColor=air:Lerp(fog or waterFog,amount)
    lighting.FogStart=math.lerp(start,math.max(if masked then 25 else 12,visibility*.18),amount)
    lighting.FogEnd=math.lerp(finish,math.max(if masked then 135 else 89,visibility*1.27+30),amount)
    if view and amount>0 then
        lastColor,lastStart,lastEnd=lighting.FogColor,lighting.FogStart,lighting.FogEnd
    else
        lastColor=nil
    end
    if haze then haze(eye,under,lighting.FogColor,daylight) end

    if cloud then
        cloud.Cover=.26+storm*.61
        cloud.Density=.29+.42*storm
        cloud.Color=Color3.fromRGB(255,249,228):Lerp(Color3.fromRGB(93,187,190),storm)
    end
    return under,farWater,shape
end
-- Conservative view planes at sea level. Pad for the wave envelope, one
-- neighbouring triangle and a camera turn between surface samples.
local function visibility(cam)
    local cf=cam.CFrame
    local size=cam.ViewportSize
    local slope=math.tan(math.rad(cam.FieldOfView)*.5)
    local right=cf.LookVector*(slope*size.X/math.max(1,size.Y))
    local top=cf.LookVector*slope
    local l,r=(right+cf.RightVector).Unit,(right-cf.RightVector).Unit
    local b,t=(top+cf.UpVector).Unit,(top-cf.UpVector).Unit
    local eye=cf.Position
    return function(x,z,margin)
        local d=Vector3.new(x,level,z)-eye
        return d:Dot(l)>=-margin and d:Dot(r)>=-margin and d:Dot(b)>=-margin and d:Dot(t)>=-margin
    end
end
-- Match the rendered deck (including replication lag), without changing Swell
-- for boats or swimmers. Only displace water that would enter the planks.
local deck
local function deckFrame()
    if not deck or not deck.Parent then
        local raft=workspace:FindFirstChild("Raft")
        deck=raft and raft:FindFirstChild("OceanDeck")
    end
    if not deck then return end
    local cf=deck.CFrame
    if cf.UpVector.Y>.8 then return cf,deck.Size*.5 end
end
local function displace(cf,half,x,z,h,pad)
    local up=cf.UpVector
    local ceiling=cf.Y+(half.Y-.60-up.X*(x-cf.X)-up.Z*(z-cf.Z))/up.Y
    if h<=ceiling then return h end
    local pos=cf:PointToObjectSpace(Vector3.new(x,ceiling,z))
    local edge=math.max(math.abs(pos.X)-half.X,math.abs(pos.Z)-half.Z)
    return math.lerp(ceiling,h,ramp(pad,pad+8,edge))
end
local function water()
    local mesh=assert(assets:CreateEditableMesh())
    local grid={}
    local list={}
    local step=5
    -- A Cartesian grid keeps the 5-stud sampling near the player. Widen
    -- cells independently along each axis. A single lookup gives the exact
    -- rendered triangle under both the near surf and the distant shore.
    local axis={5,10,15,20,25,30,35,40,45,50,55,61,68,76,86,98,112,128,146,166,188,212,
        242,279,327,394,478,584,718,858,1016}
    local half=#axis
    local capExtent=23
    local flatEdge=axis[capExtent-1]
    axis[0]=0
    for i=1,half do axis[-i]=-axis[i] end
    local index,inv={},{}
    for i=-half,half-1 do
        inv[i]=1/(axis[i+1]-axis[i])
        if math.abs(i)<=capExtent then
            for n=axis[i],axis[i+1]-1 do index[n]=i end
        end
    end
    for z=-half,half do
        local row={}
        for x=-half,half do
            local ring=math.max(math.abs(x),math.abs(z))
            local px,pz=axis[x],axis[z]
            local v=vertex(mesh,Vector3.new(px,if ring==half then 0 else math.sin(px),pz),dark,.95,px/97,pz/97)
            v.x,v.z=px,pz
            v.power=1-ramp(132,207,axis[ring])
            local pitch=axis[math.min(half,ring+1)]-axis[math.min(half-1,ring)]
            v.margin=12+1.5*pitch+.08*axis[ring]
            -- Include both ends of a triangle crossing the rail, even when
            -- the camera grid is rotated relative to the deck.
            v.pad=math.min(33,pitch*1.48+.65)
            v.height=0
            v.distance=math.sqrt(px*px+pz*pz)
            v.skirt=ring==half
            row[x]=v
            list[#list+1]=v
            if z>-half and x>-half then patch(mesh,grid[z-1][x-1],grid[z-1][x],row[x-1],v) end
        end
        grid[z]=row
    end
    local part=surface(mesh,"Swell",Enum.Material.Neon)
    -- Far to near: horizon, water, whitecaps, world effects, local wash.
    local sort=backgroundLayer(mesh,part,450,18)
    local hasCrests,breakers,capMesh=pcall(crests,grid,capExtent)
    if not hasCrests then warn("Swell whitecaps",breakers) end
    local okHaze,result=pcall(horizonVeil)
    if okHaze then haze=result else warn("MarineHaze",result) end
    local hasRain,rain=pcall(rainfall)
    if not hasRain then warn("Swell rain",rain) end
    local lastCenter,lastUnder,lastShore
    local elapsed=0
    local lastView,lastStorm,lastFarWater,lastLook
    local generation=0
    Run:BindToRenderStep("OceanSurface",Enum.RenderPriority.Camera.Value+20,function(dt)
        elapsed+=dt
        local cam=workspace.CurrentCamera
        if not cam then return end
        local eye=cam.CFrame.Position
        local focus=cam.Focus.Position
        local center=Vector3.new(math.round(focus.X/step)*step,level,math.round(focus.Z/step)*step)
        local look=cam.CFrame.LookVector
        local t=workspace:GetServerTimeNow()
        local storm=weather(t)
        local hull,halfSize=deckFrame()
        local under,farWater,shape=immersion(eye,t,storm,dt)
        part.LocalTransparencyModifier=if under then 1 else 0
        if elapsed<1/35 and lastUnder==under and center==lastCenter and look:Dot(lastLook)>.997 then return end
        elapsed=0
        lastLook=look
        local visible=visibility(cam)
        local coast=shore.current(eye)
        local shift=center~=lastCenter or coast~=lastShore
        if hasRain then rain(cam,t,under,storm) end
        local plane=Vector3.new(center.X,math.lerp(terrainY+.012,level,shape),center.Z)
        if hasCrests then breakers(plane,under,shape) end
        part.CFrame=CFrame.new(plane)
        sort()
        local offset=eye-center
        local refresh=shift or lastUnder~=under or not lastView or (offset-lastView).Magnitude>.45 or math.abs(lastStorm-storm)>.015
        -- Distant vertices are normally cached when the camera is stationary.
        -- Refresh their tint on clock changes too, without rebuilding the grid.
        refresh=refresh or (not under and lastFarWater~=farWater)
        if refresh then lastView,lastStorm,lastFarWater=offset,storm,farWater end
        local palette=dark:Lerp(Color3.fromRGB(4,57,71),storm)
        local mid=teal:Lerp(Color3.fromRGB(6,124,138),storm)
        local sampleTime=t-(workspace:GetAttribute("SeaEpoch") or 0)
        local horizonEnd=math.lerp(161,296,ramp(3,34,eye.Y-level))
        if shift then generation+=1 end
        for _,v in list do
            local x,z=v.x,v.z
            local wx,wz=x+center.X,z+center.Z
            if not visible(wx,wz,v.margin) then
                v.hidden=true
                continue
            end
            local moved=v.generation~=generation
            local repaint=refresh or v.hidden or moved
            v.hidden=false
            local nearDeck=hull and math.abs(wx-hull.X)<32+v.pad and math.abs(wz-hull.Z)<32+v.pad
            if not nearDeck and not v.clipped and not repaint and v.power==0 and (not v.cap or under or (storm<=.03 and v.white==0)) then continue end
            if moved then
                v.generation=generation
                -- A second nonperiodic warp and pigment field break atlas repetition
                -- beyond the original 97-stud tile and stay fixed when zooming.
                local u=wx+18*math.noise(wx*.0042,wz*.0059,6.42)+5*math.noise(wx*.012,wz*.009,3.8)
                local w=wz+13*math.noise(wx*.0064,wz*.0047,2.93)+4*math.noise(wx*.009,wz*.012,9.3)
                mesh:SetUV(v[3],Vector2.new((u+.17*w)/497,(w-.17*u)/481))
                v.current=.18*math.noise(wx*.0078,wz*.006,2.7)+.095*math.noise(wx*.018,wz*.024,4.7)
                -- Bright water in the near field makes flotsam visible without a baked island map.
                v.light=(.28+.07*math.noise(wx*.016,wz*.016,2))*(1-ramp(55,180,v.distance))
                v.reef=0
                if coast and v.distance<324 then
                    v.reef=coast.light(wx,wz)*(1-ramp(168,316,v.distance))
                    v.light=math.max(v.light,v.reef)
                end
            end
            local h,dx,dz,pressure,yCrest,front=0,0,0,0,0,0
            if v.power>0 or (v.cap and not under and storm>.03 and v.distance<253) then
                local y,_,sx,sz,c,f=wave(wx,wz,t,storm)
                pressure,yCrest,front=c,y,f
                h,dx,dz=(y-level)*v.power,sx*v.power,sz*v.power
            end
            local wasClipped=v.clipped
            v.clipped=false
            if nearDeck and not v.skirt then
                local surface=displace(hull,halfSize,wx,wz,h+level,v.pad)-level
                v.clipped=surface<h
                h=surface
            end
            if (v.power>0 or moved or v.clipped or wasClipped) and not v.skirt then
                v.height=h*shape
                mesh:SetPosition(v[1],Vector3.new(x,v.height,z))
            end
            if under then continue end
            local range=(x-offset.X)^2+(z-offset.Z)^2
            local grazing=range/(range+(eye.Y-level)^2+1)
            local fresnel=grazing*grazing
            -- Keep low-angle mist within the water shader so the reef cannot cut holes in it.
            local horizon=ramp(39,horizonEnd,math.sqrt(range))*fresnel
            local slope=((h)*.086+dz*.99-dx*.64)/(.73+1.35*storm)
            local lit=math.clamp(.14+v.current+slope+.4*fresnel,0,1)
            local tint=palette:Lerp(mid,lit):Lerp(shallow,v.light*.63+v.reef*.28):Lerp(farWater,math.max(horizon,storm*ramp(158,490,math.sqrt(range))*.78))
            if hasCrests and v.cap then
                local cap=v.cap
                local seed=math.noise(wx*.025,wz*.027,sampleTime*.12)
                -- Broad wind rows dominate, but gusts allow crossing waves to break too.
                local gust=math.noise(wx*.009,wz*.011,sampleTime*.078)
                local peak=.38*pressure+.32*(yCrest-level)/(.62+storm*1.53)+.81*front+seed*1.26+gust*1.35
                local white=ramp(1.54-.25*storm,2.84-.18*storm,peak)
                local depthMask=1-.56*ramp(.28,.92,v.light)
                local fade=(1-ramp(146,253,v.distance))*(1-.34*ramp(141,226,v.distance))
                local opacity=if v.clipped then 0 else white*fade*(.088+.48*storm)*depthMask
                if opacity>0 or v.white~=0 then
                    capMesh:SetColorAlpha(cap[2],opacity)
                    v.white=opacity
                end
                if v.power>0 or wasClipped or v.clipped or v.capGeneration~=generation then
                    capMesh:SetPosition(cap[1],Vector3.new(x,v.height+.07,z))
                end
                if v.capGeneration~=generation then
                    v.capGeneration=generation
                    capMesh:SetUV(cap[3],Vector2.new(wx/54+v.current*.76,wz/49+v.current*.57))
                end
                tint=tint:Lerp(foam,opacity*.185)
            end
            mesh:SetColor(v[2],tint)
            if repaint then
                local alpha=(1-v.light*(.79-.69*fresnel))*(1-ramp(760,1006,v.distance))
                mesh:SetColorAlpha(v[2],alpha)
            end
        end
        do
            local function heightAt(p)
                local u,w=p.X-center.X,p.Z-center.Z
                if math.abs(u)>=flatEdge or math.abs(w)>=flatEdge then return plane.Y end
                local x,z=index[math.floor(u)],index[math.floor(w)]
                local row,nextRow=grid[z],grid[z+1]
                local a,b=row[x].height,row[x+1].height
                local c,d=nextRow[x].height,nextRow[x+1].height
                u,w=(u-axis[x])*inv[x],(w-axis[z])*inv[z]
                if u+w<=1 then return plane.Y+a+(b-a)*u+(c-a)*w end
                return plane.Y+d+(c-d)*(1-u)+(b-d)*(1-w)
            end
            washSystem.heightAt=heightAt
            if hasCrests then shore.draw(capMesh,plane,sampleTime,storm,shape,eye,heightAt) end
        end
        lastCenter,lastUnder,lastShore=center,under,coast
    end)
end
local ok,why=pcall(water)
task.spawn(prepareBackdrop)
if not ok then
    warn("Swell mesh unavailable",why)
    -- A published experience may lack Mesh / Image APIs. Textures on a Part
    -- use normal asset delivery, including on clients with no editable budget.
    if workspace:FindFirstChild("Swell") then return end
    local flat=Instance.new("Part")
    flat.Name="SwellFallback"
    flat.Size=Vector3.new(2048,.06,2048)
    flat.Anchored=true
    flat.CanCollide,flat.CanTouch,flat.CanQuery,flat.CastShadow=false,false,false,false
    flat.TopSurface,flat.BottomSurface=Enum.SurfaceType.Smooth,Enum.SurfaceType.Smooth
    flat.Material=Enum.Material.SmoothPlastic
    flat.Color=Color3.fromRGB(4,67,103)
    flat.Transparency=.38
    local function ripple(name,face,u,v,tint,opacity,layer)
        local texture=Instance.new("Texture")
        texture.Name=name
        texture.Texture=maps.Ripple
        texture.Face=face
        texture.StudsPerTileU,texture.StudsPerTileV=u,v
        texture.Color3=tint
        texture.Transparency=1-opacity
        texture.ZIndex=layer
        texture.Parent=flat
        return texture
    end
    -- The 2048px atlas contains six wind fields. Use different wavelengths
    -- and velocities so small ripples cross the longer swell.
    local long=ripple("Currents",Enum.NormalId.Top,512,512,Color3.fromRGB(5,89,137),.59,1)
    local short=ripple("Crosswind",Enum.NormalId.Top,256,256,Color3.fromRGB(10,123,155),.28,2)
    -- Distance fog colours geometry but not the sky. A vertical gradient
    -- at the fog limit hides the square rim without another sea surface.
    local horizon=Instance.new("Model")
    horizon.Name="HorizonFallback"
    horizon.WorldPivot=CFrame.identity
    -- At maximum zoom FogEnd can reach the panels. Keep their base colour
    -- synchronized as well as the atmospheric colour.
    local strips,lastFog={},nil
    for side=0,3 do
        local angle=CFrame.Angles(0,side*math.pi/2,0)
        for j=0,16 do
            local strip=Instance.new("Part")
            strip.Anchored=true
            strip.CanCollide,strip.CanQuery,strip.CanTouch,strip.CastShadow=false,false,false,false
            strip.Material=Enum.Material.SmoothPlastic
            strip.Color=mist
            strip.TopSurface,strip.BottomSurface=Enum.SurfaceType.Smooth,Enum.SurfaceType.Smooth
            strip.Size=Vector3.new(1472,if j==0 then 340 else 8,.05)
            strip.CFrame=angle*CFrame.new(0,if j==0 then -170 else j*8-4,-736)
            strip.Transparency=ramp(0,17,j)
            strip.Parent=horizon
            table.insert(strips,strip)
        end
    end
    horizon.Parent=workspace
    local rainOK,rain=pcall(rainfall)
    if not rainOK then warn("Swell rain",rain) end
    local function update(dt)
        local cam=workspace.CurrentCamera
        if not cam then return end
        local eye=cam.CFrame.Position
        local t=workspace:GetServerTimeNow()
        local storm=weather(t)
        -- Use the swimmer or helmsman's waterline, independent of camera zoom.
        local char=player.Character
        local root=char and char:FindFirstChild("HumanoidRootPart")
        local y=if root then wave(root.Position.X,root.Position.Z,t,storm) else level
        -- On clients with a single flat sheet, clear the downhill corner.
        local hull,halfSize=deckFrame()
        if hull and root then
            local at=hull:PointToObjectSpace(root.Position)
            local distance=math.max(math.abs(at.X)-halfSize.X,math.abs(at.Z)-halfSize.Z)
            local low=hull.Y+(halfSize.Y-.5)*hull.UpVector.Y
                -math.abs(hull.XVector.Y)*halfSize.X-math.abs(hull.ZVector.Y)*halfSize.Z
            y=math.lerp(math.min(y,low),y,ramp(.5,7,distance))
        end
        -- No editable bounds here. Aim the sheet forward in whole texture
        -- periods so both UV layers keep their world phase when turning.
        local heading=cam.CFrame.LookVector*Vector3.new(1,0,1)
        local reach=512*(1-ramp(120,290,math.abs(eye.Y-level)))
        local ahead=eye+heading*(reach/math.max(.35,heading.Magnitude))
        local under,_,shape=immersion(eye,t,storm,dt)
        local top=math.lerp(terrainY+.012,y,shape)
        flat.Position=Vector3.new(math.round(ahead.X/512)*512,top-.03,math.round(ahead.Z/512)*512)
        local phase=t-(workspace:GetAttribute("SeaEpoch") or 0)
        long.OffsetStudsU,long.OffsetStudsV=(phase*.46)%512,(-phase*1.35)%512
        short.OffsetStudsU,short.OffsetStudsV=(-phase*.82)%256,(-phase*.39)%256
        flat.LocalTransparencyModifier=if under then 1 else 0
        long.Transparency=if under then 1 else .41
        short.Transparency=if under then 1 else .72
        if not under and lastFog~=lighting.FogColor then
            lastFog=lighting.FogColor
            for _,strip in strips do strip.Color=lastFog end
        end
        horizon:PivotTo(CFrame.new(eye.X,if under then level-1000 else level+math.max(3,(eye.Y-level)*.61),eye.Z))
        if rainOK then rain(cam,t,under,storm) end
    end
    update(0)
    flat.Parent=workspace
    Run:BindToRenderStep("OceanSurface",Enum.RenderPriority.Camera.Value+20,update)
end
